part of 'game.dart';

/// The field in thrower coordinates: the thrower's edge at the bottom, the shelf with the pyramid at the far side.
/// [angle] turns it about the centre to the thrower (4.2), [projection] tilts it (4.8).
class _Field {
  _Field(this.size, this.c, {required this.projection, required this.angle})
    : view = WorldView.fit(size, 0, 0, c.fieldW.toDouble(), c.fieldH.toDouble());

  final Size size;
  final PlechovkyConfig c;
  final TableProjection projection;
  final double angle;
  final WorldView view;

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final p = projection.toBoard(local) - size.center(Offset.zero);
    final co = math.cos(-angle), si = math.sin(-angle);
    return size.center(Offset.zero) + Offset(p.dx * co - p.dy * si, p.dx * si + p.dy * co);
  }

  /// Screen direction of a throw at [deg] degrees.
  Offset dir(int deg) => Offset(math.sin(deg * math.pi / 180), -math.cos(deg * math.pi / 180));
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.g, this.f);

  final _PlechovkyGameState g;
  final _Field f;

  Paint _fill(int color) => Paint()..color = Color(color);

  @override
  void paint(Canvas canvas, Size size) {
    final v = f.view, c = f.c;
    canvas.save();
    canvas.transform(f.projection.matrix);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      _fill(Tokens.colorPlechovkyGround),
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(f.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    final stripe = _fill(Tokens.colorPlechovkyGroundStripe);
    for (var y = 0; y < c.fieldH; y += 20000) {
      canvas.drawRect(Rect.fromPoints(v.p(0, y), v.p(c.fieldW, y + 10000)), stripe);
    }
    canvas.drawRect(
      Rect.fromLTRB(0, size.height * (1 - g._g.throwZone), size.width, size.height),
      _fill(Tokens.colorPlechovkyThrowZone),
    );
    final s = c.shelf;
    final shelf = Rect.fromPoints(v.p(s[0], s[1]), v.p(s[2], s[3]));
    canvas.drawRect(shelf.inflate(v.k * 800), _fill(Tokens.colorPlechovkyShelf));
    canvas.drawRect(shelf, _fill(Tokens.colorPlechovkyShelfTop));
    _cans(canvas);
    _ball(canvas);
    _aim(canvas);
    canvas.restore();
  }

  /// Far rows first, so the base covers the foot of the cans standing on it.
  void _cans(Canvas canvas) {
    final a = g._anim;
    final List<({int x, int y, bool up, bool lying})> cans;
    if (a == null) {
      cans = [for (final k in g._st.cans) (x: k.x, y: k.y, up: k.up, lying: !k.up)];
    } else {
      final n = g._shownSteps(g._frame.value);
      if (n >= a.steps.length) {
        cans = [for (final k in a.after) (x: k.x, y: k.y, up: k.up, lying: !k.up)];
      } else {
        final step = a.steps[math.max(0, n)];
        cans = [
          for (var i = 0; i < a.before.cans.length; i++)
            (
              x: step[i + 1].x,
              y: step[i + 1].y,
              up: a.before.cans[i].up && step[i + 1].on,
              lying: !a.before.cans[i].up || !step[i + 1].on,
            ),
        ];
      }
    }
    final order = [for (var i = 0; i < cans.length; i++) i]..sort((x, y) => cans[y].y.compareTo(cans[x].y));
    for (final i in order) {
      final k = cans[i];
      if (k.x < 0 || k.x > f.c.fieldW || k.y < 0 || k.y > f.c.fieldH) continue;
      if (k.up) {
        _can(canvas, f.view.p(k.x, k.y), canRow(i), lying: false);
      } else if (k.lying) {
        _can(canvas, f.view.p(k.x, k.y), 0, lying: true);
      }
    }
  }

  void _can(Canvas canvas, Offset foot, int row, {required bool lying}) {
    final v = f.view, c = f.c;
    final w = v.k * c.canR * 2;
    final img = g._canImage;
    final h = img == null ? w * 1.3 : w * img.height / img.width;
    // Upper rows stand on the row below: lifted so the pyramid reads from the thrower's side.
    final lift = row * math.max(0.0, h - v.k * c.rowDy);
    canvas.save();
    canvas.translate(foot.dx, foot.dy - lift);
    if (lying) canvas.rotate(math.pi / 2);
    final body = Rect.fromLTWH(-w / 2, -h + w * 0.25, w, h);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.12, w * 0.2), width: w * 1.1, height: w * 0.5),
      _fill(Tokens.colorFigureShadow),
    );
    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      canvas.drawImageRect(img, src, body, Paint()..filterQuality = FilterQuality.medium);
    } else {
      final rr = RRect.fromRectAndRadius(body, Radius.circular(w * 0.12));
      canvas.drawRRect(rr, _fill(Tokens.colorPlechovkyCan));
      canvas.drawRect(Rect.fromLTWH(body.left, body.top + h * 0.35, w, h * 0.3), _fill(Tokens.colorPlechovkyCanBand));
      canvas.drawOval(Rect.fromLTWH(body.left, body.top - w * 0.12, w, w * 0.3), _fill(Tokens.colorPlechovkyCanRim));
    }
    canvas.restore();
  }

  /// The ball in flight, under the thrower's finger, or waiting on the throw line.
  void _ball(Canvas canvas) {
    final v = f.view, c = f.c;
    Offset? at;
    final a = g._anim;
    if (a != null) {
      final n = g._shownSteps(g._frame.value);
      if (n < a.steps.length) {
        final b = a.steps[math.max(0, n)][0];
        if (b.on) at = v.p(b.x, b.y);
      }
    } else if (!g._st.over) {
      final aim = g._aim;
      final x = aim == null ? (c.laneX[0] + c.laneX[1]) ~/ 2 : v.toWorld(aim.down).x.clamp(c.laneX[0], c.laneX[1]);
      at = v.p(x, c.throwY);
    }
    if (at == null) return;
    final r = math.max(4.0, v.k * c.ballROf(a?.before.turn ?? g._st.turn));
    final img = g._ballImage;
    canvas.drawCircle(at + Offset(r * 0.25, r * 0.3), r, _fill(Tokens.colorFigureShadow));
    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      canvas.drawImageRect(img, src, Rect.fromCircle(center: at, radius: r), Paint());
    } else {
      canvas.drawCircle(at, r, _fill(Tokens.colorPlechovkyBall));
      canvas.drawCircle(at - Offset(r * 0.35, r * 0.35), r * 0.3, _fill(Tokens.colorPlechovkyBallShine));
    }
  }

  /// The swipe's throw and the hint's throw as arrows from the release point.
  void _aim(Canvas canvas) {
    if (g._anim != null || g._st.over) return;
    final v = f.view, c = f.c;
    final paint = Paint()
      ..color = const Color(Tokens.colorPlechovkyAim)
      ..strokeWidth = math.max(2, f.size.width * 0.012)
      ..strokeCap = StrokeCap.round;
    final full = f.size.height * g._g.dragFullShare;
    // Fér hra (8.4): the helped thrower's arrow is longer (× `aim_scale`).
    final scale = g._aimScale(g._st.turn);
    void arrow(int x, int deg, int power) {
      final from = v.p(x, c.throwY);
      final end = from + f.dir(deg) * (full * power / 100 * scale);
      canvas.drawLine(from, end, paint);
      canvas.drawCircle(end, paint.strokeWidth * 1.6, paint);
    }

    final aim = g._aim;
    if (aim != null) {
      final a = g._fromSwipe(f, aim.down, aim.at);
      if (a != null) arrow(a.x, a.angle, a.power);
    }
    final hint = g._hint?.action;
    if (hint != null && hint.by == g._st.turn) arrow(hint.x, hint.angle, hint.power);
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
