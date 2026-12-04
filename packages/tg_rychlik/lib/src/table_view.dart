import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';

/// Where things lie on the table in rules coordinates (seat A at the bottom), specs/games/rychlik.md "Naproti":
/// A's row and draw pile at the bottom, B's turned 180° about the centre, in the middle side 0, pile 0, pile 1, side 1.
class RychlikTable {
  RychlikTable(this.size, {this.places = 4}) {
    k = math.min(size.width / width, size.height / height);
    origin = Offset((size.width - width * k) / 2, (size.height - height * k) / 2);
  }

  static const _w = 1.0, _h = 11 / 8, _g = 0.15, _mid = 0.5;

  /// Table width / height in card widths (5 columns: [places] row places and the draw pile).
  static const width = 5 * _w + 6 * _g;
  static const height = 3 * _h + 2 * _g + 2 * _mid;
  static const aspect = width / height;

  final Size size;
  final int places;
  late final double k;
  late final Offset origin;

  double get cardW => _w * k;

  Rect _u(double x, double y) => Rect.fromLTWH(origin.dx + x * k, origin.dy + y * k, _w * k, _h * k);

  /// The same rect turned 180° about the table centre (seat B's side).
  Rect turned(Rect r) =>
      Rect.fromLTRB(size.width - r.right, size.height - r.bottom, size.width - r.left, size.height - r.top);

  Rect _forSeat(Seat s, Rect a) => s == Seat.a ? a : turned(a);

  /// Place [i] of [seat]'s open row; with more than four places the row narrows to fit.
  Rect slot(Seat seat, int i) {
    final step = places <= 4 ? _w + _g : (4 * (_w + _g)) / places;
    return _forSeat(seat, _u(_g + i * step, height - _g - _h));
  }

  Rect stock(Seat seat) => _forSeat(seat, _u(_g + 4 * (_w + _g), height - _g - _h));

  double get _midY => (height - _h) / 2;
  Rect pile(int p) => p == 0 ? _u(width / 2 - 1.5 * _g - _w, _midY) : _u(width / 2 + 1.5 * _g, _midY);
  Rect side(int p) => p == 0 ? _u(_g, _midY) : _u(width - _g - _w, _midY);

  /// The place of [seat]'s row under [p], or -1.
  int slotAt(Seat seat, Offset p) {
    for (var i = 0; i < places; i++) {
      if (slot(seat, i).inflate(_g * k / 2).contains(p)) return i;
    }
    return -1;
  }

  /// The centre pile under [p] (generous, a dragged card only needs to come close), or -1.
  int pileAt(Offset p) {
    for (var i = 0; i < 2; i++) {
      if (pile(i).inflate(_g * k * 1.5).contains(p)) return i;
    }
    return -1;
  }
}

/// What the painter needs from the game besides the rules state.
class RychlikScene {
  const RychlikScene({
    required this.state,
    required this.view,
    required this.flip,
    required this.selected,
    required this.drags,
    required this.shaking,
    required this.targets,
    required this.hint,
    required this.now,
    required this.bounceMs,
    this.table,
    this.edge,
  });

  final RychlikState state;
  final RychlikTable view;

  /// Rules seat A sits at the top: everything is drawn turned 180°.
  final bool flip;

  /// Selected place per rules seat.
  final Map<Seat, int> selected;

  /// Dragged places per rules seat and where the finger is (rules coordinates).
  final List<({Seat seat, int slot, Offset at})> drags;

  /// Refused cards: (seat, place) → when the shake started (ms).
  final Map<(Seat, int), int> shaking;

  /// Piles a selected or dragged card fits.
  final Set<int> targets;
  final ({Seat seat, int slot, int pile})? hint;
  final int now, bounceMs;

  /// The world's table surface and rim (`board.table`, `board.edge`), null for the felt drawn by code.
  final ui.Image? table, edge;
}

class RychlikPainter extends CustomPainter {
  RychlikPainter(this.scene, this.repaint) : super(repaint: repaint);

  final RychlikScene scene;
  final Listenable repaint;
  static final _tiles = TilePainter();
  static final Map<(int, int, int), TextPainter> _index = {};

  static const _suits = [
    Tokens.colorRychlikSuit1,
    Tokens.colorRychlikSuit2,
    Tokens.colorRychlikSuit3,
    Tokens.colorRychlikSuit4,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sc = scene, s = sc.state, v = sc.view;
    if (sc.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final radius = Radius.circular(v.cardW * 0.25);
    final felt = RRect.fromRectAndRadius(Offset.zero & size, radius);
    final cloth = sc.table, rim = sc.edge;
    canvas.drawRRect(
      felt,
      cloth != null ? texturePaint(cloth, size.width * 0.5) : (Paint()..color = const Color(Tokens.colorRychlikFelt)),
    );
    if (rim != null) {
      canvas.drawRRect(
        felt.deflate(v.cardW * 0.04),
        texturePaint(rim, size.width * 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = v.cardW * 0.08,
      );
    }
    final place = Paint()..color = const Color(Tokens.colorRychlikPlace);
    void empty(Rect r) => canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12)), place);
    void ring(Rect r, int color, double width) => canvas.drawRRect(
      RRect.fromRectAndRadius(r.inflate(width / 2), Radius.circular(r.width * 0.14)),
      Paint()
        ..color = Color(color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );

    for (var p = 0; p < 2; p++) {
      final side = v.side(p);
      s.side[p].isEmpty ? empty(side) : _tiles.back(canvas, side);
      final pile = v.pile(p);
      final cards = s.piles[p];
      if (cards.length > 1) _face(canvas, pile.translate(-v.cardW * 0.06, -v.cardW * 0.04), cards[cards.length - 2]);
      _face(canvas, pile, cards.last);
      if (sc.targets.contains(p)) ring(pile, Tokens.colorRychlikTarget, v.cardW * 0.08);
      if (sc.hint?.pile == p) ring(pile, Tokens.colorRychlikSelected, v.cardW * 0.06);
    }
    for (final seat in Seat.values) {
      final st = v.stock(seat);
      final n = s.stockOf(seat).length;
      if (n == 0) empty(st);
      for (var i = math.min(n, 3) - 1; i >= 0; i--) {
        _tiles.back(canvas, st.translate(0, (seat == Seat.a ? -1 : 1) * i * v.cardW * 0.05));
      }
      final row = s.rowOf(seat);
      for (var i = 0; i < row.length; i++) {
        var r = v.slot(seat, i);
        empty(r);
        if (row[i] < 0 || sc.drags.any((d) => d.seat == seat && d.slot == i)) continue;
        final t0 = sc.shaking[(seat, i)];
        if (t0 != null && sc.now - t0 < sc.bounceMs) {
          r = r.translate(math.sin((sc.now - t0) / 30) * v.cardW * 0.08, 0);
        }
        _face(canvas, r, row[i], turned: seat == Seat.b);
        if (sc.selected[seat] == i) ring(r, Tokens.colorRychlikSelected, v.cardW * 0.07);
        if (sc.hint?.seat == seat && sc.hint?.slot == i) ring(r, Tokens.colorRychlikTarget, v.cardW * 0.06);
      }
    }
    // Dragged cards on top, a little bigger, centred under the finger.
    for (final d in sc.drags) {
      final card = s.rowOf(d.seat)[d.slot];
      if (card < 0) continue;
      final r = v.slot(d.seat, d.slot);
      _face(
        canvas,
        Rect.fromCenter(center: d.at, width: r.width * 1.1, height: r.height * 1.1),
        card,
        turned: d.seat == Seat.b,
      );
    }
  }

  /// A number card drawn by code, centrally symmetric (4.2): index in two opposite corners, pips in the middle.
  void _face(Canvas canvas, Rect r, int card, {bool turned = false}) {
    final c = scene.state.config;
    final rank = c.rankOf(card);
    final color = Color(_suits[c.colorOf(card) % _suits.length]);
    canvas.save();
    if (turned) {
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(math.pi);
      canvas.translate(-r.center.dx, -r.center.dy);
    }
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12));
    canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorCardFrame));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardFrameEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.03,
    );
    final tp = _indexOf(rank, c.colorOf(card), color, r.height * 0.2);
    final pad = r.width * 0.08;
    tp.paint(canvas, r.topLeft + Offset(pad, pad * 0.6));
    canvas.save();
    canvas.translate(r.right - pad, r.bottom - pad * 0.6);
    canvas.rotate(math.pi);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
    final pip = Paint()..color = color;
    final box = Rect.fromCenter(center: r.center, width: r.width * 0.36, height: r.height * 0.5);
    for (final (x, y) in _pips(rank)) {
      canvas.drawCircle(box.center + Offset(x * box.width / 2, y * box.height / 2), r.width * 0.075, pip);
    }
    canvas.restore();
  }

  static TextPainter _indexOf(int rank, int suit, Color color, double size) => _index.putIfAbsent(
    (rank, suit, size.round()),
    () => TextPainter(
      text: TextSpan(
        text: '$rank',
        style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w800, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  /// Pip positions in [-1, 1]², all centrally symmetric so the card reads the same from both edges.
  static List<(double, double)> _pips(int rank) {
    const third = 1 / 3, twoThirds = 2 / 3;
    final corners = [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)];
    final sides = [(-1.0, 0.0), (1.0, 0.0)];
    final four = [
      (-1.0, -1.0),
      (1.0, -1.0),
      (-1.0, -third),
      (1.0, -third),
      (-1.0, third),
      (1.0, third),
      (-1.0, 1.0),
      (1.0, 1.0),
    ];
    return switch (rank) {
      1 => [(0, 0)],
      2 => [(0, -1), (0, 1)],
      3 => [(0, -1), (0, 0), (0, 1)],
      4 => corners,
      5 => [...corners, (0, 0)],
      6 => [...corners, ...sides],
      7 => [...corners, ...sides, (0, 0)],
      8 => [...corners, ...sides, (0, -0.5), (0, 0.5)],
      9 => [...four, (0, 0)],
      10 => [...four, (0, -twoThirds), (0, twoThirds)],
      _ => [for (var i = 0; i < rank; i++) (math.cos(i * 2 * math.pi / rank), math.sin(i * 2 * math.pi / rank))],
    };
  }

  @override
  bool shouldRepaint(RychlikPainter old) => true;
}
