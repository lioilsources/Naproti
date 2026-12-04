import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart' show SpriteSheet;
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Where things sit on the Macháček table (specs/games/machacek.md "Naproti"). Every rect is in a seat's own frame:
/// its edge at the bottom. [toFrame] maps a table point into the frame of the top or bottom seat and back.
class MachacekTableLayout {
  const MachacekTableLayout(this.size);

  final Size size;

  static const cols = 7;

  double get _w => size.width;
  double get _h => size.height;

  /// A seat's own half: the claim menu, the cup to roll, the answer buttons.
  Rect get zone => Rect.fromLTRB(_w * 0.03, _h * 0.585, _w * 0.97, _h * 0.9);
  Rect get livesBand => Rect.fromLTRB(_w * 0.12, _h * 0.91, _w * 0.88, _h * 0.99);

  /// The shared strip: the claim and, after a doubt, the real roll.
  Rect get center => Rect.fromLTRB(0, _h * 0.42, _w, _h * 0.58);

  /// The menu cell of claim [rank] 0–20: left to right, rows from the middle of the table to the owner's edge.
  Rect menuCell(int rank) {
    final z = zone;
    final cw = z.width / cols, ch = z.height / 3;
    return Rect.fromLTWH(z.left + (rank % cols) * cw, z.top + (rank ~/ cols) * ch, cw, ch).deflate(cw * 0.06);
  }

  /// The claim rank under [p] (seat frame), or −1.
  int menuAt(Offset p) {
    for (var r = 0; r < machacekOrder.length; r++) {
      if (menuCell(r).inflate(2).contains(p)) return r;
    }
    return -1;
  }

  Rect get rollButton => Rect.fromCenter(center: zone.center, width: zone.height * 0.8, height: zone.height * 0.8);

  /// A small cup in the owner's right corner beside the hearts: roll again instead of claiming ("Fér hra").
  Rect get rerollButton {
    final side = math.min(_w * 0.1, _h * 0.09);
    return Rect.fromCenter(center: Offset(_w * 0.94, livesBand.center.dy), width: side, height: side);
  }

  double get _answerSide => math.min(zone.height * 0.8, zone.width * 0.36);
  Rect get believeButton => Rect.fromCenter(
    center: Offset(zone.left + zone.width * 0.27, zone.center.dy),
    width: _answerSide,
    height: _answerSide,
  );
  Rect get doubtButton => Rect.fromCenter(
    center: Offset(zone.left + zone.width * 0.73, zone.center.dy),
    width: _answerSide,
    height: _answerSide,
  );

  /// Heart [i] of [n] along the owner's edge.
  Offset heart(int i, int n) {
    final b = livesBand;
    return Offset(b.left + b.width * (i + 0.5) / n, b.center.dy);
  }

  double get heartSide => math.min(livesBand.height * 0.85, livesBand.width / 7);

  /// Table point ↔ seat frame. The top seat is mirrored top to bottom, and also left to right when [turned].
  Offset toFrame(Offset p, {required bool top, required bool turned}) =>
      top ? Offset(turned ? _w - p.dx : p.dx, _h - p.dy) : p;
}

/// What the table shows, all from the public view (never the hidden roll).
class MachacekScene {
  const MachacekScene({
    required this.view,
    required this.lives,
    required this.rulesOf,
    required this.turned,
    required this.controls,
    required this.rolling,
    required this.hint,
    this.reroll = false,
  });

  final Map<String, Object?> view;
  final int lives;
  final Seat Function(Seat phys) rulesOf;

  /// Seat B's half turns 180° (naproti only).
  final bool turned;

  /// The physical seat whose controls are drawn (a human to move), or null.
  final Seat? controls;

  /// Seconds since the cup started shaking, or null.
  final double? rolling;
  final MachacekAction? hint;

  /// The holder to move may roll again ("Fér hra"): the small cup is drawn for [controls].
  final bool reroll;
}

class MachacekTablePainter extends CustomPainter {
  MachacekTablePainter(this.scene, this.dice, this.sheet, Listenable repaint) : super(repaint: repaint);

  final MachacekScene Function() scene;
  final DicePainter dice;
  final SpriteSheet? sheet;

  @override
  void paint(Canvas canvas, Size size) {
    final s = scene();
    final l = MachacekTableLayout(size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(Tokens.colorMachacekFelt));
    canvas.drawRect(l.center, Paint()..color = const Color(Tokens.colorMachacekCenter));
    _center(canvas, l, s);
    for (final p in Seat.values) {
      final top = p == Seat.b, turned = top && s.turned;
      void put(Offset at, void Function(Canvas c) draw) {
        canvas.save();
        final o = l.toFrame(at, top: top, turned: turned);
        canvas.translate(o.dx, o.dy);
        if (turned) canvas.rotate(math.pi);
        draw(canvas);
        canvas.restore();
      }

      final lives = s.view[s.rulesOf(p) == Seat.a ? 'livesA' : 'livesB'] as int;
      for (var i = 0; i < s.lives; i++) {
        put(l.heart(i, s.lives), (c) => _heart(c, l.heartSide, i < lives));
      }
      final phase = s.view['phase'] as String;
      final holder = Seat.fromId(s.view['holder'] as String);
      if (s.rolling != null && holder == s.rulesOf(p)) {
        put(l.rollButton.center, (c) => _cup(c, l.rollButton.width, math.sin(s.rolling! * 40) * 0.08));
      }
      if (s.controls != p) continue;
      switch (phase) {
        case 'roll' when s.rolling == null:
          put(l.rollButton.center, (c) => _cup(c, l.rollButton.width, 0));
        case 'claim':
          final over = rankOf(s.view['claim'] as int);
          for (var r = 0; r < machacekOrder.length; r++) {
            final cell = l.menuCell(r);
            final hinted = s.hint?.op == MachacekOp.claim && s.hint?.v == machacekOrder[r];
            put(cell.center, (c) => _cell(c, cell.size, machacekOrder[r], r > over, hinted));
          }
          if (s.reroll) put(l.rerollButton.center, (c) => _cup(c, l.rerollButton.width, 0));
        case 'answer':
          final b = l.believeButton, d = l.doubtButton;
          put(b.center, (c) => _answer(c, b.width, true, s.hint?.op == MachacekOp.believe));
          put(d.center, (c) => _answer(c, d.width, false, s.hint?.op == MachacekOp.doubt));
      }
    }
  }

  /// The claim, and after a doubt the real roll and a tick or a cross.
  void _center(Canvas canvas, MachacekTableLayout l, MachacekScene s) {
    final claim = s.view['claim'] as int, roll = s.view['roll'] as int;
    final c = l.center, side = c.height * 0.5;
    if (claim != 0) _pair(canvas, Offset(c.width * (roll == 0 ? 0.5 : 0.3), c.center.dy), side, claim);
    if (roll != 0) {
      _pair(canvas, Offset(c.width * 0.7, c.center.dy), side, roll);
      canvas.save();
      canvas.translate(c.width * 0.5, c.center.dy);
      _mark(canvas, side * 0.9, s.view['outcome'] == 'true');
      canvas.restore();
    }
  }

  /// Two dice side by side, higher first.
  void _pair(Canvas canvas, Offset at, double side, int code, {bool vertical = false, double alpha = 1}) {
    final (hi, lo) = diceOf(code);
    final d = vertical ? Offset(0, side * 0.58) : Offset(side * 0.58, 0);
    if (alpha < 1) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    dice.paint(canvas, at - d, side, DieType.d6, hi, sheet: sheet);
    dice.paint(canvas, at + d, side, DieType.d6, lo, sheet: sheet);
    if (alpha < 1) canvas.restore();
  }

  void _cell(Canvas c, Size size, int code, bool active, bool hinted) {
    final r = Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(size.width * 0.18));
    c.drawRRect(rr, Paint()..color = Color(active ? Tokens.colorMachacekCell : Tokens.colorMachacekCellOff));
    if (hinted) {
      c.drawRRect(
        rr,
        Paint()
          ..color = const Color(Tokens.colorUiAccent)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.08,
      );
    }
    final side = math.min(size.width * 0.62, size.height * 0.42);
    _pair(c, Offset.zero, side, code, vertical: true, alpha: active ? 1 : 0.35);
  }

  void _answer(Canvas c, double side, bool yes, bool hinted) {
    c.drawCircle(
      Offset.zero,
      side / 2,
      Paint()..color = Color(yes ? Tokens.colorMachacekTruth : Tokens.colorMachacekLie),
    );
    if (hinted) {
      c.drawCircle(
        Offset.zero,
        side / 2,
        Paint()
          ..color = const Color(Tokens.colorUiAccent)
          ..style = PaintingStyle.stroke
          ..strokeWidth = side * 0.06,
      );
    }
    _mark(c, side * 0.55, yes, ink: const Color(Tokens.colorMachacekCell));
  }

  /// A tick (true) or a cross (lie) of [side] centred on the origin.
  void _mark(Canvas c, double side, bool tick, {Color? ink}) {
    final p = Paint()
      ..color = ink ?? Color(tick ? Tokens.colorMachacekTruth : Tokens.colorMachacekLie)
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * 0.16
      ..strokeCap = StrokeCap.round;
    final h = side / 2;
    if (tick) {
      c.drawPath(
        Path()
          ..moveTo(-h * 0.8, 0)
          ..lineTo(-h * 0.2, h * 0.6)
          ..lineTo(h * 0.85, -h * 0.6),
        p,
      );
    } else {
      c.drawLine(Offset(-h * 0.7, -h * 0.7), Offset(h * 0.7, h * 0.7), p);
      c.drawLine(Offset(h * 0.7, -h * 0.7), Offset(-h * 0.7, h * 0.7), p);
    }
  }

  void _heart(Canvas c, double side, bool full) {
    final h = side / 2;
    final path = Path()
      ..moveTo(0, h * 0.9)
      ..cubicTo(-h * 1.3, -h * 0.1, -h * 0.6, -h * 1.1, 0, -h * 0.4)
      ..cubicTo(h * 0.6, -h * 1.1, h * 1.3, -h * 0.1, 0, h * 0.9)
      ..close();
    c.drawPath(path, Paint()..color = Color(full ? Tokens.colorMachacekLife : Tokens.colorMachacekLifeLost));
  }

  /// The cup to tap for a roll; [tilt] shakes it.
  void _cup(Canvas c, double side, double tilt) {
    c.rotate(tilt);
    final w = side * 0.7, h = side * 0.8;
    final body = Path()
      ..moveTo(-w * 0.32, -h / 2)
      ..lineTo(w * 0.32, -h / 2)
      ..lineTo(w / 2, h / 2)
      ..lineTo(-w / 2, h / 2)
      ..close();
    c.drawPath(body, Paint()..color = const Color(Tokens.colorPeekCup));
    c.drawRect(Rect.fromLTRB(-w / 2, h * 0.34, w / 2, h / 2), Paint()..color = const Color(Tokens.colorPeekCupRim));
    c.drawPath(
      body,
      Paint()
        ..color = const Color(Tokens.colorPeekCupEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.03,
    );
  }

  @override
  bool shouldRepaint(MachacekTablePainter old) => true;
}
