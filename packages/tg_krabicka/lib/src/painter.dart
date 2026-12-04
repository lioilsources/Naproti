import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart' show SpriteSheet;
import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board.dart';

/// One tile as drawn now: [down] 0 = standing, 1 = flipped down (between = the flip), picked by the mover or
/// shown by a hint.
typedef KrabickaTileLook = ({double down, bool picked, bool hinted});

/// One box as drawn now: a look per tile (index t − 1) and the digit turn (π faces the top seat).
typedef KrabickaBoxLook = ({List<KrabickaTileLook> tiles, double turn});

/// One die in the tray: face, spin, hop, and whether it waits for a tap.
typedef KrabickaDieLook = ({int face, double angle, double lift, bool ready});

/// The flat table drawn by code (L0, specs/games/krabicka.md "Sloty"): felt, two boxes with tiles, the tray,
/// and the dice standing upright over it.
class KrabickaTablePainter extends CustomPainter {
  KrabickaTablePainter({
    required this.board,
    required this.projection,
    required this.thickness,
    required this.boxes,
    required this.dieType,
    required this.dice,
    required this.dicePainter,
    this.dieSheet,
  });

  final KrabickaBoard board;
  final TableProjection projection;
  final double thickness;
  final Map<Seat, KrabickaBoxLook> boxes;
  final DieType dieType;
  final List<KrabickaDieLook> dice;
  final DicePainter dicePainter;
  final SpriteSheet? dieSheet;

  static final Map<String, TextPainter> _digits = {};

  @override
  void paint(Canvas canvas, Size size) {
    final s = board.side;
    final pr = projection;
    final tilt = (pr.deg.abs() / 16).clamp(0.0, 1.6);
    if (tilt > 0) {
      final nearY = pr.deg > 0 ? s : 0.0;
      final a = pr.toScreen(Offset(0, nearY)), b = pr.toScreen(Offset(s, nearY));
      final h = thickness * s * tilt * (pr.deg > 0 ? 1 : -1);
      canvas.drawPath(
        Path()..addPolygon([a, b, b + Offset(0, h), a + Offset(0, h)], true),
        Paint()..color = const Color(Tokens.colorBoardEdgeShade),
      );
    }
    canvas.save();
    canvas.transform(pr.matrix);
    _flat(canvas);
    canvas.restore();
    for (var i = 0; i < dice.length; i++) {
      final look = dice[i];
      final at = board.die(i, dice.length);
      final k = pr.depthScale(at);
      dicePainter.paint(
        canvas,
        pr.toScreen(at) - Offset(0, look.lift * board.dieSide * 0.5 * k),
        board.dieSide * k,
        dieType,
        look.face,
        angle: look.angle,
        held: look.ready,
        sheet: dieSheet,
      );
    }
  }

  void _flat(Canvas canvas) {
    final s = board.side;
    final r = s * 0.03;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-r, -r, s + 2 * r, s + 2 * r), Radius.circular(r * 2)),
      Paint()..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s, s), Radius.circular(r * 1.5)),
      Paint()..color = const Color(Tokens.colorKrabickaFelt),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(board.tray, Radius.circular(board.dieSide * 0.4)),
      Paint()..color = const Color(Tokens.colorKrabickaTray),
    );
    for (final p in Seat.values) {
      final look = boxes[p];
      if (look == null) continue;
      final b = board.box(p);
      canvas.drawRRect(
        RRect.fromRectAndRadius(b, Radius.circular(board.pad)),
        Paint()..color = const Color(Tokens.colorKrabickaBox),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(b.deflate(board.pad * 0.5), Radius.circular(board.pad * 0.6)),
        Paint()..color = const Color(Tokens.colorKrabickaBoxInner),
      );
      for (var t = 1; t <= look.tiles.length; t++) {
        _tile(canvas, board.tile(t, p), t, look.tiles[t - 1], look.turn, p);
      }
    }
  }

  /// A standing tile is tall and shows its digit; it falls away from its owner and lies flat and dark.
  void _tile(Canvas canvas, Rect r, int t, KrabickaTileLook look, double turn, Seat owner) {
    final k = look.down.clamp(0.0, 1.0);
    // The tile hinges on its far edge (from the owner): it shrinks towards it while falling.
    final far = owner == Seat.a ? r.top : r.bottom;
    final hStand = r.height * (1 - k), hDown = r.height * 0.45 * k;
    final h = math.max(hStand, hDown);
    final rect = owner == Seat.a ? Rect.fromLTWH(r.left, far, r.width, h) : Rect.fromLTWH(r.left, far - h, r.width, h);
    final standing = k < 0.5;
    final fill = look.picked || look.hinted
        ? Tokens.colorKrabickaTilePick
        : (standing ? Tokens.colorKrabickaTile : Tokens.colorKrabickaTileDown);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(r.width * 0.12));
    canvas.drawRRect(rr, Paint()..color = Color(fill));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorKrabickaTileEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * (look.hinted ? 0.1 : 0.05),
    );
    if (!standing || rect.height < r.height * 0.4) return;
    final key = '$t@${r.width.round()}';
    final tp = _digits.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: '$t',
          style: TextStyle(
            color: const Color(Tokens.colorKrabickaTileInk),
            fontSize: r.width * 0.55,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(turn);
    canvas.scale(1, (rect.height / r.height).clamp(0.4, 1.0));
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(KrabickaTablePainter old) => true;
}
