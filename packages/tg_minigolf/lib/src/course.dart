part of 'game.dart';

/// The hole in court coordinates: the tee at the bottom (the mover's edge). [angle] turns it about the centre
/// to the seat to move (4.2), [projection] tilts it (4.8).
class _Course {
  _Course(this.size, this.hole, {required this.projection, required this.angle})
    : view = WorldView.fit(size, 0, 0, hole.w.toDouble(), hole.h.toDouble(), pad: size.width * 0.05);

  final Size size;
  final Hole hole;
  final TableProjection projection;
  final double angle;
  final WorldView view;

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final p = projection.toBoard(local) - size.center(Offset.zero);
    final c = math.cos(-angle), s = math.sin(-angle);
    return size.center(Offset.zero) + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  Rect box(Box b) => Rect.fromPoints(view.p(b.x0, b.y0), view.p(b.x1, b.y1));
}

class _CoursePainter extends CustomPainter {
  _CoursePainter(this.g, this.c);

  final _MinigolfGameState g;
  final _Course c;

  Paint _fill(int color) => Paint()..color = Color(color);

  @override
  void paint(Canvas canvas, Size size) {
    final v = c.view, h = c.hole;
    canvas.save();
    canvas.transform(c.projection.matrix);
    final table = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03));
    final tableImg = g._tableImg;
    if (tableImg != null) {
      paintTexture(canvas, tableImg, Offset.zero & size, tileDp: size.width / 2, rrect: table);
    } else {
      canvas.drawRRect(table, _fill(Tokens.colorBoardLight));
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(c.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    final lane = Rect.fromPoints(v.p(0, 0), v.p(h.w, h.h));
    final edgeImg = g._edgeImg;
    if (edgeImg != null) {
      paintTexture(canvas, edgeImg, lane.inflate(v.k * 6000), tileDp: size.width / 3);
    } else {
      canvas.drawRect(lane.inflate(v.k * 6000), _fill(Tokens.colorMinigolfEdge));
    }
    canvas.drawRect(lane, _fill(Tokens.colorMinigolfGrass));
    final stripe = _fill(Tokens.colorMinigolfGrassStripe);
    for (var y = 0; y < h.h; y += 40000) {
      canvas.drawRect(Rect.fromPoints(v.p(0, y), v.p(h.w, math.min(h.h, y + 20000))), stripe);
    }
    for (final b in h.sand) {
      canvas.drawRRect(RRect.fromRectAndRadius(c.box(b), Radius.circular(v.k * 6000)), _fill(Tokens.colorMinigolfSand));
    }
    for (final b in h.water) {
      canvas.drawRect(c.box(b), _fill(Tokens.colorMinigolfWater));
    }
    for (final b in h.walls) {
      canvas.drawRect(c.box(b), _fill(Tokens.colorMinigolfWall));
    }
    for (final b in h.bumpers) {
      canvas.drawCircle(v.p(b.x, b.y), v.k * b.r, _fill(Tokens.colorMinigolfBumper));
    }
    // Tee mark, cup and flag.
    canvas.drawCircle(v.p(h.sx, h.sy), v.k * 3000, _fill(Tokens.colorMinigolfGrassStripe));
    final cup = v.p(h.cx, h.cy);
    final cfg = g._st.config.base;
    // The cup as big as it counts for the seat to move (a helped seat has a bigger one, 8.4).
    final shooter = (g._anim?.before ?? g._st).turn;
    canvas.drawCircle(cup, math.max(3, v.k * g._st.config.cupROf(shooter)), _fill(Tokens.colorMinigolfCup));
    final pole = Paint()
      ..color = const Color(Tokens.colorMinigolfBallEdge)
      ..strokeWidth = math.max(1.5, v.k * 600);
    final top = cup - Offset(0, v.k * 24000);
    canvas.drawLine(cup, top, pole);
    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..lineTo(top.dx + v.k * 14000, top.dy + v.k * 5000)
        ..lineTo(top.dx, top.dy + v.k * 10000)
        ..close(),
      _fill(Tokens.colorMinigolfFlag),
    );
    _balls(canvas, cfg.ballR);
    _aim(canvas);
    canvas.restore();
  }

  void _balls(Canvas canvas, int ballR) {
    final v = c.view;
    final a = g._anim;
    final shown = a?.before ?? g._st;
    final moving = g._movingBall(g._frame.value);
    final r = math.max(4.0, v.k * ballR * 1.6);
    // The ball to move is drawn last (on top).
    final order = [shown.turn.other, shown.turn];
    for (final seat in order) {
      final b = shown.ball(seat);
      if (b.done || (seat == Seat.b && shown.config.players == 1)) continue;
      final at = a != null && seat == a.seat && moving != null ? v.p(moving.dx, moving.dy) : v.p(b.x, b.y);
      final team = g.phys(seat) == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
      canvas.drawCircle(at + Offset(r * 0.2, r * 0.25), r, _fill(Tokens.colorFigureShadow));
      canvas.drawCircle(at, r, _fill(team));
      final img = g._ballImg;
      if (img != null) {
        paintProp(canvas, img, Rect.fromCircle(center: at, radius: r * 0.78));
      } else {
        canvas.drawCircle(at, r * 0.72, _fill(Tokens.colorMinigolfBall));
      }
    }
  }

  /// The pull-back line and the shot it makes; the hint's shot as an arrow.
  void _aim(Canvas canvas) {
    if (g._anim != null) return;
    final v = c.view;
    final st = g._st;
    if (st.over) return;
    final b = st.ball(st.turn);
    final ball = v.p(b.x, b.y);
    final paint = Paint()
      ..color = const Color(Tokens.colorMinigolfAim)
      ..strokeWidth = math.max(2, c.size.width * 0.012)
      ..strokeCap = StrokeCap.round;
    final full = c.size.height * g._g.dragFullShare;
    void shot(Offset dir, int power) {
      final end = ball + dir * (full * power / 100);
      canvas.drawLine(ball, end, paint);
      canvas.drawCircle(end, paint.strokeWidth * 1.6, paint);
    }

    final drag = g._drag;
    if (drag != null) {
      final pull = ball - drag;
      final power = dragPower(pull.dx, pull.dy, full);
      if (power > 0) {
        final pullPaint = Paint()
          ..color = const Color(Tokens.colorMinigolfBallEdge)
          ..strokeWidth = paint.strokeWidth * 0.5;
        canvas.drawLine(ball, drag, pullPaint);
        // A helped seat's shot line runs on × aim_scale (thin), so the way to the cup is easier to read (8.4).
        final scale = g._aimScale(g.phys(st.turn));
        if (scale > 1) {
          canvas.drawLine(ball, ball + pull / pull.distance * (full * power / 100 * scale), pullPaint);
        }
        shot(pull / pull.distance, power);
      }
    }
    final hint = g._hint?.action;
    if (hint != null && hint.by == st.turn) {
      final d = Offset((hint.x - b.x).toDouble(), (b.y - hint.y).toDouble());
      if (d.distance > 0) shot(d / d.distance, hint.power);
    }
  }

  @override
  bool shouldRepaint(_CoursePainter old) => true;
}
