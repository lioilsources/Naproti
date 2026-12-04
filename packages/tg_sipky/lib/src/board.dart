part of 'game.dart';

/// The court in thrower-facing coordinates: the board at the far side, the throw zone at the thrower's edge.
/// [angle] turns it about the centre to the thrower (4.2), [projection] tilts it (4.8).
class _Board {
  _Board(this.size, {required this.projection, required this.angle});

  final Size size;
  final TableProjection projection;
  final double angle;

  /// Radius of the double ring's outer wire (1700 board units) in court pixels.
  double get radius => math.min(size.width * 0.42, size.height * 0.29);
  Offset get centre => Offset(size.width / 2, size.height * 0.36);
  double get k => radius / SipkyRing.doubleOut;

  /// [pct] percent of the board radius, in court pixels.
  double reach(int pct) => radius * pct / 100;

  /// Court pixel → board units (y up).
  Offset toBoard(Offset p) => Offset((p.dx - centre.dx) / k, (centre.dy - p.dy) / k);
  Offset toCourt(num x, num y) => centre + Offset(x * k, -y * k);

  bool inZone(Offset p, double share) => p.dy >= size.height * (1 - share);

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final p = projection.toBoard(local) - size.center(Offset.zero);
    final c = math.cos(-angle), s = math.sin(-angle);
    return size.center(Offset.zero) + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.g, this.b);

  final _SipkyGameState g;
  final _Board b;

  static const _sector = 2 * math.pi / 20;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(b.projection.matrix);
    final wall = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03));
    final wallArt = g._wall;
    if (wallArt != null) {
      paintTexture(canvas, wallArt, wall.outerRect, rrect: wall);
    } else {
      canvas.drawRRect(wall, Paint()..color = const Color(Tokens.colorSipkyWall));
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(b.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    _zone(canvas, size);
    _thrower(canvas, size);
    _dartboard(canvas);
    final mover = g._st.turn;
    for (final h in g._shown) {
      _dart(canvas, b.toCourt(h.x, h.y), g._shownSeat, 1);
    }
    final f = g._flight;
    if (f != null) {
      final t = ((g._frame.value - f.t0) / (g._g.flightMs / 1000)).clamp(0.0, 1.0);
      final from = Offset(size.width / 2, size.height * 0.98);
      final to = b.toCourt(f.hit.x, f.hit.y);
      _dart(canvas, Offset.lerp(from, to, Curves.easeOut.transform(t))!, f.by, 1 + 1.6 * (1 - t));
    }
    final hint = g._hint;
    if (hint != null) _cross(canvas, b.toCourt(hint.action.x, hint.action.y), Tokens.colorSipkyGhost);
    if (g._aim != null) {
      final (x, y) = g._aimPoint(b);
      _cross(canvas, b.toCourt(x, y), Tokens.colorSipkyAim);
      canvas.drawLine(
        g._aim!.down,
        g._aim!.at,
        Paint()
          ..color = Color(mover == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  /// The throw zone at the thrower's edge, with a chevron pointing at the board.
  void _zone(Canvas canvas, Size size) {
    final top = size.height * (1 - g._g.throwZone);
    canvas.drawRect(
      Rect.fromLTRB(0, top, size.width, size.height),
      Paint()..color = const Color(Tokens.colorSipkyZone),
    );
    final c = Offset(size.width / 2, (top + size.height) / 2);
    final w = size.width * 0.08;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - w, c.dy + w * 0.4)
        ..lineTo(c.dx, c.dy - w * 0.5)
        ..lineTo(c.dx + w, c.dy + w * 0.4),
      Paint()
        ..color = const Color(Tokens.colorSipkyWire)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.25
        ..strokeCap = StrokeCap.round,
    );
  }

  /// The team figure of the seat to throw, standing in its throw zone beside the chevron (world art only).
  void _thrower(Canvas canvas, Size size) {
    final sheet = g._throwers[g._st.turn == Seat.a ? 0 : 1];
    if (sheet == null) return;
    paintFigure(canvas, sheet, Offset(size.width * 0.15, size.height * 0.97), size.height * g._g.throwZone * 0.7, shadow: true);
  }

  /// Wedge of sector k (k = 0 at the top, clockwise) out to radius [r] board units.
  void _wedge(Canvas canvas, int k, int r, int color) {
    final rr = r * b.k;
    final start = -math.pi / 2 + (k - 0.5) * _sector;
    canvas.drawArc(Rect.fromCircle(center: b.centre, radius: rr), start, _sector, true, Paint()..color = Color(color));
  }

  void _dartboard(Canvas canvas) {
    final c = b.centre;
    canvas.drawCircle(c, b.radius * 1.16, Paint()..color = const Color(Tokens.colorSipkyRim));
    // Outside in: double ring, outer single, triple ring, inner single; then the bulls.
    for (var k = 0; k < 20; k++) {
      final even = k.isEven;
      final ring = even ? Tokens.colorSipkyRed : Tokens.colorSipkyGreen;
      final single = even ? Tokens.colorSipkyDark : Tokens.colorSipkyLight;
      _wedge(canvas, k, SipkyRing.doubleOut, ring);
      _wedge(canvas, k, SipkyRing.doubleIn, single);
      _wedge(canvas, k, SipkyRing.tripleOut, ring);
      _wedge(canvas, k, SipkyRing.tripleIn, single);
    }
    canvas.drawCircle(c, SipkyRing.outerBull * b.k, Paint()..color = const Color(Tokens.colorSipkyGreen));
    canvas.drawCircle(c, SipkyRing.bull * b.k, Paint()..color = const Color(Tokens.colorSipkyRed));
    final wire = Paint()
      ..color = const Color(Tokens.colorSipkyWire)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final r in [SipkyRing.tripleIn, SipkyRing.tripleOut, SipkyRing.doubleIn, SipkyRing.doubleOut]) {
      canvas.drawCircle(c, r * b.k, wire);
    }
  }

  /// A dart seen from the thrower: a flight in the team colour around a dark tip; [scale] > 1 while in the air.
  void _dart(Canvas canvas, Offset at, Seat seat, double scale) {
    final r = math.max(5.0, b.radius * 0.055) * scale;
    canvas.drawCircle(at + Offset(r * 0.25, r * 0.35), r, Paint()..color = const Color(Tokens.colorFigureShadow));
    final art = g._dartImage;
    if (art != null) {
      // The world's dart inside a ring in the team colour, so whose dart it is stays readable.
      canvas.drawCircle(at, r, Paint()..color = Color(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark));
      paintDisc(canvas, art, at, r * 0.8);
      return;
    }
    canvas.drawCircle(at, r, Paint()..color = Color(seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB));
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..color = Color(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.25,
    );
    canvas.drawCircle(at, r * 0.28, Paint()..color = const Color(Tokens.colorSipkyRim));
  }

  void _cross(Canvas canvas, Offset at, int color) {
    final r = b.radius * 0.09;
    final p = Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, r * 0.18);
    canvas.drawCircle(at, r, p);
    canvas.drawLine(at - Offset(r * 1.5, 0), at + Offset(r * 1.5, 0), p);
    canvas.drawLine(at - Offset(0, r * 1.5), at + Offset(0, r * 1.5), p);
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
