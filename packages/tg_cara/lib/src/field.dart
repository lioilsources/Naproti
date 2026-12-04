part of 'game.dart';

/// The field in world mm: rules seat A throws from y = 0, B from y = 2 × half_mm, the line lies at half_mm.
/// The world is drawn flat, then tilted by [projection]; [flip] turns it when rules seat A sits at the top.
class _Field {
  _Field(this.size, this.g, {required this.projection, required this.flip})
    : view = WorldView.fit(size, 0, 0, g.widthMm.toDouble(), 2.0 * g.halfMm);

  final Size size;
  final TuningGamesCara g;
  final TableProjection projection;
  final bool flip;
  final WorldView view;

  double get half => g.halfMm.toDouble();

  /// A table-local (screen) point → world mm.
  ({double x, double y}) toWorld(Offset local) {
    final b = projection.toBoard(local);
    return view.toWorld(flip ? Offset(size.width - b.dx, size.height - b.dy) : b);
  }

  /// World y → distance from the line as [seat] sees it (negative short of it).
  double rulesY(Seat seat, double worldY) => seat == Seat.a ? worldY - half : half - worldY;

  /// Distance from the line as [seat] sees it → world y, kept on the field (a wild throw rests at the edge).
  double worldY(Seat seat, num y) {
    final r = g.coinMm / 2;
    return (seat == Seat.a ? half + y : half - y).clamp(r, 2 * half - r).toDouble();
  }

  /// World y of [seat]'s edge.
  double edgeY(Seat seat) => seat == Seat.a ? 0 : 2 * half;
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.g, this.f);

  final _CaraGameState g;
  final _Field f;

  WorldView get v => f.view;

  @override
  void paint(Canvas canvas, Size size) {
    final c = g._g;
    canvas.save();
    canvas.transform(f.projection.matrix);
    if (f.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final w = c.widthMm.toDouble(), h = 2.0 * c.halfMm;
    final field = Rect.fromPoints(v.p(0, 0), v.p(w, h));
    final rim = RRect.fromRectAndRadius(field.inflate(v.k * 6), Radius.circular(v.k * 14));
    final edgeArt = g._edgeArt, fieldArt = g._fieldArt;
    if (edgeArt != null) {
      paintTexture(canvas, edgeArt, rim, tile: field.shortestSide / 3);
    } else {
      canvas.drawRRect(rim, Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    if (fieldArt != null) {
      paintTexture(canvas, fieldArt, RRect.fromRectAndRadius(field, Radius.zero));
    } else {
      canvas.drawRect(field, Paint()..color = const Color(Tokens.colorBoardLight));
    }
    // Each thrower's edge in the team colour, the line across the middle.
    final band = v.k * c.coinMm * 0.35;
    canvas.drawRect(
      Rect.fromLTRB(field.left, field.bottom - band, field.right, field.bottom),
      _fill(Tokens.colorTeamA),
    );
    canvas.drawRect(Rect.fromLTRB(field.left, field.top, field.right, field.top + band), _fill(Tokens.colorTeamB));
    final lineW = math.max(2.0, v.k * c.coinMm * 0.18);
    final lineArt = g._lineArt;
    if (lineArt != null) {
      final strip = Rect.fromCenter(center: v.p(w / 2, f.half), width: field.width, height: lineW * 1.6);
      paintTexture(canvas, lineArt, RRect.fromRectAndRadius(strip, Radius.zero), tile: strip.height * 2);
    } else {
      canvas.drawLine(
        v.p(0, f.half),
        v.p(w, f.half),
        Paint()
          ..color = const Color(Tokens.colorBoardDark)
          ..strokeWidth = lineW,
      );
    }
    // Each team's thrower stands in a corner of its edge, facing its own seat (rules A = team 0 at the bottom).
    for (final (team, x, y, facing) in [(0, w * 0.1, 18.0, 0.0), (1, w * 0.9, h - 18, math.pi)]) {
      final sheet = g._throwers[team];
      if (sheet != null) paintFigure(canvas, sheet, v.p(x, y), v.k * 60, facing: facing);
    }

    final st = g._st;
    final thr = g._throw;
    final winner = thr == null ? CaraTable.closer(st) : null;
    for (final seat in Seat.values) {
      if (thr != null && thr.seat == seat) {
        final t = ((g._frame.value - thr.t0) * 1000 / c.throwMs).clamp(0.0, 1.0);
        final p = 1 - (1 - t) * (1 - t); // constant deceleration to rest
        final y0 = f.edgeY(seat), y1 = f.worldY(seat, thr.land);
        _coin(
          canvas,
          seat,
          g._x[seat]!,
          y0 + (y1 - y0) * p,
          burnt: t >= 1 && thr.land > 0,
          glow: t >= 1 && thr.land == 0,
        );
        continue;
      }
      // A coin of the last round stays until its owner throws again; the second coin only while the round shows.
      if (!st.thrown(seat)) continue;
      final coin = st.coinOf(seat);
      _coin(canvas, seat, g._x[seat]!, f.worldY(seat, coin.y), burnt: coin.burnt, glow: coin.y == 0 || winner == seat);
    }

    final aim = g._aim;
    if (aim != null && aim.far) {
      // A helped seat's line runs on past the aim (× aim_scale), so the way to the line is easier to read (8.4).
      final scale = g._aimScale(g.phys(aim.seat));
      if (scale > 1) _reach(canvas, aim.seat, aim.x, aim.y, scale);
      _target(canvas, aim.seat, aim.x, aim.y, Tokens.colorUiAccent);
    }
    final hint = g._hint;
    if (hint != null) {
      final seat = g.rulesOf(hint.phys);
      _target(canvas, seat, g._x[seat]!, hint.y, Tokens.colorBoardHighlight);
    }
    canvas.restore();
  }

  Paint _fill(int color, [double alpha = 1]) => Paint()..color = Color(color).withValues(alpha: alpha);

  void _coin(Canvas canvas, Seat seat, double x, double y, {required bool burnt, required bool glow}) {
    final r = v.k * g._g.coinMm / 2;
    final o = v.p(x, y);
    final a = burnt ? 0.4 : 1.0;
    if (glow) canvas.drawCircle(o, r * 1.45, _fill(Tokens.colorBoardHighlight, 0.85));
    canvas.drawCircle(o, r, _fill(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark, a));
    final art = g._coinArt;
    if (art != null) {
      // The world's coin inside a ring in the team colour, so whose coin it is stays readable.
      canvas.saveLayer(
        Rect.fromCircle(center: o, radius: r),
        _fill(Tokens.colorBoardEdge, a),
      ); // only its alpha counts: a burnt coin fades
      paintDisc(canvas, art, o, r * 0.78);
      canvas.restore();
    } else {
      canvas.drawCircle(o, r * 0.78, _fill(seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB, a));
    }
  }

  /// Aim line from the thrower's edge and a ring where the coin is meant to stop.
  void _target(Canvas canvas, Seat seat, double x, int y, int color) {
    final r = v.k * g._g.coinMm / 2;
    final from = v.p(x, f.edgeY(seat)), to = v.p(x, f.worldY(seat, y));
    final line = Paint()
      ..color = Color(color).withValues(alpha: 0.8)
      ..strokeWidth = math.max(2, r * 0.25)
      ..style = PaintingStyle.stroke;
    final len = (to - from).distance;
    final dash = math.max(4.0, r * 0.6);
    for (var d = 0.0; d < len; d += 2 * dash) {
      canvas.drawLine(Offset.lerp(from, to, d / len)!, Offset.lerp(from, to, math.min(1, (d + dash) / len))!, line);
    }
    canvas.drawCircle(to, r * 1.1, line);
  }

  /// The aim line of a helped seat drawn [scale] times as long, faintly, from the thrower's edge.
  void _reach(Canvas canvas, Seat seat, double x, int y, double scale) {
    final r = v.k * g._g.coinMm / 2;
    final y0 = f.edgeY(seat), y1 = f.worldY(seat, y);
    final to = (y0 + (y1 - y0) * scale).clamp(0.0, 2 * f.half);
    canvas.drawLine(
      v.p(x, y0),
      v.p(x, to),
      Paint()
        ..color = const Color(Tokens.colorBoardHighlight).withValues(alpha: 0.6)
        ..strokeWidth = math.max(2, r * 0.25),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
