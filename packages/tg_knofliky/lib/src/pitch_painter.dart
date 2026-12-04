part of 'game.dart';

/// The pitch from above in rules coordinates (A defends the bottom goal), turned 180° when [flip], then tilted.
/// Buttons are drawn by code in the team colours (spec "Sloty": later the world's faces).
class _PitchPainter extends CustomPainter {
  _PitchPainter(this.g, this.size);

  final _KnoflikyGameState g;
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
    final outer = Rect.fromPoints(view.p(-rail, -rail), view.p(c.w + rail, c.h + rail));
    final rim = RRect.fromRectAndRadius(outer, Radius.circular(view.k * rail));
    final edgeImg = g._edgeImg;
    if (edgeImg != null) {
      paintTexture(canvas, edgeImg, outer, tileDp: outer.width / 2, rrect: rim);
    } else {
      canvas.drawRRect(rim, Paint()..color = const Color(Tokens.colorKnoflikyEdge));
    }
    _goals(canvas, view);
    _grass(canvas, view);
    _lines(canvas, view);
    final bodies = g._shown ?? g._st.bodies;
    final mover = g._shown == null && g.playing && !g._busy ? g._st.turn : null;
    for (var i = 0; i < 6; i++) {
      final seat = i < 3 ? Seat.a : Seat.b;
      final ring = seat == mover && !g.isGuide(g.phys(seat));
      final held = ring && g._drag?.piece == i % 3;
      _button(canvas, view.p(bodies[i].x, bodies[i].y), view.k * c.buttonR, seat, i % 3, ring: ring, held: held);
    }
    _ball(canvas, view.p(bodies[ballIndex].x, bodies[ballIndex].y), view.k * c.ballR);
    _aim(canvas, view);
    canvas.restore();
  }

  void _grass(Canvas canvas, WorldView view) {
    final c = g._g;
    canvas.drawRect(
      Rect.fromPoints(view.p(0, 0), view.p(c.w, c.h)),
      Paint()..color = const Color(Tokens.colorKnoflikyGrass),
    );
    final stripe = Paint()..color = const Color(Tokens.colorKnoflikyGrassStripe);
    for (var i = 0; i < 8; i += 2) {
      canvas.drawRect(Rect.fromPoints(view.p(0, c.h * i / 8), view.p(c.w, c.h * (i + 1) / 8)), stripe);
    }
  }

  /// The nets behind both goal lines, each edged in its defender's team colour; a mouth widened by Fér hra
  /// (`goalHalfOf`) is drawn as wide as the rules play it.
  void _goals(Canvas canvas, WorldView view) {
    final c = g._g;
    final rc = g._st.config;
    for (final (y0, y1, color, seat) in [
      (-c.goalDepth.toDouble(), 0.0, Tokens.colorTeamA, Seat.a),
      (c.h.toDouble(), (c.h + c.goalDepth).toDouble(), Tokens.colorTeamB, Seat.b),
    ]) {
      final half = rc.goalHalfOf(seat);
      final l = c.w / 2 - half, r = c.w / 2 + half;
      final net = Rect.fromPoints(view.p(l, y0), view.p(r, y1));
      canvas.drawRect(net, Paint()..color = const Color(Tokens.colorKnoflikyNet));
      canvas.drawRect(
        net,
        Paint()
          ..color = Color(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, view.k * 500),
      );
    }
  }

  void _lines(Canvas canvas, WorldView view) {
    final c = g._g;
    final line = Paint()
      ..color = const Color(Tokens.colorKnoflikyLine)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, view.k * 350);
    canvas.drawRect(Rect.fromPoints(view.p(0, 0), view.p(c.w, c.h)), line);
    canvas.drawLine(view.p(0, c.h / 2), view.p(c.w, c.h / 2), line);
    canvas.drawCircle(view.p(c.w / 2, c.h / 2), view.k * c.h / 9, line);
    final bx = c.goalHalf * 2.0, by = c.h / 7;
    canvas.drawRect(Rect.fromPoints(view.p(c.w / 2 - bx, 0), view.p(c.w / 2 + bx, by)), line);
    canvas.drawRect(Rect.fromPoints(view.p(c.w / 2 - bx, c.h - by), view.p(c.w / 2 + bx, c.h)), line);
  }

  /// A coat button: rim, face and four holes; [ring] marks the mover's buttons, [held] the pulled one.
  void _button(Canvas canvas, Offset o, double r, Seat seat, int piece, {required bool ring, required bool held}) {
    final face = seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
    final rim = seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark;
    canvas.drawCircle(o.translate(r * 0.12, r * 0.12), r, Paint()..color = const Color(Tokens.colorFigureShadow));
    if (ring) {
      canvas.drawCircle(
        o,
        r * (held ? 1.35 : 1.18),
        Paint()
          ..color = const Color(Tokens.colorBoardSelected)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, r * (held ? 0.22 : 0.12)),
      );
    }
    canvas.drawCircle(o, r, Paint()..color = Color(rim));
    final team = seat == Seat.a ? 0 : 1;
    final buttonImg = g._buttonImg;
    final player = g._players[(team, _KnoflikyGameState._roles[piece])];
    if (buttonImg != null) {
      paintProp(canvas, buttonImg, Rect.fromCircle(center: o, radius: r * 0.82));
    } else {
      canvas.drawCircle(o, r * 0.8, Paint()..color = Color(face));
    }
    if (player != null) {
      // The team's player stands on its button, upright for its own seat.
      paintFigureIn(
        canvas,
        player,
        Rect.fromCircle(center: o, radius: r * 0.85),
        angle: team == 0 ? 0 : math.pi,
      );
      return;
    }
    if (buttonImg != null) return;
    final hole = Paint()..color = const Color(Tokens.colorKnoflikyHole);
    for (final (dx, dy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
      canvas.drawCircle(o.translate(dx * r * 0.22, dy * r * 0.22), r * 0.1, hole);
    }
  }

  void _ball(Canvas canvas, Offset o, double r) {
    canvas.drawCircle(o.translate(r * 0.15, r * 0.15), r, Paint()..color = const Color(Tokens.colorFigureShadow));
    final ballImg = g._ballImg;
    if (ballImg != null) {
      paintProp(canvas, ballImg, Rect.fromCircle(center: o, radius: r * 1.05));
      return;
    }
    canvas.drawCircle(o, r, Paint()..color = const Color(Tokens.colorKnoflikyBallEdge));
    canvas.drawCircle(o, r * 0.85, Paint()..color = const Color(Tokens.colorKnoflikyBall));
    canvas.drawCircle(o, r * 0.3, Paint()..color = const Color(Tokens.colorKnoflikyBallEdge));
  }

  /// The aiming line of the pull and the guide's hint: direction of the flick, length by power (Fér hra: × the
  /// seat's `aim_scale`).
  void _aim(Canvas canvas, WorldView view) {
    final c = g._g;
    final st = g._st;
    void arrow(int piece, Seat seat, double angle, int power, int color, double width) {
      final b = st.bodies[bodyOf(seat, piece)];
      final len = c.aimLen * power / 100 * g._aimScale(seat);
      final end = Offset(b.x + math.cos(angle) * len, b.y + math.sin(angle) * len);
      canvas.drawLine(
        view.p(b.x, b.y),
        view.p(end.dx, end.dy),
        Paint()
          ..color = Color(color)
          ..strokeWidth = math.max(2, view.k * width)
          ..strokeCap = StrokeCap.round,
      );
    }

    final d = g._drag;
    if (d != null) {
      final p = g._pull(d, size);
      if (p != null) arrow(d.piece, st.turn, math.atan2(p.dy, p.dx), p.power, Tokens.colorKnoflikyAim, c.ballR * 0.5);
    }
    final h = g._hint;
    if (h != null && h.action.by != null) {
      final a = h.action;
      arrow(a.piece, a.by!, a.angle * math.pi / 1800, a.power, Tokens.colorKnoflikyHint, c.ballR * 0.7);
    }
  }

  @override
  bool shouldRepaint(_PitchPainter old) => true;
}
