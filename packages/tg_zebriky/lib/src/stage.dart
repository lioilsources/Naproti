part of 'game.dart';

/// The table layer of the game: dice looks, the painted path and the figures on their walk.
extension _Stage on _ZebrikyGameState {
  /// How each physical seat's die looks now: tumbling while it rolls, else the last face (spec "Naproti").
  ZebrikyDieLook _dieLook(Seat p) {
    final turn = _s.mode == SeatMode.naproti && p == Seat.b && _dieType != DieType.d6 ? math.pi : 0.0;
    final roll = _roll;
    final ready = playing && !_busy && _physToMove == p && !isGuide(p) && !seesaw.swinging;
    if (roll != null && roll.seat == p) {
      final t = (_frame.value - roll.t0) / (_s.tuning.dice.rollMs / 1000);
      final f = rollFrame(_dieType, roll.face, t, seed: _st.plies);
      return (face: f.face, angle: turn + f.angle, lift: f.lift, ready: false);
    }
    return (face: _shown[p] ?? _faces, angle: turn, lift: 0, ready: ready);
  }

  Widget _table(ZebrikyBoard board) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final pr = _projection(board.side);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: ZebrikyTablePainter(
                board: board,
                projection: pr,
                thickness: _t.tilt.thickness,
                jumps: _st.jumps,
                nestTeam: {phys(Seat.a): 0, phys(Seat.b): 1},
                dieType: _dieType,
                dice: {for (final p in Seat.values) p: _dieLook(p)},
                dicePainter: _dice,
                dieSheet: _dieSheet,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FiguresLayer(
                figures: _figures(board, pr),
                painter: _figurePainter,
                timeS: _frame.value,
                heightDp: board.fieldR * 2.6,
              ),
            ),
          ),
        ],
      );
    },
  );

  /// Where figure [seat] stands now and how far into a hop it is.
  (Offset, double) _place(ZebrikyBoard board, Seat seat) {
    final w = _walk;
    if (w != null && w.seat == seat.index) {
      var t = _frame.value - w.t0;
      if (t <= 0) return (w.pts.first * board.side, 0);
      for (var i = 0; i < w.durs.length; i++) {
        if (t < w.durs[i]) {
          final k = t / w.durs[i];
          return (Offset.lerp(w.pts[i], w.pts[i + 1], k)! * board.side, w.hops[i] ? k : 0);
        }
        t -= w.durs[i];
      }
      return (w.pts.last * board.side, 0);
    }
    final pos = _st.posOf(seat);
    var at = board.at(pos, phys(seat));
    // Two figures on one field stand side by side.
    if (pos > 0 && pos == _st.posOf(seat.other)) at += Offset(board.fieldR * (seat == Seat.a ? -0.45 : 0.45), 0);
    return (at, 0);
  }

  List<FigureInstance> _figures(ZebrikyBoard board, TableProjection pr) {
    final now = _frame.value;
    return [
      for (final seat in Seat.values)
        () {
          final (at, hop) = _place(board, seat);
          final scale = pr.depthScale(at);
          final cue = _cues.at(seat.index, now);
          return FigureInstance(
            team: seat.index,
            role: Role.pawn,
            feet: pr.toScreen(at) + Offset(0, board.fieldR * 0.6 * scale),
            scale: scale,
            facing: SeatTransform.angleFor(phys(seat)),
            phase: seat.index * 0.5,
            hop: hop,
            clip: cue.clip,
            clipT: cue.clipT,
            bubble: cue.bubble,
            bubbleT: cue.bubbleT,
          );
        }(),
    ];
  }
}

/// The die chooser in the apron before the first roll: shows the current die, a tap takes the next one.
class _DieChoice extends StatelessWidget {
  const _DieChoice({
    required this.type,
    required this.size,
    required this.painter,
    required this.label,
    required this.onTap,
  });

  final DieType type;
  final double size;
  final DicePainter painter;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _DieGlyph(type, painter)),
      ),
    ),
  );
}

class _DieGlyph extends CustomPainter {
  _DieGlyph(this.type, this.dice);

  final DieType type;
  final DicePainter dice;

  @override
  void paint(Canvas canvas, Size size) =>
      dice.paint(canvas, size.center(Offset.zero), size.shortestSide * 0.62, type, type.faces);

  @override
  bool shouldRepaint(_DieGlyph old) => old.type != type;
}
