part of 'game.dart';

/// The table in flat seat-A coordinates (physical A at the bottom): a target disc in the middle, and for each
/// physical seat a tray between the disc and its edge and a row of the offered dice along its edge.
class TrefaCourt {
  TrefaCourt(this.size, this.pool);

  final Size size;
  final List<int> pool;

  double get w => size.width;
  double get h => size.height;
  Offset get centre => size.center(Offset.zero);
  double get targetR => math.min(w, h) * 0.17;
  double get die => math.min(w / pool.length * 0.7, h * 0.085);

  /// Dice of seat [p] run left to right as that player sees them, so B's row is mirrored.
  double _x(Seat p, double fromLeft) => p == Seat.a ? fromLeft : w - fromLeft;
  double _y(Seat p, double fromOwnEdge) => p == Seat.a ? h - fromOwnEdge : fromOwnEdge;

  Offset poolAt(Seat p, int i) => Offset(_x(p, w * (i + 0.5) / pool.length), _y(p, h * 0.1));

  Rect tray(Seat p) => Rect.fromCenter(center: Offset(w / 2, _y(p, h * 0.29)), width: w * 0.88, height: h * 0.16);

  Offset trayAt(Seat p, int i, int n) => Offset(_x(p, w / 2 + (i - (n - 1) / 2) * die * 1.5), tray(p).center.dy);

  /// The pool die under a table-local tap of [p] (dice stand upright on their projected spot), else -1.
  int poolHit(Seat p, Offset local, TableProjection pr) {
    for (var i = 0; i < pool.length; i++) {
      final at = poolAt(p, i);
      if ((pr.toScreen(at) - local).distance <= die * pr.depthScale(at) * 0.7) return i;
    }
    return -1;
  }

  bool trayHit(Seat p, Offset local, TableProjection pr) => tray(p).contains(pr.toBoard(local));
}

/// One die to draw: where, its type and face, a roll frame and whether it is picked.
typedef _DieLook = ({Offset at, DieType type, int face, double angle, double lift, bool held, double side});

class _TrefaPainter extends CustomPainter {
  _TrefaPainter(this.g, this.c, this.pr);

  final _TrefaGameState g;
  final TrefaCourt c;
  final TableProjection pr;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(pr.matrix);
    _flat(canvas);
    canvas.restore();
    final dice = g._diceLooks(c)..sort((a, b) => a.at.dy.compareTo(b.at.dy));
    for (final d in dice) {
      final k = pr.depthScale(d.at);
      g._dice.paint(
        canvas,
        pr.toScreen(d.at) - Offset(0, d.lift * d.side * 0.5 * k),
        d.side * k,
        d.type,
        d.face,
        angle: d.angle,
        held: d.held,
        sheet: g._sheets[d.type],
      );
    }
  }

  void _flat(Canvas canvas) {
    final r = Radius.circular(c.w * 0.04);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & c.size, r),
      Paint()..color = const Color(Tokens.colorTrefaGround),
    );
    for (final p in Seat.values) {
      final t = RRect.fromRectAndRadius(c.tray(p), Radius.circular(c.tray(p).height * 0.25));
      final ready = g._physToMove == p && g.playing && !g._busy;
      canvas.drawRRect(t, Paint()..color = const Color(Tokens.colorTrefaTray));
      canvas.drawRRect(
        t,
        Paint()
          ..color = Color(ready ? Tokens.colorDiceHeld : Tokens.colorTrefaTrayEdge)
          ..style = PaintingStyle.stroke
          ..strokeWidth = c.die * 0.08,
      );
      for (var i = 0; i < c.pool.length; i++) {
        canvas.drawCircle(c.poolAt(p, i), c.die * 0.68, Paint()..color = const Color(Tokens.colorTrefaSlot));
      }
    }
    final rings = [Tokens.colorTrefaRing, Tokens.colorTrefaRingAlt, Tokens.colorTrefaRing, Tokens.colorTrefaBull];
    for (var i = 0; i < rings.length; i++) {
      canvas.drawCircle(c.centre, c.targetR * (1 - i * 0.2), Paint()..color = Color(rings[i]));
    }
    // The target twice: the lower copy faces A, the upper one is turned to B (spec "Naproti").
    final tp = g._number(g._shownTarget, c.targetR * 0.62);
    for (final p in Seat.values) {
      canvas.save();
      canvas.translate(c.centre.dx, c.centre.dy);
      if (p == Seat.b) canvas.rotate(math.pi);
      tp.paint(canvas, Offset(-tp.width / 2, c.targetR * 0.5 - tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TrefaPainter old) => true;
}
