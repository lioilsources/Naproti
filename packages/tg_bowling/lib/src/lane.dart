part of 'game.dart';

/// A body as the UI draws it (ball, then pins 1–10).
typedef _B = ({int x, int y, bool on});

/// The lane in mover-facing coordinates: the foul line at the mover's edge, the pins at the far edge.
/// The deck is drawn to scale; the long approach (foul line → deck) is squeezed into the near band.
/// [angle] turns it about the centre to the seat to move (4.2), [projection] tilts it (4.8).
class _Lane {
  _Lane(this.size, this.c, {required this.projection, required this.angle, required this.g});

  final Size size;
  final BowlingConfig c;
  final TableProjection projection;
  final double angle;
  final TuningGamesBowling g;

  /// Lane y where the to-scale deck band starts and ends (a little before the deck, the pit behind it).
  int get yDeck => c.deckY0 - 4 * c.ballR;
  int get yEnd => c.deckY1 + 2 * c.ballR;
  double get pad => size.height * 0.03;
  double get k =>
      math.min(size.width * g.laneShare / c.laneW, (size.height - 3 * pad) * (1 - g.nearShare) / (yEnd - yDeck));
  double get left => (size.width - c.laneW * k) / 2;
  double get deckBottom => pad + (yEnd - yDeck) * k;

  /// Screen y of the foul line (lane y = 0); the ball's radius stays visible below it.
  double get foul => size.height - pad - c.ballR * k;

  double sx(num x) => left + x * k;
  double sy(num y) => y >= yDeck ? pad + (yEnd - y) * k : foul - (foul - deckBottom) * (y / yDeck);
  Offset p(num x, num y) => Offset(sx(x), sy(y));

  /// Screen x → lane x.
  double lx(double x) => (x - left) / k;

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final q = projection.toBoard(local) - size.center(Offset.zero);
    final cs = math.cos(-angle), sn = math.sin(-angle);
    return size.center(Offset.zero) + Offset(q.dx * cs - q.dy * sn, q.dx * sn + q.dy * cs);
  }

  /// True when a finger at court point [q] may start a roll: the approach at the mover's end.
  bool inApproach(Offset q) => q.dy > deckBottom && q.dy <= size.height;

  /// The roll a swipe from [a] to [b] (court points) makes: start x at the finger, aim where the swipe line
  /// meets the head pin row, power by length. Null when it does not go towards the pins.
  ({int x, int aim, int power})? swipe(Offset a, Offset b) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final power = dragPower(dx, dy, size.height * g.dragFull);
    if (power == 0 || dy >= 0) return null;
    final t = (sy(c.headY) - a.dy) / dy;
    final x = lx(a.dx).round().clamp(c.ballR, c.laneW - c.ballR);
    return (x: x, aim: lx(a.dx + t * dx).round(), power: power);
  }

  /// Picks the frames to show from a full trace: the approach in about [approachFrames] frames,
  /// then every `steps_per_frame` steps.
  List<List<_B>> playback(List<List<_B>> trace, {int approachFrames = 40}) {
    final near = trace.where((f) => f[0].on && f[0].y < yDeck).length;
    final stride = math.max(g.stepsPerFrame, near ~/ approachFrames);
    final out = <List<_B>>[];
    for (var i = 0; i < trace.length;) {
      out.add(trace[i]);
      i += trace[i][0].on && trace[i][0].y < yDeck ? stride : g.stepsPerFrame;
    }
    if (trace.isNotEmpty && out.last != trace.last) out.add(trace.last);
    return out;
  }
}

class _LanePainter extends CustomPainter {
  _LanePainter(this.g, this.l);

  final _BowlingGameState g;
  final _Lane l;

  @override
  void paint(Canvas canvas, Size size) {
    final c = l.c;
    canvas.save();
    canvas.transform(l.projection.matrix);
    final table = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03));
    final tableImg = g._tableImg;
    if (tableImg != null) {
      paintTexture(canvas, tableImg, Offset.zero & size, tileDp: size.width / 2, rrect: table);
    } else {
      canvas.drawRRect(table, Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(l.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    final gutter = c.ballR * 1.4;
    final top = l.pad, bottom = size.height - l.pad * 0.5;
    final gutters = Rect.fromLTRB(l.sx(-gutter), top, l.sx(c.laneW + gutter), bottom);
    final edgeImg = g._edgeImg;
    if (edgeImg != null) {
      paintTexture(canvas, edgeImg, gutters, tileDp: size.width / 3);
    } else {
      canvas.drawRect(gutters, Paint()..color = const Color(Tokens.colorBowlingGutter));
    }
    canvas.drawRect(
      Rect.fromLTRB(l.sx(0), l.sy(c.deckY1), l.sx(c.laneW), bottom),
      Paint()..color = const Color(Tokens.colorBowlingLane),
    );
    final board = Paint()
      ..color = const Color(Tokens.colorBowlingBoard)
      ..strokeWidth = 1;
    for (var i = 1; i < 8; i++) {
      final x = l.sx(c.laneW * i / 8);
      canvas.drawLine(Offset(x, l.sy(c.deckY0)), Offset(x, bottom), board);
    }
    canvas.drawRect(
      Rect.fromLTRB(l.sx(0), l.sy(c.deckY1), l.sx(c.laneW), l.sy(c.deckY0)),
      Paint()..color = const Color(Tokens.colorBowlingDeck),
    );
    canvas.drawRect(
      Rect.fromLTRB(l.sx(-gutter), top, l.sx(c.laneW + gutter), l.sy(c.deckY1)),
      Paint()..color = const Color(Tokens.colorBowlingPit),
    );
    canvas.drawLine(
      l.p(0, 0),
      l.p(c.laneW, 0),
      Paint()
        ..color = const Color(Tokens.colorBowlingFoul)
        ..strokeWidth = math.max(2, c.ballR * l.k * 0.25),
    );
    _bowler(canvas, size);
    final anim = g._anim;
    final lane = g._st.lane(g._shownSeat);
    // Pins: the bodies while a roll plays, else the standing pins on their spots.
    for (var i = 0; i < 10; i++) {
      if (anim != null) {
        if (anim[i + 1].on) _pin(canvas, l.p(anim[i + 1].x, anim[i + 1].y));
      } else if (lane.standing[i]) {
        final s = c.pinSpot(i);
        _pin(canvas, l.p(s.x, s.y));
      }
    }
    final hint = g._hint?.action;
    if (hint != null) _aim(canvas, hint.x, hint.aim, hint.power, Tokens.colorBowlingHint);
    final drag = g._dragRoll;
    if (anim != null) {
      if (anim[0].on) _ball(canvas, l.p(anim[0].x, anim[0].y));
    } else if (drag != null) {
      // A helped seat's line runs on past the head pin (× aim_scale, at most to the pit), so it shows which pins
      // the ball will meet (8.4).
      final scale = g._aimScale(g.phys(g._st.turn));
      if (scale > 1) {
        final y = math.min(c.deckY1, (c.headY * scale).round());
        final x = drag.x + ((drag.aim - drag.x) * y / c.headY).round();
        canvas.drawLine(
          l.p(drag.aim, c.headY),
          l.p(x, y),
          Paint()
            ..color = const Color(Tokens.colorBowlingHint)
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(2, c.ballR * l.k * 0.15),
        );
      }
      _aim(canvas, drag.x, drag.aim, drag.power, Tokens.colorBowlingAim);
      _ball(canvas, l.p(drag.x, 0));
    } else if (hint != null) {
      _ball(canvas, l.p(hint.x, 0));
    } else if (!g._st.over) {
      _ball(canvas, l.p(c.laneW ~/ 2, 0));
    }
    canvas.restore();
  }

  /// The rolling team's figure stands beside the lane at the foul line, facing its seat (the lane is turned to it).
  void _bowler(Canvas canvas, Size size) {
    final sheet = g._bowlers[g._shownSeat == Seat.a ? 0 : 1];
    if (sheet == null) return;
    final margin = l.sx(-l.c.ballR * 1.4);
    if (margin < 16) return;
    final height = math.min(margin * 1.6, size.height * 0.16);
    paintFigure(canvas, sheet, Offset(margin / 2, l.foul + l.pad * 0.5), height);
  }

  void _pin(Canvas canvas, Offset o) {
    final r = l.c.pinR * l.k;
    final img = g._pinImg;
    if (img != null) {
      paintProp(canvas, img, Rect.fromCircle(center: o, radius: r * 1.15));
      return;
    }
    canvas.drawCircle(o, r, Paint()..color = const Color(Tokens.colorBowlingPinEdge));
    canvas.drawCircle(o, r * 0.85, Paint()..color = const Color(Tokens.colorBowlingPin));
    canvas.drawCircle(
      o,
      r * 0.5,
      Paint()
        ..color = const Color(Tokens.colorBowlingPinStripe)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.18,
    );
  }

  void _ball(Canvas canvas, Offset o) {
    // Each seat's own ball radius (a helped seat rolls a bigger ball, 8.4).
    final r = g._st.config.of(g._shownSeat).ballR * l.k;
    final team = g._shownSeat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
    canvas.drawCircle(o, r, Paint()..color = Color(team));
    final img = g._ballImg;
    if (img != null) {
      paintProp(canvas, img, Rect.fromCircle(center: o, radius: r * 0.86));
      return;
    }
    canvas.drawCircle(o, r * 0.82, Paint()..color = const Color(Tokens.colorBowlingBall));
    canvas.drawCircle(
      o - Offset(r * 0.3, r * 0.3),
      r * 0.22,
      Paint()..color = const Color(Tokens.colorBowlingBallShine),
    );
  }

  /// The aim line from the start on the foul line towards the head pin row; thicker with more power.
  void _aim(Canvas canvas, int x, int aim, int power, int color) {
    canvas.drawLine(
      l.p(x, 0),
      l.p(aim, l.c.headY),
      Paint()
        ..color = Color(color)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(2, l.c.ballR * l.k * (0.15 + 0.5 * power / 100)),
    );
  }

  @override
  bool shouldRepaint(_LanePainter old) => true;
}

/// One seat's score sheet in its apron: a box per frame with the marks above and the running total below.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.rolls, required this.frames, required this.current});

  final List<int> rolls;
  final int frames, current;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SheetPainter(rolls, frames, current), size: Size.infinite);
}

/// The marks of a frame's rolls: X strike, / spare, - nothing.
List<String> bowlingMarks(List<int> rolls) {
  final out = <String>[];
  var first = true, down = 0;
  for (final r in rolls) {
    if (first) {
      out.add(r == 10 ? 'X' : (r == 0 ? '-' : '$r'));
      if (r < 10) {
        first = false;
        down = r;
      }
    } else {
      out.add(down + r == 10 ? '/' : (r == 0 ? '-' : '$r'));
      first = true;
      down = 0;
    }
  }
  return out;
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.rolls, this.frames, this.current);

  final List<int> rolls;
  final int frames, current;

  @override
  void paint(Canvas canvas, Size size) {
    final played = bowlingFrames(rolls, frames);
    final w = size.width / frames, h = math.min(size.height, w * 2.4);
    final top = (size.height - h) / 2;
    final line = Paint()
      ..color = const Color(Tokens.colorBowlingSheetLine)
      ..style = PaintingStyle.stroke;
    for (var f = 0; f < frames; f++) {
      final box = Rect.fromLTWH(f * w, top, w, h);
      canvas.drawRect(box, Paint()..color = const Color(Tokens.colorBowlingSheet));
      canvas.drawRect(box, line);
      if (f == current - 1) {
        canvas.drawRect(
          box.deflate(1),
          Paint()
            ..color = const Color(Tokens.colorUiAccent)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      if (f >= played.length) continue;
      final marks = bowlingMarks(played[f].rolls).join(' ');
      _text(canvas, marks, Rect.fromLTWH(box.left, box.top, w, h * 0.45), Tokens.colorBowlingSheetMark, h * 0.28);
      final low = Rect.fromLTWH(box.left, box.top + h * 0.45, w, h * 0.55);
      _text(canvas, '${played[f].total}', low, Tokens.colorBowlingSheetInk, h * 0.34);
    }
  }

  void _text(Canvas canvas, String s, Rect cell, int color, double fs) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: Color(color), fontSize: fs, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: cell.width * 3);
    final scale = tp.width > cell.width - 2 ? (cell.width - 2) / tp.width : 1.0;
    canvas.save();
    canvas.translate(cell.center.dx, cell.center.dy);
    canvas.scale(scale);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
    tp.dispose();
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.rolls.length != rolls.length || old.current != current;
}
