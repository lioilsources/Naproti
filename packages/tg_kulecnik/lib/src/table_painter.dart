part of 'game.dart';

const _groupColors = [
  Tokens.colorKulecnikBall1,
  Tokens.colorKulecnikBall2,
  Tokens.colorKulecnikBall3,
  Tokens.colorKulecnikBall4,
  Tokens.colorKulecnikBall5,
  Tokens.colorKulecnikBall6,
  Tokens.colorKulecnikBall7,
];

/// The table from above in rules coordinates (A breaks from the bottom), turned 180° when [flip], then tilted.
class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.size);

  final _KulecnikGameState g;
  final Size size;

  @override
  void paint(Canvas canvas, Size _) {
    final c = g._g;
    final view = g._world(size);
    canvas.save();
    canvas.transform(g._projection(size).matrix);
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final rail = g._rail;
    final outer = Rect.fromPoints(view.p(-rail, -rail), view.p(c.tableW + rail, c.tableH + rail));
    final felt = Rect.fromPoints(view.p(0, 0), view.p(c.tableW, c.tableH));
    final round = Radius.circular(view.k * rail);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer.inflate(3), round),
      Paint()..color = const Color(Tokens.colorKulecnikRailEdge),
    );
    final railArt = g._railArt, feltArt = g._felt;
    if (railArt != null) {
      paintTexture(canvas, railArt, RRect.fromRectAndRadius(outer, round), tile: felt.shortestSide / 3);
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(outer, round), Paint()..color = const Color(Tokens.colorKulecnikRail));
    }
    if (feltArt != null) {
      paintTexture(canvas, feltArt, RRect.fromRectAndRadius(felt, Radius.zero));
    } else {
      canvas.drawRect(felt, Paint()..color = const Color(Tokens.colorKulecnikFelt));
    }
    // The pockets as big as they count for the seat to move (a helped seat has bigger ones, 8.4).
    final pockets = g._st.config.shotConfig(g._st.turn).pockets;
    final pocket = Paint()..color = const Color(Tokens.colorKulecnikPocket);
    final pocketArt = g._pocketArt;
    for (var i = 0; i < pockets.length; i += 3) {
      final o = view.p(pockets[i], pockets[i + 1]), r = view.k * pockets[i + 2];
      if (pocketArt == null) {
        canvas.drawCircle(o, r, pocket);
        continue;
      }
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
      paintCover(canvas, pocketArt, Rect.fromCircle(center: o, radius: r));
      canvas.restore();
    }
    final balls = g._shown ?? g._st.balls;
    final cue = view.p(balls[0].x, balls[0].y);
    _lines(canvas, view, cue);
    for (var n = 0; n < balls.length; n++) {
      if (balls[n].on) _ball(canvas, view.p(balls[n].x, balls[n].y), view.k * c.ballR, n);
    }
    _stick(canvas, view, cue);
    canvas.restore();
  }

  /// The aiming line of the drag (direction only, `guide_len`) and the guide's hint.
  void _lines(Canvas canvas, WorldView view, Offset cue) {
    final c = g._g;
    final d = g._drag;
    if (d != null && d.power > 0) {
      final aim = g._aimOf(d);
      if (aim != null) {
        // A helped seat's line is longer (× aim_scale, 8.4); the shot itself only takes the direction.
        final b = g._st.balls[0];
        final k = g._aimScale(g.phys(g._st.turn));
        canvas.drawLine(
          cue,
          view.p(b.x + (aim.x - b.x) * k, b.y + (aim.y - b.y) * k),
          Paint()
            ..color = const Color(Tokens.colorKulecnikAim)
            ..strokeWidth = math.max(1.5, view.k * c.ballR * 0.35),
        );
      }
    }
    final h = g._hint;
    if (h != null) {
      final b = g._st.balls[0];
      final v = Offset((h.x - b.x).toDouble(), (h.y - b.y).toDouble());
      if (v.distance > 0) {
        final end = Offset(b.x + v.dx / v.distance * c.guideLen, b.y + v.dy / v.distance * c.guideLen);
        canvas.drawLine(
          cue,
          view.p(end.dx, end.dy),
          Paint()
            ..color = const Color(Tokens.colorKulecnikHint)
            ..strokeWidth = math.max(2, view.k * c.ballR * 0.5),
        );
      }
    }
  }

  /// The cue stick behind the cue ball, pulled back with the power.
  void _stick(Canvas canvas, WorldView view, Offset cue) {
    final c = g._g;
    final d = g._drag;
    if (d == null || d.power == 0) return;
    final v = d.now - d.start;
    if (v.distance < 1e-6) return;
    // Screen direction of the shot (world y is up).
    final dir = Offset(v.dx, -v.dy) / v.distance;
    final r = view.k * c.ballR;
    final gap = r * (1.4 + 4 * d.power / 100);
    final tip = cue - dir * gap;
    final end = tip - dir * (size.height * 0.4);
    final art = g._cueArt;
    if (art != null) {
      // The world's cue lies horizontally with its tip on the right: turn it along the shot.
      final len = size.height * 0.4, w = len * art.height / art.width;
      canvas.save();
      canvas.translate(tip.dx, tip.dy);
      canvas.rotate(math.atan2(dir.dy, dir.dx));
      paintCover(canvas, art, Rect.fromLTWH(-len, -w / 2, len, w));
      canvas.restore();
      return;
    }
    canvas.drawLine(
      tip,
      end,
      Paint()
        ..color = const Color(Tokens.colorKulecnikCue)
        ..strokeWidth = math.max(3, r * 0.7)
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(tip, math.max(1.5, r * 0.35), Paint()..color = const Color(Tokens.colorKulecnikCueTip));
  }

  void _ball(Canvas canvas, Offset o, double r, int n) {
    final edge = Paint()..color = const Color(Tokens.colorKulecnikBallEdge);
    canvas.drawCircle(o.translate(r * 0.12, r * 0.12), r, edge);
    final art = g._ballArt[n];
    if (art != null) {
      paintDisc(canvas, art, o, r);
      return;
    }
    final base = switch (n) {
      0 => Tokens.colorKulecnikCueBall,
      8 => Tokens.colorKulecnikEight,
      < 8 => _groupColors[n - 1],
      _ => Tokens.colorKulecnikStripe,
    };
    canvas.drawCircle(o, r, Paint()..color = Color(base));
    if (n > 8) {
      // Stripe: a band of the group colour across a white ball.
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
      canvas.drawRect(
        Rect.fromCenter(center: o, width: 2 * r, height: r * 1.1),
        Paint()..color = Color(_groupColors[n - 9]),
      );
      canvas.restore();
    }
    if (n != 0) {
      canvas.drawCircle(o, r * 0.38, Paint()..color = const Color(Tokens.colorKulecnikStripe));
    }
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
