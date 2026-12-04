part of 'game.dart';

/// Board geometry in seat A coordinates, flat (specs/games/vrhcaby.md "Naproti"): 6 points, the bar, 6 points and the
/// gutter for borne-off checkers across the table; points 13–24 hang from B's edge, 1–12 from A's.
class VrhcabyGeo {
  VrhcabyGeo(this.side, {required this.flip, required this.projection});

  final double side;
  final bool flip;
  final TableProjection projection;

  double get margin => side * 0.03;
  double get col => (side - 2 * margin) / 14;
  double get rowH => (side - 2 * margin) * 0.42;
  double get checker => col * 0.92;
  double colX(int c) => margin + c * col;

  static bool isTop(int i) => i >= 12;
  static int column(int i) => isTop(i) ? (i <= 17 ? i - 12 : i - 11) : (i >= 6 ? 11 - i : 12 - i);

  /// Rules point → physical (flipped) board point.
  Offset physical(Offset p) => flip ? Offset(side - p.dx, side - p.dy) : p;

  /// Table-local screen point → point index, [vrhcabyBar], [vrhcabyOff] or −1.
  int hit(Offset local) {
    final p = physical(projection.toBoard(local));
    final c = ((p.dx - margin) / col).floor();
    if (c < 0 || c > 13 || p.dy < 0 || p.dy > side) return -1;
    if (c == 13) return vrhcabyOff;
    if (c == 6) return vrhcabyBar;
    if (p.dy < side / 2) return c < 6 ? 12 + c : 11 + c;
    return c < 6 ? 11 - c : 12 - c;
  }

  /// Centre of the [k]-th checker (0 at the edge) of a stack of [n] on [code] for [seat].
  Offset slot(int code, Seat seat, int k, int n) {
    final d = checker;
    final step = n <= 5 ? d : (rowH - d) / (n - 1);
    if (code == vrhcabyBar) {
      final dir = seat == Seat.a ? 1 : -1;
      return Offset(colX(6) + col / 2, side / 2 + dir * (d * 0.7 + k * math.min(step, d * 0.8)));
    }
    if (code == vrhcabyOff) {
      final h = rowH / 15;
      final y = seat == Seat.a ? side - margin - h * (k + 0.5) : margin + h * (k + 0.5);
      return Offset(colX(13) + col / 2, y);
    }
    final x = colX(column(code)) + col / 2;
    return Offset(x, isTop(code) ? margin + d / 2 + k * step : side - margin - d / 2 - k * step);
  }

  /// The point's area (the triangle's bounding box).
  Rect area(int code) {
    if (code == vrhcabyBar) return Rect.fromLTWH(colX(6), margin, col, side - 2 * margin);
    if (code == vrhcabyOff) return Rect.fromLTWH(colX(13), margin, col, side - 2 * margin);
    final x = colX(column(code));
    return isTop(code) ? Rect.fromLTWH(x, margin, col, rowH) : Rect.fromLTWH(x, side - margin - rowH, col, rowH);
  }

  /// Centres of the two dice in the middle strip of the right half.
  List<Offset> get dice => [Offset(colX(7) + col * 2, side / 2), Offset(colX(7) + col * 4, side / 2)];
  double get die => math.min(col * 1.5, (side - 2 * margin - 2 * rowH) * 0.8);
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.g, this.geo);

  final _VrhcabyGameState g;
  final VrhcabyGeo geo;

  @override
  void paint(Canvas canvas, Size size) {
    final s = geo.side;
    canvas.save();
    canvas.transform(geo.projection.matrix);
    if (geo.flip) {
      canvas.translate(s, s);
      canvas.rotate(math.pi);
    }
    final fill = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & Size.square(s), Radius.circular(s * 0.03)),
      fill..color = const Color(Tokens.colorBoardEdge),
    );
    canvas.drawRect(
      Rect.fromLTWH(geo.margin, geo.margin, geo.col * 13, s - 2 * geo.margin),
      fill..color = const Color(Tokens.colorVrhcabyFelt),
    );
    canvas.drawRect(geo.area(vrhcabyBar), fill..color = const Color(Tokens.colorBoardEdgeShade));
    canvas.drawRect(geo.area(vrhcabyOff), fill..color = const Color(Tokens.colorVrhcabyGutter));
    for (var i = 0; i < 24; i++) {
      final r = geo.area(i);
      final tip = VrhcabyGeo.isTop(i) ? r.bottomCenter : r.topCenter;
      final base = VrhcabyGeo.isTop(i) ? r.top : r.bottom;
      final path = Path()
        ..moveTo(r.left, base)
        ..lineTo(r.right, base)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      canvas.drawPath(
        path,
        fill..color = Color(i.isEven ? Tokens.colorVrhcabyPointLight : Tokens.colorVrhcabyPointDark),
      );
    }
    void mark(int code, int color) => canvas.drawRect(geo.area(code), Paint()..color = Color(color));
    for (final c in g._lastCells) {
      mark(c, Tokens.colorBoardLastMove);
    }
    for (final c in g._highlights) {
      mark(c, Tokens.colorBoardHighlight);
    }
    for (final c in g._selectedCells) {
      mark(c, Tokens.colorBoardSelected);
    }
    _checkers(canvas);
    _dice(canvas);
    canvas.restore();
  }

  void _checkers(Canvas canvas) {
    final anim = g._anim;
    final now = g._frame.value;
    final pos = anim?.before ?? g._st.pos;
    for (final seat in Seat.values) {
      for (var code = 0; code <= vrhcabyOff; code++) {
        var n = code < 24 ? pos.at(code, seat) : (code == vrhcabyBar ? pos.bar(seat) : pos.off(seat));
        if (anim != null && anim.seat == seat && anim.from == code) n--;
        for (var k = 0; k < n; k++) {
          _checker(canvas, geo.slot(code, seat, k, n), seat, off: code == vrhcabyOff);
        }
      }
    }
    if (anim != null) {
      final t = ((now - anim.t0) / (g._s.tuning.games.vrhcaby.moveMs / 1000)).clamp(0.0, 1.0);
      final n = anim.before.at(anim.from, anim.seat);
      final fromN = anim.from == vrhcabyBar ? anim.before.bar(anim.seat) : n;
      final toN = anim.to == vrhcabyOff
          ? anim.before.off(anim.seat)
          : (anim.to < 24 ? anim.before.at(anim.to, anim.seat) : 0);
      final a = geo.slot(anim.from, anim.seat, fromN - 1, fromN);
      final b = geo.slot(anim.to, anim.seat, toN, toN + 1);
      _checker(canvas, Offset.lerp(a, b, Curves.easeInOut.transform(t))!, anim.seat, lift: math.sin(math.pi * t));
    }
  }

  void _checker(Canvas canvas, Offset c, Seat seat, {bool off = false, double lift = 0}) {
    final d = geo.checker;
    final light = seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
    final dark = seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark;
    if (off) {
      final r = Rect.fromCenter(center: c, width: d * 0.9, height: geo.rowH / 15 * 0.8);
      canvas.drawRect(r, Paint()..color = Color(light));
      return;
    }
    if (lift > 0) {
      canvas.drawCircle(c + Offset(d * 0.08, d * 0.12), d / 2, Paint()..color = const Color(Tokens.colorFigureShadow));
    }
    final at = c - Offset(0, lift * d * 0.3);
    canvas.drawCircle(at, d / 2, Paint()..color = Color(dark));
    canvas.drawCircle(at, d * 0.4, Paint()..color = Color(light));
    canvas.drawCircle(
      at,
      d * 0.27,
      Paint()
        ..color = Color(dark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = d * 0.04,
    );
  }

  void _dice(Canvas canvas) {
    final st = g._st;
    if (st.rolled.isEmpty) return;
    final roll = g._roll;
    final t = roll == null ? 1.0 : (g._frame.value - roll) / (g._s.tuning.dice.rollMs / 1000);
    final left = List.of(st.dice);
    final doubles = st.rolled[0] == st.rolled[1];
    for (var i = 0; i < 2; i++) {
      final v = st.rolled[i];
      final f = rollFrame(DieType.d6, v, t, seed: i + st.turns * 2);
      final at = geo.dice[i] - Offset(0, f.lift * geo.die * 0.4);
      g._dicePainter.paint(canvas, at, geo.die, DieType.d6, f.face, angle: f.angle, sheet: g._d6);
      final used = doubles ? left.length <= (1 - i) * 2 : !left.remove(v);
      if (used && roll == null) {
        canvas.drawCircle(at, geo.die * 0.62, Paint()..color = const Color(Tokens.colorUiScrim));
      }
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
