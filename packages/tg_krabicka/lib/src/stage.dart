part of 'game.dart';

/// The table layer and the aprons: box looks, dice looks, the variant and die-count buttons.
extension _Stage on _KrabickaGameState {
  /// Physical seat [p]'s box: its rules seat's tiles with flips, picks and the hint.
  KrabickaBoxLook _boxLook(Seat p) {
    final seat = rulesOf(p);
    final open = _st.openOf(seat);
    final now = _frame.value;
    final flipS = _g.flipMs / 1000;
    final hint = _hint != null && _hint!.seat == p ? _hint!.tiles : const <int>[];
    final mine = _physToMove == p;
    return (
      turn: _s.mode == SeatMode.naproti && p == Seat.b ? math.pi : 0.0,
      tiles: [
        for (var t = 1; t <= _st.config.tiles; t++)
          (
            down: open.contains(t)
                ? 0.0
                : (() {
                    final t0 = _flips[(seat.index, t)];
                    return t0 == null ? 1.0 : ((now - t0) / flipS).clamp(0.0, 1.0);
                  })(),
            picked: mine && _picked.contains(t),
            hinted: hint.contains(t),
          ),
      ],
    );
  }

  /// The dice in the tray: tumbling while they roll, else the last faces (spec "Naproti").
  List<KrabickaDieLook> _diceLooks() {
    final mover = _physToMove;
    final turn = _s.mode == SeatMode.naproti && _dieType != DieType.d6 && mover == Seat.b ? math.pi : 0.0;
    final roll = _roll;
    if (roll != null) {
      final t = (_frame.value - roll.t0) / (_s.tuning.dice.rollMs / 1000);
      return [
        for (var i = 0; i < roll.faces.length; i++)
          () {
            final f = rollFrame(_dieType, roll.faces[i], t, seed: _st.plies * 3 + i);
            return (face: f.face, angle: turn + f.angle, lift: f.lift, ready: false);
          }(),
      ];
    }
    final ready = _human && _st.need == 0 && !seesaw.swinging;
    final n = _st.need == 0
        ? (_oneDie && KrabickaRules.oneDieAllowed(_st) ? 1 : _st.config.dice.length)
        : _st.dice.length;
    return [
      for (var i = 0; i < n; i++)
        (face: i < _st.dice.length ? _st.dice[i] : _st.config.dice[i], angle: turn, lift: 0.0, ready: ready),
    ];
  }

  Widget _table(KrabickaBoard board) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(
      size: Size.square(board.side),
      painter: KrabickaTablePainter(
        board: board,
        projection: _projection(board.side),
        thickness: _t.tilt.thickness,
        boxes: {for (final p in Seat.values) p: _boxLook(p)},
        dieType: _dieType,
        dice: _diceLooks(),
        dicePainter: _dice,
        dieSheet: _dieSheet,
      ),
    ),
  );

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          buttonDp: _t.buttonDp,
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final mine = toMove && !isGuide(p);
    final String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_flash != null && _flash!.seat == p) {
      notice = _flash!.text;
    } else if (mine && !_busy) {
      notice = _st.need == 0
          ? tr(locale, MessageKey.krabickaRoll)
          : tr(locale, MessageKey.krabickaPick, {'need': '${_st.need}'});
    } else {
      notice = null;
    }
    final choose =
        _tut == null && playing && _st.plies == 0 && !_busy && !isGuide(p) && (toMove || _s.mode == SeatMode.solo);
    Widget? hand;
    if (choose) {
      final name = tr(locale, switch (_variant) {
        1 => MessageKey.krabickaVariantD12,
        2 => MessageKey.krabickaVariantJunior,
        _ => MessageKey.krabickaVariantClassic,
      });
      hand = _DiceButton(
        type: _dieType,
        count: _st.config.dice.length,
        size: _t.buttonDp,
        painter: _dice,
        label: tr(locale, MessageKey.krabickaVariant, {'variant': name}),
        onTap: _chooseVariant,
      );
    } else if (mine && _st.need == 0 && KrabickaRules.oneDieAllowed(_st)) {
      hand = _DiceButton(
        type: _dieType,
        count: _oneDie ? 1 : 2,
        size: _t.buttonDp,
        painter: _dice,
        label: tr(locale, _oneDie ? MessageKey.krabickaOneDie : MessageKey.krabickaTwoDice),
        onTap: _human ? _toggleDie : null,
      );
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.score[rulesSeat.index]}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: hand,
        hintsLeft: hintBadge(p),
        onHint: mine && _st.need > 0 ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// An apron button showing [count] dice of [type]: the variant before the first roll, later one or two dice.
class _DiceButton extends StatelessWidget {
  const _DiceButton({
    required this.type,
    required this.count,
    required this.size,
    required this.painter,
    required this.label,
    required this.onTap,
  });

  final DieType type;
  final int count;
  final double size;
  final DicePainter painter;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: size * 1.4,
        height: size,
        child: CustomPaint(painter: _DiceGlyph(type, count, painter)),
      ),
    ),
  );
}

class _DiceGlyph extends CustomPainter {
  _DiceGlyph(this.type, this.count, this.dice);

  final DieType type;
  final int count;
  final DicePainter dice;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height * 0.5;
    if (count == 1) {
      dice.paint(canvas, size.center(Offset.zero), s * 1.1, type, type.faces);
      return;
    }
    dice.paint(canvas, Offset(size.width * 0.32, size.height * 0.55), s, type, 5, angle: -0.25);
    dice.paint(canvas, Offset(size.width * 0.68, size.height * 0.45), s, type, 3, angle: 0.2);
  }

  @override
  bool shouldRepaint(_DiceGlyph old) => old.type != type || old.count != count;
}
