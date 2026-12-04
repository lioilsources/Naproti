part of 'game.dart';

/// The table layers and the apron notices of the game state.
extension on _CloveceGameState {
  CloveceView _view(double side) => CloveceView(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final hint = _hint?.action;
      final mine = playing && !isGuide(_physToMove ?? Seat.a);
      final movable = mine ? _movable : const <int, int>{};
      final hinted = hint != null && hint.op == CloveceOp.move
          ? [cellOf(hint.by!, hint.piece, _st.of(hint.by!)[hint.piece])]
          : const <int>[];
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: CloveceBoardPainter(
                view: view,
                thickness: _t.tilt.thickness,
                figures: _st.a.length,
                highlights: hinted.isEmpty ? movable.values.toSet() : {for (final h in hinted) movable[h] ?? h},
                selected: hinted.isEmpty ? movable.keys.toList() : hinted,
                lastMove: _last,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: DiceLayer(
                view: view,
                dice: _dice,
                faces: _faces,
                rolling: _rolling?.seat,
                rollT: _rolling == null ? 1 : (_frame.value - _rolling!.t0) / (_s.tuning.dice.rollMs / 1000),
                ready: playing && !_busy && !_st.moving ? _st.turn : null,
                seed: _st.plies,
                timeS: _frame.value,
                sheet: _d6,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FiguresLayer(
                figures: _figures(view),
                painter: _figurePainter,
                timeS: _frame.value,
                heightDp: view.cell * 1.05,
              ),
            ),
          ),
        ],
      );
    },
  );

  List<FigureInstance> _figures(CloveceView view) {
    final now = _frame.value;
    final anim = _anim;
    final st = anim?.before ?? _st;
    final g = view.grid;
    final out = <FigureInstance>[];
    for (final seat in Seat.values) {
      final owner = phys(seat);
      final mover = _physToMove;
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      final mine = st.of(seat);
      for (var i = 0; i < mine.length; i++) {
        var at = g.center(cellOf(seat, i, mine[i]));
        var hop = 0.0;
        if (anim != null && anim.seat == seat && anim.piece == i) {
          final t = anim.dur <= 0 ? 1.0 : ((now - anim.t0) / anim.dur).clamp(0.0, 1.0);
          final x = t * (anim.path.length - 1);
          final k = x.floor().clamp(0, anim.path.length - 2);
          at = Offset.lerp(g.center(anim.path[k]), g.center(anim.path[k + 1]), x - k)!;
          hop = x - k;
        }
        final stand = g.stand(at);
        final cue = _cues.at(pieceId(seat, i), now);
        out.add(
          FigureInstance(
            team: seat == Seat.a ? 0 : 1,
            role: Role.pawn,
            feet: stand.feet,
            scale: stand.scale,
            facing: facing,
            phase: pieceId(seat, i) / 8,
            hop: hop,
            clip: cue.clip,
            clipT: cue.clipT,
            bubble: cue.bubble,
            bubbleT: cue.bubbleT,
          ),
        );
      }
    }
    return out;
  }

  String? _noticeFor(Seat p, bool toMove) {
    if (_hint != null && _hint!.seat == p) return _hint!.text;
    if (_notice != null && _notice!.seat == p) return tr(locale, _notice!.key);
    if (!toMove || _busy) return null;
    return _st.moving ? tr(locale, MessageKey.clovecePick, {'n': _st.roll}) : tr(locale, MessageKey.yourTurn);
  }
}
