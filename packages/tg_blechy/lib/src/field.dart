part of 'game.dart';

/// The field in world mm (the rules' seat A coordinates): A flicks from y = 0, B from y = length_mm, the bowl in
/// the middle. The world is drawn flat, then tilted by [projection]; [flip] turns it when rules seat A sits at top.
class _Field {
  _Field(this.size, this.g, {required this.projection, required this.flip})
    : view = WorldView.fit(size, 0, 0, g.widthMm.toDouble(), g.lengthMm.toDouble());

  final Size size;
  final TuningGamesBlechy g;
  final TableProjection projection;
  final bool flip;
  final WorldView view;

  /// A table-local (screen) point → world mm.
  ({double x, double y}) toWorld(Offset local) {
    final b = projection.toBoard(local);
    return view.toWorld(flip ? Offset(size.width - b.dx, size.height - b.dy) : b);
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.g, this.f);

  final _BlechyGameState g;
  final _Field f;

  WorldView get v => f.view;
  TuningGamesBlechy get c => g._g;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(f.projection.matrix);
    if (f.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final w = c.widthMm.toDouble(), h = c.lengthMm.toDouble();
    final field = Rect.fromPoints(v.p(0, 0), v.p(w, h));
    final rim = RRect.fromRectAndRadius(field.inflate(v.k * 6), Radius.circular(v.k * 14));
    final edgeImg = g._edgeImg, lightImg = g._lightImg;
    if (edgeImg != null) {
      paintTexture(canvas, edgeImg, rim.outerRect, tileDp: field.width / 2, rrect: rim);
    } else {
      canvas.drawRRect(rim, _fill(Tokens.colorBoardEdge));
    }
    if (lightImg != null) {
      paintTexture(canvas, lightImg, field, tileDp: field.width / 3);
    } else {
      canvas.drawRect(field, _fill(Tokens.colorBoardLight));
    }
    // Each seat's edge in the team colour, its start spot, and the bowl in the middle.
    final band = v.k * c.counterR * 0.7;
    canvas.drawRect(
      Rect.fromLTRB(field.left, field.bottom - band, field.right, field.bottom),
      _fill(Tokens.colorTeamA),
    );
    canvas.drawRect(Rect.fromLTRB(field.left, field.top, field.right, field.top + band), _fill(Tokens.colorTeamB));
    final r = v.k * c.counterR;
    for (final seat in Seat.values) {
      canvas.drawCircle(_start(seat), r * 1.3, _fill(Tokens.colorBoardDark, 0.25));
    }
    final mid = v.p(w / 2, h / 2);
    final pitImg = g._pitImg;
    if (pitImg != null) {
      // The pit tile has its hole in the middle (about [_pitShare] of the tile): sized so the hole is the bowl.
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: mid, radius: v.k * (c.bowlR + c.counterR * 0.6))));
      paintProp(canvas, pitImg, Rect.fromCircle(center: mid, radius: v.k * c.bowlR / _pitShare));
      canvas.restore();
    } else {
      canvas.drawCircle(mid, v.k * (c.bowlR + c.counterR * 0.6), _fill(Tokens.colorBoardDark));
      canvas.drawCircle(mid, v.k * c.bowlR, _fill(Tokens.colorBoardEdge));
    }

    final st = g._st;
    final hop = g._hop;
    final el = hop == null ? 0.0 : (g._frame.value - hop.t0) * 1000;
    final flying = hop != null && el < c.hopMs;
    final slide = hop == null ? 1.0 : ((el - c.hopMs) / math.max(1, c.nudgeMs)).clamp(0.0, 1.0);
    for (final seat in Seat.values) {
      _hand(canvas, seat, st.of(seat).where((x) => x.at == CounterAt.hand).length);
      for (var i = 0; i < c.counters; i++) {
        final now = st.of(seat)[i];
        if (now.at == CounterAt.hand) continue;
        final isHop = hop != null && hop.seat == seat && hop.piece == i;
        if (isHop && flying) continue;
        final was = hop == null ? now : hop.before.of(seat)[i];
        // The flicked counter starts its slide where it came down.
        final from = isHop ? Offset(now.x.toDouble(), now.y.toDouble()) : _spot(seat, i, was);
        final to = _spot(seat, i, now);
        final p = Offset.lerp(from, to, slide)!;
        _counter(canvas, seat, v.p(p.dx, p.dy), now.at == CounterAt.bowl ? 0.75 : 1);
      }
    }
    if (hop != null && flying) {
      final from = hop.before.of(hop.seat)[hop.piece], to = st.of(hop.seat)[hop.piece];
      final t = el / c.hopMs;
      final ground = Offset.lerp(v.p(from.x, from.y), v.p(to.x, to.y), t)!;
      final lift = math.sin(math.pi * t);
      canvas.drawCircle(ground, r * (1 - 0.2 * lift), _fill(Tokens.colorBoardDark, 0.3));
      _counter(canvas, hop.seat, ground - Offset(0, r * 1.5 * lift), 1 + 0.5 * lift);
    }

    final aim = g._aim;
    if (aim != null && aim.far) _target(canvas, v.p(aim.fx, aim.fy), v.p(aim.x, aim.y), Tokens.colorUiAccent);
    final hint = g._hint;
    if (hint != null) {
      final from = st.of(hint.seat)[hint.piece];
      _target(canvas, v.p(from.x, from.y), v.p(hint.x, hint.y), Tokens.colorBoardHighlight);
    }
    canvas.restore();
  }

  /// The hole's diameter as a share of the pit tile's side.
  static const _pitShare = 0.48;

  Paint _fill(int color, [double alpha = 1]) => Paint()..color = Color(color).withValues(alpha: alpha);

  Offset _start(Seat seat) => v.p(c.widthMm / 2, seat == Seat.a ? c.startMm : c.lengthMm - c.startMm);

  /// World place of a counter: where it lies, or its spot in the bowl's huddle.
  Offset _spot(Seat seat, int i, BlechyCounter at) {
    // Field and hand counters keep their rules position (a hand counter lies on its start spot).
    if (at.at != CounterAt.bowl) return Offset(at.x.toDouble(), at.y.toDouble());
    final id = seat == Seat.a ? i : c.counters + i;
    final a = id * 2.39996; // golden angle: the huddle spreads evenly
    final d = c.bowlR * 0.6 * math.sqrt((id + 1) / (2 * c.counters));
    return Offset(c.widthMm / 2 + d * math.cos(a), c.lengthMm / 2 + d * math.sin(a));
  }

  /// The counters still in hand: one on the start spot, the rest as small pips beside it.
  void _hand(Canvas canvas, Seat seat, int n) {
    if (n == 0) return;
    final o = _start(seat);
    final r = v.k * c.counterR;
    for (var k = 1; k < n; k++) {
      final side = k.isOdd ? 1 : -1;
      final p = o + Offset(side * (r * 2.2 + r * 1.2 * ((k - 1) ~/ 2)), 0);
      canvas.drawCircle(p, r * 0.5, _fill(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark));
    }
    _counter(canvas, seat, o, 1);
  }

  void _counter(Canvas canvas, Seat seat, Offset o, double scale) {
    final r = v.k * c.counterR * scale;
    canvas.drawCircle(o, r, _fill(seat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark));
    canvas.drawCircle(o, r * 0.75, _fill(seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB));
    final flea = g._fleas[seat == Seat.a ? 0 : 1];
    if (flea != null) {
      paintFigureIn(
        canvas,
        flea,
        Rect.fromCircle(center: o, radius: r * 0.8),
        angle: seat == Seat.a ? 0 : math.pi,
      );
    }
  }

  /// A dashed line from the counter and a ring where it is meant to land.
  void _target(Canvas canvas, Offset from, Offset to, int color) {
    final r = v.k * c.counterR;
    final line = Paint()
      ..color = Color(color).withValues(alpha: 0.85)
      ..strokeWidth = math.max(2, r * 0.25)
      ..style = PaintingStyle.stroke;
    final len = (to - from).distance;
    final dash = math.max(4.0, r * 0.6);
    for (var d = 0.0; d < len; d += 2 * dash) {
      canvas.drawLine(Offset.lerp(from, to, d / len)!, Offset.lerp(from, to, math.min(1, (d + dash) / len))!, line);
    }
    canvas.drawCircle(to, r * 1.1, line);
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
