part of 'game.dart';

/// The field in mm around the hole at (0, 0), rules frame (seat A at the bottom, y towards B). It is symmetric
/// about the hole (5.3), so it only turns 180° when the draw put rules A at the top ([flip]); [projection] tilts it.
class _Field {
  _Field(this.size, this.g, {required this.projection, required this.flip})
    : view = WorldView.fit(size, -g.fieldW / 2, -g.fieldH / 2, g.fieldW / 2, g.fieldH / 2);

  final Size size;
  final TuningGamesKulicky g;
  final TableProjection projection;
  final bool flip;
  final WorldView view;

  double get halfW => g.fieldW / 2;
  double get halfH => g.fieldH / 2;

  /// A seat's marble before the flick, at its own edge.
  Offset start(Seat seat) => Offset(0, seat == Seat.a ? -g.startY.toDouble() : g.startY.toDouble());

  /// Table-local point → field mm (undoing the tilt and the turn).
  Offset toField(Offset local) {
    var b = projection.toBoard(local);
    if (flip) b = Offset(size.width - b.dx, size.height - b.dy);
    final w = view.toWorld(b);
    return Offset(w.x, w.y);
  }

  /// The aim of a drag from [down] to [now]: the marble at [from] goes the drag's way, `flick_mm_per_px` mm per
  /// dragged px, kept on the field.
  Offset aim(Offset from, Offset down, Offset now) {
    final d = toField(now) - toField(down);
    final a = from + d * (view.k * g.flickMmPerPx);
    return Offset(a.dx.clamp(-halfW, halfW), a.dy.clamp(-halfH, halfH));
  }

  Offset p(Offset mm) => view.p(mm.dx, mm.dy);
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.s, this.f);

  final _KulickyGameState s;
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
    final field = Rect.fromPoints(f.p(Offset(-f.halfW, f.halfH)), f.p(Offset(f.halfW, -f.halfH)));
    final rr = RRect.fromRectAndRadius(field, Radius.circular(k * 30));
    final ground = s._ground;
    if (ground != null) {
      paintTexture(canvas, ground, rr.outerRect, rrect: rr);
    } else {
      canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorKulickyGround));
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorKulickyGroundEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, k * 8),
    );
    // Each seat's edge mark in its team colour, where its marble waits.
    for (final (seat, color) in [(Seat.a, Tokens.colorTeamADark), (Seat.b, Tokens.colorTeamBDark)]) {
      final o = f.p(f.start(seat));
      canvas.drawLine(
        o - Offset(k * 40, 0),
        o + Offset(k * 40, 0),
        Paint()
          ..color = Color(color)
          ..strokeWidth = math.max(2, k * 4),
      );
    }
    // The hole, as big as it counts for the shooter (a helped seat has a bigger one, 8.4).
    final hole = f.p(Offset.zero);
    final holeR = s._holeR(s._rolling?.seat ?? s._st.turn);
    canvas.drawCircle(hole, k * holeR, Paint()..color = const Color(Tokens.colorKulickyHoleRim));
    final pit = s._pit;
    if (pit != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: hole, radius: k * holeR * 0.8)));
      paintCover(canvas, pit, Rect.fromCircle(center: hole, radius: k * holeR * 0.8));
      canvas.restore();
    } else {
      canvas.drawCircle(hole, k * holeR * 0.8, Paint()..color = const Color(Tokens.colorKulickyHole));
    }
    _pips(canvas, k);
    _shooters(canvas, k);
    if (s._hintLine) {
      _line(canvas, f.start(s._st.turn), Offset.zero, Tokens.colorKulickyHint, k);
    }
    final drag = s._drag;
    if (drag != null) {
      // A helped seat's line runs on past the aim (× aim_scale), so the way to the hole is easier to read (8.4).
      final scale = s._aimScale(s.phys(s._st.turn));
      if (scale > 1) _line(canvas, drag.from, drag.from + (drag.to - drag.from) * scale, Tokens.colorKulickyHint, k);
      _line(canvas, drag.from, drag.to, Tokens.colorKulickyAim, k);
      canvas.drawCircle(
        f.p(drag.to),
        k * g.marbleR * 1.6,
        Paint()
          ..color = const Color(Tokens.colorKulickyAim)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, k * 3),
      );
    }
    for (final seat in Seat.values) {
      final m = s._marble(seat);
      if (m != null) _marble(canvas, m.at, seat, m.inHole, k);
    }
    canvas.restore();
  }

  /// Each team's figure beside its edge mark, facing its own seat (world art only; rules A = team 0 at the bottom).
  void _shooters(Canvas canvas, double k) {
    for (final (team, at, facing) in [
      (0, Offset(f.halfW * 0.6, -f.halfH + 16), 0.0),
      (1, Offset(-f.halfW * 0.6, f.halfH - 16), math.pi),
    ]) {
      final sheet = s._shooters[team];
      if (sheet != null) paintFigure(canvas, sheet, f.p(at), k * 70, angle: facing, shadow: true);
    }
  }

  /// Played rounds as pips along the side of the hole: filled for played, hollow for the rest.
  void _pips(Canvas canvas, double k) {
    final g = f.g;
    final played = math.min(g.rounds, s._st.round - 1);
    final r = math.max(3.0, k * 6);
    for (var i = 0; i < g.rounds; i++) {
      final o = f.p(Offset(-f.halfW + 24 + i * 22.0, 0));
      canvas.drawCircle(
        o,
        r,
        Paint()
          ..color = const Color(Tokens.colorKulickyPip)
          ..style = i < played ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, k * 2),
      );
    }
  }

  void _line(Canvas canvas, Offset a, Offset b, int color, double k) {
    final paint = Paint()
      ..color = Color(color)
      ..strokeWidth = math.max(2, k * 3)
      ..strokeCap = StrokeCap.round;
    // Dashed, so it reads as an aim and not as a groove in the ground.
    final pa = f.p(a), pb = f.p(b);
    final len = (pb - pa).distance;
    if (len < 1) return;
    final dir = (pb - pa) / len;
    final dash = math.max(6.0, k * 12);
    for (var t = 0.0; t < len; t += dash * 2) {
      canvas.drawLine(pa + dir * t, pa + dir * math.min(len, t + dash), paint);
    }
  }

  void _marble(Canvas canvas, Offset mm, Seat seat, bool inHole, double k) {
    final g = f.g;
    final at = f.p(Offset(mm.dx.clamp(-f.halfW, f.halfW), mm.dy.clamp(-f.halfH, f.halfH)));
    final r = math.max(6.0, k * g.marbleR) * (inHole ? 0.75 : 1);
    final a = seat == Seat.a;
    canvas.drawCircle(at, r, Paint()..color = Color(a ? Tokens.colorTeamADark : Tokens.colorTeamBDark));
    final art = s._marbleImage;
    if (art != null) {
      // The world's marble inside a ring in the team colour, so whose marble it is stays readable.
      paintDisc(canvas, art, at, r * 0.8);
      return;
    }
    canvas.drawCircle(at, r * 0.8, Paint()..color = Color(a ? Tokens.colorTeamA : Tokens.colorTeamB));
    canvas.drawCircle(at - Offset(r * 0.3, r * 0.3), r * 0.22, Paint()..color = const Color(Tokens.colorKulickyAim));
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
