import 'dart:async';
import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart' show SpriteSheet;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

part 'court.dart';

/// Prase at the table (specs/games/prase.md v2): one big die in the middle, each player's banked total as a
/// track at their own edge. Roll or bank from the apron, or tap the tray (roll) and your own track (bank).
class PraseGame extends StatefulWidget {
  const PraseGame({super.key, required this.setup, required this.onExit, this.skin, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;
  final void Function(PraseV2State state)? onState;

  @override
  State<PraseGame> createState() => _PraseGameState();
}

class _PraseGameState extends State<PraseGame> with TickerProviderStateMixin, TableShell<PraseGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPrase get _g => _s.tuning.games.prase;
  String get _loc => locale;

  final _rules = PraseTable();
  late PraseV2State _st;

  /// What the table and aprons show: the state before a roll until the die has landed.
  late PraseV2State _shown;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  SpriteSheet? _d6;

  ({PraseV2Action action, String text, Seat seat})? _hint;
  Timer? _hintTimer, _rollTimer;
  double? _rollT0;
  int _rolls = 0;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  TutorialRun<PraseV2State, PraseV2Action>? _tut;
  bool _tutorialSeen = false;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    widget.skin?.die('d6').then((s) => mounted ? setState(() => _d6 = s) : null);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // Fér hra (8.4 dice): the helped seat has extra rolls per turn; the adapter takes them per rules seat.
    final extra = _s.tuning.handicap.dice.extraRolls;
    _st = _rules.start(
      PraseConfig.fromTuning(_g),
      roundSeed,
      nearWin: _g.nearWin,
      extraRolls: [for (final seat in Seat.values) extra[handicapEdge(phys(seat))]],
    );
    _hint = null;
    _rollT0 = null;
    _rollTimer?.cancel();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['prase']!, PraseTutorial(_rules), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    _shown = _st;
    widget.onState?.call(_st);
  }

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final a = tut.playDemo();
      _show(a, tut.state, then: () {});
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    setState(() {
      tut.next();
      if (!tut.done) _st = _shown = tut.state;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _rollTimer?.cancel();
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// A move by the player: the rules in the game, the tutorial's check during the lesson (a wrong try changes
  /// nothing, 8.1).
  void _act(PraseV2Action a) {
    final tut = _tut;
    if (tut == null) {
      _apply(a);
      return;
    }
    if (!tut.waitsForPlayer || !tut.tryMove(a)) return;
    _show(
      a,
      tut.state,
      then: () =>
          Future.delayed(const Duration(milliseconds: 600), () => mounted && _tut == tut ? _tutorialNext() : null),
    );
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _rollTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _rollT0 != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PraseV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(PraseV2Action a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    _show(a, next, then: afterMove);
    shellEvents(_rules.events(prev, a, next));
  }

  /// Puts [next] on the table: a roll tumbles for `dice.roll_ms` before the aprons show it, then [then] runs.
  void _show(PraseV2Action a, PraseV2State next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    if (a.isRoll) {
      _rolls++;
      setState(() => _rollT0 = _frame.value);
      _s.sound.play('roll');
      _rollTimer = Timer(Duration(milliseconds: _s.tuning.dice.rollMs), () {
        if (!mounted) return;
        setState(() {
          _rollT0 = null;
          _shown = _st;
        });
        then();
      });
      return;
    }
    if (a.isHold) _s.sound.play('place');
    setState(() => _shown = _st);
    then();
  }

  bool _canAct(Seat p) => _physToMove == p && !_busy && playing && !isGuide(p) && (_tut == null || p == Seat.a);

  void _roll(Seat p) {
    if (_canAct(p)) _act(PraseV2Action.roll(_st.turn));
  }

  void _hold(Seat p) {
    if (_canAct(p) && _st.turnScore > 0) _act(PraseV2Action.hold(_st.turn));
  }

  void _onTable(SeatPointer p, _Court court) {
    if (p.phase != PointerPhase.down) return;
    final at = court.projection.toBoard(p.local);
    if (court.tray.contains(at)) {
      _roll(p.seat);
    } else if (court.track(p.seat).inflate(court.trackPad).contains(at)) {
      _hold(p.seat);
    }
  }

  MessageKey _hintText(HintReason r) => switch (r) {
    HintReason.score => MessageKey.praseHintWin,
    HintReason.safe => MessageKey.praseHintHold,
    HintReason.risk => MessageKey.praseHintRoll,
    _ => hintKey(r),
  };

  void _askHint(Seat p) {
    if (_busy || _tut != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ (_st.round * 64 + _rolls), seat));
    final key = _hintText(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, text: tr(_loc, key), seat: p));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: _t.apronMinDp,
            square: false,
            aspect: _Court.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height * _Court.trackH,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: _table(size),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _courtOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Court _courtOf(Size size) => _Court(
    size,
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(Size size) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(size: size, painter: _CourtPainter(this, _courtOf(size))),
  );

  String? _notice(Seat p, bool toMove) {
    if (_hint != null && _hint!.seat == p) return _hint!.text;
    final v = _shown;
    if (phase != TablePhase.play) return null;
    if (toMove) {
      // Fér hra: a one taken back by an extra roll; the turn goes on.
      if (v.saved > 0 && v.die == 1 && !v.bust) return tr(_loc, MessageKey.praseSaved);
      return v.turnScore > 0 ? tr(_loc, MessageKey.praseTurn, {'n': v.turnScore}) : tr(_loc, MessageKey.yourTurn);
    }
    // The seat that just rolled a one keeps the news until the next player rolls.
    if (v.bust && v.die == 1 && v.turn != rulesOf(p)) return tr(_loc, MessageKey.praseBust);
    return null;
  }

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: _loc,
          sound: _s.sound,
          buttonDp: _t.buttonDp,
          onNext: !tut.waitsForPlayer && _rollT0 == null ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final act = toMove && !isGuide(p) && playing;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: tr(_loc, MessageKey.praseScore, {'n': _shown.score(rulesSeat), 'target': _rules.config.target}),
        toMove: toMove,
        notice: _notice(p, toMove),
        guide: isGuide(p),
        hand: act
            ? Row(
                children: [
                  Expanded(
                    child: _ActButton(
                      key: const ValueKey('prase-roll'),
                      label: tr(_loc, MessageKey.praseRoll),
                      roll: true,
                      lit: _hint?.seat == p && _hint!.action.isRoll,
                      onTap: () => _roll(p),
                    ),
                  ),
                  const SizedBox(width: Tokens.spaceSm),
                  Expanded(
                    child: _ActButton(
                      key: const ValueKey('prase-hold'),
                      label: tr(_loc, MessageKey.praseHold),
                      roll: false,
                      lit: _hint?.seat == p && _hint!.action.isHold,
                      onTap: _st.turnScore > 0 ? () => _hold(p) : null,
                    ),
                  ),
                ],
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: act ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
