part of 'game.dart';

/// The field in rules units around the target at (0, 0) (seat A at the bottom, y towards B). It is symmetric about
/// the target (5.3), so it only turns 180° when the draw put rules A at the top ([flip]); [projection] tilts it.
class _Field {
  _Field(this.size, this.g, {required this.projection, required this.flip})
    : view = WorldView.fit(size, -g.fieldW / 2, -g.fieldH / 2, g.fieldW / 2, g.fieldH / 2);

  final Size size;
  final TuningGamesSoupana g;
  final TableProjection projection;
  final bool flip;
  final WorldView view;

  double get halfW => g.fieldW / 2;
  double get halfH => g.fieldH / 2;

  /// Table-local point → field units (undoing the tilt and the turn).
  Offset toField(Offset local) {
    var b = projection.toBoard(local);
    if (flip) b = Offset(size.width - b.dx, size.height - b.dy);
    final w = view.toWorld(b);
    return Offset(w.x, w.y);
  }

  Offset p(num x, num y) => view.p(x, y);
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.s, this.f);

  final _SoupanaGameState s;
  final _Field f;

  @override
  void paint(Canvas canvas, Size size) {
    final g = f.g;
    final k = f.view.k;
    canvas.save();
    canvas.transform(f.projection.matrix);
    if (f.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final field = Rect.fromPoints(f.p(-f.halfW, f.halfH), f.p(f.halfW, -f.halfH));
    final rr = RRect.fromRectAndRadius(field, Radius.circular(k * 3000));
    canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorSoupanaIceOut));
    // The play zone: stones resting outside it leave the field.
    canvas.drawRect(
      Rect.fromPoints(f.p(-f.halfW, g.zoneY), f.p(f.halfW, -g.zoneY)),
      Paint()..color = const Color(Tokens.colorSoupanaIce),
    );
    final line = Paint()
      ..color = const Color(Tokens.colorSoupanaLine)
      ..strokeWidth = math.max(1.5, k * 300);
    for (final y in [-g.zoneY, g.zoneY]) {
      canvas.drawLine(f.p(-f.halfW, y), f.p(f.halfW, y), line);
    }
    final edgeImg = s._edgeImg;
    if (edgeImg != null) {
      // The rim as a band of the world's edge texture.
      final band = math.max(6.0, k * 1200);
      final rim = Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(rr.inflate(band / 2))
        ..addRRect(rr.deflate(band / 2));
      paintTexture(canvas, edgeImg, rr.outerRect.inflate(band / 2), tileDp: field.width / 3, path: rim);
    } else {
      canvas.drawRRect(
        rr,
        Paint()
          ..color = const Color(Tokens.colorSoupanaEdge)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(3, k * 600),
      );
    }
    // The target: rings from the outside in.
    const ringColors = [Tokens.colorSoupanaRing0, Tokens.colorSoupanaRing1, Tokens.colorSoupanaRing2];
    for (var i = 0; i < g.rings.length; i++) {
      canvas.drawCircle(f.p(0, 0), k * g.rings[i], Paint()..color = Color(ringColors[i % ringColors.length]));
    }
    canvas.drawLine(f.p(-f.halfW, 0), f.p(f.halfW, 0), line..strokeWidth = math.max(1, k * 150));
    // Fér hra (8.4): a seat with a bigger target sees its edge in its team colour.
    for (final (seat, color) in [(Seat.a, Tokens.colorTeamADark), (Seat.b, Tokens.colorTeamBDark)]) {
      final r = s._c.houseOf(seat);
      if (r == g.houseR) continue;
      canvas.drawCircle(
        f.p(0, 0),
        k * r,
        Paint()
          ..color = Color(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, k * 300),
      );
    }
    // Each seat's start mark in its team colour.
    for (final (seat, color) in [(Seat.a, Tokens.colorTeamADark), (Seat.b, Tokens.colorTeamBDark)]) {
      final o = f.p(0, seat == Seat.a ? -g.startY : g.startY);
      canvas.drawLine(
        o - Offset(k * 3000, 0),
        o + Offset(k * 3000, 0),
        Paint()
          ..color = Color(color)
          ..strokeWidth = math.max(2, k * 400),
      );
    }
    _pips(canvas, k);
    final hint = s._hint;
    if (hint != null && s._physToMove == hint.seat && !s._busy) {
      _aim(canvas, hint.action, Tokens.colorSoupanaHint, k);
    }
    final d = s._drag;
    if (d != null) {
      final a = s._throwOf(d, s._st.turn, f);
      if (a != null) _aim(canvas, a, Tokens.colorSoupanaAim, k);
    }
    final shown = s._shown ?? [for (final st in s._st.stones) (x: st.x, y: st.y, seat: st.seat)];
    for (final st in shown) {
      _stone(canvas, f.p(st.x, st.y), st.seat, k);
    }
    // The next stone waits on its start mark, the team's thrower crouching behind it.
    if (s._shown == null && !s._st.over && s.phase == TablePhase.play) {
      final seat = s._st.turn;
      final thrower = s._throwers[seat == Seat.a ? 0 : 1];
      if (thrower != null) {
        final a = seat == Seat.a;
        paintFigure(
          canvas,
          thrower,
          f.p(0, a ? -f.halfH : f.halfH),
          k * (f.halfH - g.startY + g.stoneR) * 1.3,
          angle: a ? 0 : math.pi,
        );
      }
      _stone(canvas, f.p(0, seat == Seat.a ? -g.startY : g.startY), seat, k);
    }
    canvas.restore();
  }

  /// Stones each seat has left in this end, as pips beside its start mark.
  void _pips(Canvas canvas, double k) {
    final g = f.g;
    final r = math.max(3.0, k * 500);
    for (final seat in Seat.values) {
      final left = math.max(0, s._st.left(seat));
      final y = seat == Seat.a ? -g.startY : g.startY;
      for (var i = 0; i < g.stones; i++) {
        final o = f.p(f.halfW - 2000 - i * 1600, y);
        canvas.drawCircle(
          o,
          r,
          Paint()
            ..color = Color(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
            ..style = i < left ? PaintingStyle.fill : PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, k * 200),
        );
      }
    }
  }

  /// A dashed line from the thrower's start along the throw; the ring marks its free slide (collisions not shown).
  /// Fér hra (8.4): the helped seat's line runs on past the ring (× `aim_scale`), which makes aiming easier.
  void _aim(Canvas canvas, SoupanaAction a, int color, double k) {
    final g = f.g;
    final fwd = a.by == Seat.a ? 1.0 : -1.0;
    final from = Offset(0, -fwd * g.startY);
    final dir = Offset(fwd * a.angle / 1000, fwd);
    final len = freeSlide(s._c, a.power).toDouble();
    Offset clampF(Offset o) => Offset(o.dx.clamp(-f.halfW, f.halfW), o.dy.clamp(-f.halfH, f.halfH));
    final stop = clampF(from + dir / dir.distance * len);
    final to = clampF(from + dir / dir.distance * len * s._aimScale(a.by!));
    final pa = f.p(from.dx, from.dy), pb = f.p(to.dx, to.dy), ps = f.p(stop.dx, stop.dy);
    final paint = Paint()
      ..color = Color(color)
      ..strokeWidth = math.max(2, k * 400)
      ..strokeCap = StrokeCap.round;
    final total = (pb - pa).distance;
    if (total < 1) return;
    final step = (pb - pa) / total;
    final dash = math.max(6.0, k * 1200);
    for (var t = 0.0; t < total; t += dash * 2) {
      canvas.drawLine(pa + step * t, pa + step * math.min(total, t + dash), paint);
    }
    canvas.drawCircle(
      ps,
      k * g.stoneR,
      Paint()
        ..color = Color(color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2, k * 300),
    );
  }

  void _stone(Canvas canvas, Offset at, Seat seat, double k) {
    final r = math.max(6.0, k * f.g.stoneR);
    final a = seat == Seat.a;
    canvas.drawCircle(at, r, Paint()..color = const Color(Tokens.colorSoupanaStoneEdge));
    canvas.drawCircle(at, r * 0.86, Paint()..color = Color(a ? Tokens.colorTeamA : Tokens.colorTeamB));
    final img = s._stoneImg;
    if (img != null) paintProp(canvas, img, Rect.fromCircle(center: at, radius: r * 0.8));
    // The handle, in the team's dark colour.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: r * 0.9, height: r * 0.34), Radius.circular(r * 0.17)),
      Paint()..color = Color(a ? Tokens.colorTeamADark : Tokens.colorTeamBDark),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
