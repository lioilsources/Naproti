part of 'game.dart';

/// The field from above in rules coordinates (A throws from the bottom), turned 180° when [flip], then tilted.
class _FieldPainter extends CustomPainter {
  _FieldPainter(this.g, this.size);

  final _PetanqueGameState g;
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
    final outer = Rect.fromPoints(view.p(-rail, -rail), view.p(c.fieldW + rail, c.fieldH + rail));
    final sand = Rect.fromPoints(view.p(0, 0), view.p(c.fieldW, c.fieldH));
    final round = Radius.circular(view.k * rail);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer.inflate(2), round),
      Paint()..color = const Color(Tokens.colorPetanqueBoardEdge),
    );
    final edgeImg = g._edgeImg;
    if (edgeImg != null) {
      paintTexture(canvas, edgeImg, outer, tileDp: outer.width / 2, rrect: RRect.fromRectAndRadius(outer, round));
    } else {
      canvas.drawRRect(RRect.fromRectAndRadius(outer, round), Paint()..color = const Color(Tokens.colorPetanqueBoard));
    }
    canvas.drawRect(sand, Paint()..color = const Color(Tokens.colorPetanqueSand));
    _grain(canvas, view);
    final line = Paint()
      ..color = const Color(Tokens.colorPetanqueLine)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, view.k * c.ballR * 0.15);
    canvas.drawLine(view.p(0, c.fieldH ~/ 2), view.p(c.fieldW, c.fieldH ~/ 2), line);
    for (final s in Seat.values) {
      final st = g._st.config.start(s);
      canvas.drawCircle(view.p(st.x, st.y), view.k * c.ballR * 1.6, line);
    }
    final shown = g._shown ?? (jack: g._st.jack, balls: g._st.balls);
    _thrower(canvas, view);
    _lines(canvas, view);
    final point = g._shown == null || g._roundEnd != null
        ? pointBalls(g._st.config, shown.balls, shown.jack)
        : const <int>[];
    for (var i = 0; i < shown.balls.length; i++) {
      final b = shown.balls[i];
      _ball(canvas, view.p(b.x, b.y), view.k * c.ballR, b.by, point.contains(i));
    }
    final j = view.p(shown.jack.x, shown.jack.y);
    // Fér hra (8.4): a seat with a bigger jack zone sees a halo in its team colour.
    for (final (seat, color) in [(Seat.a, Tokens.colorTeamADark), (Seat.b, Tokens.colorTeamBDark)]) {
      final t = g._st.config.targetOf(seat);
      if (t <= 1000) continue;
      canvas.drawCircle(
        j,
        view.k * c.jackR * t / 1000,
        Paint()
          ..color = Color(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, view.k * c.jackR * 0.2),
      );
    }
    final jackImg = g._jackImg;
    if (jackImg != null) {
      paintProp(canvas, jackImg, Rect.fromCircle(center: j, radius: view.k * c.jackR * 1.2));
    } else {
      canvas.drawCircle(j, view.k * c.jackR * 1.15, Paint()..color = const Color(Tokens.colorPetanqueJackEdge));
      canvas.drawCircle(j, view.k * c.jackR, Paint()..color = const Color(Tokens.colorPetanqueJack));
    }
    canvas.restore();
  }

  /// The team to throw: its figure stands at its own edge behind the start circle, facing its seat.
  void _thrower(Canvas canvas, WorldView view) {
    if (g._shown != null || g._st.over || !g.playing) return;
    final seat = g._st.turn;
    final sheet = g._throwers[seat == Seat.a ? 0 : 1];
    if (sheet == null) return;
    final c = g._g;
    final rail = g._rail;
    final st = g._st.config.start(seat);
    final a = seat == Seat.a;
    paintFigure(
      canvas,
      sheet,
      view.p(st.x, a ? -rail : c.fieldH + rail),
      view.k * (c.startInset + rail) * 1.3,
      angle: a ? 0 : math.pi,
    );
  }

  /// A few fixed sand grains so the field does not look flat.
  void _grain(Canvas canvas, WorldView view) {
    final c = g._g;
    final p = Paint()..color = const Color(Tokens.colorPetanqueSandGrain);
    for (var i = 0; i < 60; i++) {
      final x = (i * 7919) % c.fieldW, y = (i * 104729) % c.fieldH;
      canvas.drawCircle(view.p(x, y), math.max(1, view.k * c.ballR * 0.12), p);
    }
  }

  /// World direction of a throw by [seat] at [angle] (thrower's frame), unit length.
  Offset _dir(Seat seat, int angle) {
    final f = seat == Seat.a ? 1.0 : -1.0;
    final v = Offset(f * angle, f * 1000);
    return v / v.distance;
  }

  /// The aiming line of the drag (length grows with power) and the guide's hint, from the thrower's start.
  void _lines(Canvas canvas, WorldView view) {
    final c = g._g;
    final seat = g._st.turn;
    final st = g._st.config.start(seat);
    final from = view.p(st.x, st.y);
    final d = g._drag;
    final angle = d == null ? null : g._angleOf(d);
    if (d != null && d.power > 0 && angle != null) {
      final end = _dir(seat, angle) * (c.guideLen * (0.3 + 0.7 * d.power / 100) * g._aimScale(seat));
      canvas.drawLine(
        from,
        view.p(st.x + end.dx, st.y + end.dy),
        Paint()
          ..color = const Color(Tokens.colorPetanqueAim)
          ..strokeWidth = math.max(1.5, view.k * c.ballR * 0.3)
          ..strokeCap = StrokeCap.round,
      );
      _ball(canvas, from, view.k * c.ballR, seat, false);
    }
    final h = g._hint;
    if (h != null) {
      final end = _dir(seat, h.angle) * (c.guideLen * g._aimScale(seat));
      canvas.drawLine(
        from,
        view.p(st.x + end.dx, st.y + end.dy),
        Paint()
          ..color = const Color(Tokens.colorPetanqueHint)
          ..strokeWidth = math.max(2, view.k * c.ballR * 0.4)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _ball(Canvas canvas, Offset o, double r, Seat by, bool point) {
    if (point) {
      canvas.drawCircle(
        o,
        r * 1.35,
        Paint()
          ..color = const Color(Tokens.colorPetanqueBest)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, r * 0.2),
      );
    }
    canvas.drawCircle(o.translate(r * 0.12, r * 0.12), r, Paint()..color = const Color(Tokens.colorPetanqueBallEdge));
    canvas.drawCircle(o, r, Paint()..color = Color(by == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB));
    final stoneImg = g._stoneImg;
    if (stoneImg != null) {
      paintProp(canvas, stoneImg, Rect.fromCircle(center: o, radius: r * 0.78));
      return;
    }
    canvas.drawCircle(
      o.translate(-r * 0.3, -r * 0.3),
      r * 0.3,
      Paint()..color = const Color(Tokens.colorPetanqueBallShine),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
