part of 'game.dart';

/// The table layer and the aprons: board, figures, guide and seat aprons.
extension _Stage on _ZajicGameState {
  ZajicView _view(double side) => ZajicView(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final hint = _hint?.action;
      final mine = _tut != null || (playing && _anim == null && !isGuide(_physToMove ?? Seat.a));
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: ZajicBoardPainter(
                view: view,
                thickness: _t.tilt.thickness,
                highlights: mine ? _targets : const {},
                selected: hint != null && hint.by != null ? [hint.from, hint.to] : [if (_selected >= 0) _selected],
                lastMove: _last == null ? const [] : [_last!.from, _last!.to],
                stall: _st.stall,
                stallLimit: _st.config.stallLimit,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FiguresLayer(
                figures: _figures(view),
                painter: _figurePainter,
                timeS: _frame.value,
                heightDp: view.cell * 0.8,
              ),
            ),
          ),
        ],
      );
    },
  );

  List<FigureInstance> _figures(ZajicView view) {
    final now = _frame.value;
    final anim = _anim;
    final board = anim?.board ?? _st.board;
    final mover = _tut != null ? null : _physToMove;
    final wobbleT = now - _swingT0;
    final wobble = wobbleT < 0.8 ? 0.08 * math.sin(wobbleT * 18) * (0.8 - wobbleT) : 0.0;
    final out = <FigureInstance>[];
    for (var i = 0; i < board.length; i++) {
      final ch = board[i];
      if (ch == '.') continue;
      final f = ch == 'p' ? _hound : _hare;
      var at = view.center(i);
      var hop = 0.0;
      if (anim != null && i == anim.from) {
        final t = ((now - anim.t0) / _moveS).clamp(0.0, 1.0);
        at = Offset.lerp(view.center(anim.from), view.center(anim.to), t)!;
        hop = t;
      }
      final stand = view.stand(at);
      final cue = _cues.at(anim != null && i == anim.from ? anim.to : i, now);
      final owner = phys(ch == 'p' ? Seat.a : Seat.b);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      out.add(
        FigureInstance(
          team: f.team,
          role: f.role,
          feet: stand.feet,
          scale: stand.scale,
          facing: facing,
          phase: i / zajicPoints,
          hop: hop,
          wobble: wobble,
          clip: cue.clip,
          clipT: cue.clipT,
          bubble: cue.bubble,
          bubbleT: cue.bubbleT,
        ),
      );
    }
    return out;
  }

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          voice: _s.tuning.sound.voices.guide,
          buttonDp: _t.buttonDp,
          onNext: _anim == null && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = tut == null && phase == TablePhase.play && _physToMove == p;
    final notice = _hint != null && _hint!.seat == p ? _hint!.text : (toMove ? tr(locale, MessageKey.yourTurn) : null);
    final asked = _undoAsk != null && _undoAsk != p;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_wins[p]}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hints[p],
        onHint: toMove ? () => _askHint(p) : null,
        onUndo: tut == null && phase == TablePhase.play && _game.canUndo && _undoAsk == null && !isGuide(p)
            ? () => _undo(p)
            : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
      overlay: asked
          ? ApronQuestion(
              text: tr(locale, MessageKey.undoConfirm),
              buttonDp: _t.buttonDp,
              onYes: () => _undo(_undoAsk!, confirmed: true),
              onNo: _keepMove,
            )
          : null,
    );
  }
}
