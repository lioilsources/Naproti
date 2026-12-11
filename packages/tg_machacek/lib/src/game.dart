import 'dart:async';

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
import 'table.dart';
import 'tutorial.dart';

/// Macháček at the table (specs/games/machacek.md): the cup in the holder's apron (`PeekCup`), the claim menu and
/// the answer buttons in each player's half of the table.
class MachacekGame extends StatefulWidget {
  const MachacekGame({super.key, required this.setup, required this.onExit, this.skin, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;
  final void Function(MachacekState state)? onState;

  @override
  State<MachacekGame> createState() => _MachacekGameState();
}

class _MachacekGameState extends State<MachacekGame> with TickerProviderStateMixin, TableShell<MachacekGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesMachacek get _g => _s.tuning.games.machacek;

  final _rules = MachacekRules();
  late MachacekState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  SpriteSheet? _d6;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  double? _rollT0;
  bool _revealing = false;
  Timer? _rollTimer, _revealTimer, _hintTimer;
  ({MachacekAction action, String text, Seat seat})? _hint;

  TutorialRun<MachacekState, MachacekAction>? _tut;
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
    // Fér hra (8.4 dice): the helped seat may roll again under its cup; config per rules seat.
    final extra = _s.tuning.handicap.dice.extraRolls;
    _st = _rules.init({
      'lives': _g.lives,
      'machacekLoss': _g.machacekLoss,
      'starLives': _g.starLives,
      'aiErrorPct': _g.aiErrorPct,
      'aiBluffPct': _g.aiBluffPct,
      'aiDoubtPermille': _g.aiDoubtPermille,
      'extraRollsA': extra[handicapEdge(phys(Seat.a))],
      'extraRollsB': extra[handicapEdge(phys(Seat.b))],
    }, roundSeed);
    _rollTimer?.cancel();
    _revealTimer?.cancel();
    _rollT0 = null;
    _revealing = false;
    _hint = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['machacek']!, MachacekTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final prev = tut.state;
      final a = tut.playDemo();
      _show(prev, a, tut.state, then: () => setState(() {}));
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
      if (!tut.done) _st = tut.state;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _rollTimer?.cancel();
    _revealTimer?.cancel();
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// A move by the player: the rules in the game, the tutorial's check during the lesson (a wrong try changes
  /// nothing, 8.1).
  void _act(MachacekAction a) {
    final tut = _tut;
    if (tut == null) {
      _apply(a);
      return;
    }
    final prev = tut.state;
    if (!tut.waitsForPlayer || !tut.tryMove(a)) return;
    _show(
      prev,
      a,
      tut.state,
      then: () =>
          Future.delayed(const Duration(milliseconds: 600), () => mounted && _tut == tut ? _tutorialNext() : null),
    );
  }

  @override
  void dispose() {
    disposeShell();
    _rollTimer?.cancel();
    _revealTimer?.cancel();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove {
    final m = _rules.toMove(_st);
    return m == null ? null : phys(m);
  }

  bool get _busy => _rollT0 != null || _revealing;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const MachacekAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(MachacekAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    _show(prev, a, next, then: afterMove);
    shellEvents(_rules.events(prev, a, next));
  }

  /// Puts [next] on the table: the cup shakes after a roll, the lifted cup stays `reveal_ms`; then [then] runs.
  void _show(MachacekState prev, MachacekAction a, MachacekState next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    _hintTimer?.cancel();
    if (a.op == MachacekOp.roll) {
      setState(() => _rollT0 = _frame.value);
      _s.sound.play('roll');
      _rollTimer = Timer(Duration(milliseconds: _s.tuning.dice.rollMs), () {
        if (!mounted) return;
        setState(() => _rollT0 = null);
        then();
      });
      return;
    }
    if (_st.outcome.isNotEmpty && prev.outcome.isEmpty) {
      // The round ended: the lifted cup (or the believed Macháček) stays on the table for a moment.
      setState(() => _revealing = true);
      _s.sound.play('place');
      _revealTimer = Timer(Duration(milliseconds: _g.revealMs), () {
        if (!mounted) return;
        setState(() => _revealing = false);
        then();
      });
      return;
    }
    if (a.by != null) _s.sound.play('place');
    setState(() {});
    then();
  }

  void _onTable(SeatPointer p, MachacekTableLayout l) {
    if (p.phase != PointerPhase.down || _busy || p.seat != _physToMove) return;
    if (_tut != null && p.seat != Seat.a) return;
    final at = l.toFrame(p.local, top: p.seat == Seat.b, turned: _turned(p.seat));
    final seat = rulesOf(p.seat);
    switch (_st.phase) {
      case MachacekPhase.roll:
        if (l.rollButton.contains(at)) _act(MachacekAction(seat, MachacekOp.roll));
      case MachacekPhase.claim:
        if (_st.canReroll && l.rerollButton.inflate(l.rerollButton.width * 0.2).contains(at)) {
          _act(MachacekAction(seat, MachacekOp.roll));
          return;
        }
        final r = l.menuAt(at);
        if (r > rankOf(_st.claim)) _act(MachacekAction(seat, MachacekOp.claim, machacekOrder[r]));
      case MachacekPhase.answer:
        if (l.believeButton.contains(at)) _act(MachacekAction(seat, MachacekOp.believe));
        if (l.doubtButton.contains(at)) _act(MachacekAction(seat, MachacekOp.doubt));
      case MachacekPhase.over:
        break;
    }
  }

  bool _turned(Seat physSeat) => _s.mode == SeatMode.naproti && physSeat == Seat.b;

  /// Hints only while answering: a hinted claim would show the other player the dice (spec "AI").
  void _askHint(Seat p) {
    if (_busy || _tut != null || _st.phase != MachacekPhase.answer || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.turns, seat));
    final reason = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, text: tr(locale, reason), seat: p));
    guideSpeak(reason);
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
            aspect: 0.72,
            puppets: _s.mode == SeatMode.loutky,
          );
          seesaw.maxDeg = 0; // no board: the table stays flat (spec "Naproti")
          final l = MachacekTableLayout(layout.table.size);
          return shellStack(
            layout: layout,
            table: CustomPaint(size: layout.table.size, painter: MachacekTablePainter(_scene, _dice, _d6, _frame)),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy),
              onTable: (p) => _onTable(p, l),
            ),
          );
        },
      ),
    );
  }

  /// The table from the public view only.
  MachacekScene _scene() {
    final mover = _physToMove;
    final human = mover != null && playing && !_busy && !isGuide(mover);
    return MachacekScene(
      view: _rules.view(_st, null),
      lives: _st.config.lives,
      rulesOf: rulesOf,
      turned: _s.mode == SeatMode.naproti,
      controls: human ? mover : null,
      rolling: _rollT0 == null ? null : _frame.value - _rollT0!,
      hint: _hint?.action,
      reroll: human && _st.canReroll,
    );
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
          buttonDp: _t.buttonDp,
          onNext: !tut.waitsForPlayer && !_busy ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final seat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    return Apron(
      turned: _turned(p),
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.lives(seat)}',
        toMove: toMove,
        notice: _notice(p, toMove),
        guide: isGuide(p),
        hand: _st.holder == seat && !_st.over ? _cup(p, seat) : null,
        hintsLeft: hintBadge(p),
        onHint: toMove && _st.phase == MachacekPhase.answer ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }

  /// The cup over the holder's dice; it paints only what the holder's own view gives.
  Widget _cup(Seat p, Seat seat) {
    final roll = _rules.view(_st, seat)['roll'] as int;
    return PeekCup(
      key: ValueKey(('cup', p)),
      seat: p,
      mode: _s.mode,
      tuning: _t.peek,
      count: 2,
      enabled: phase == TablePhase.play && !paused && roll != 0 && !_st.revealed,
      paintDie: (canvas, rect, i) {
        if (roll == 0) return;
        final (hi, lo) = diceOf(roll);
        _dice.paint(canvas, rect.center, rect.shortestSide, DieType.d6, i == 0 ? hi : lo, sheet: _d6);
      },
    );
  }

  String? _notice(Seat p, bool toMove) {
    if (_hint != null && _hint!.seat == p) return _hint!.text;
    if (_revealing && _st.revealed) {
      return tr(locale, _st.outcome == 'lie' ? MessageKey.machacekLie : MessageKey.machacekTrue);
    }
    if (!toMove) return _st.phase == MachacekPhase.claim ? tr(locale, MessageKey.machacekWait) : null;
    if (_busy) return null;
    return tr(locale, switch (_st.phase) {
      MachacekPhase.roll => MessageKey.machacekRoll,
      MachacekPhase.claim => MessageKey.machacekClaim,
      _ => MessageKey.machacekAnswer,
    });
  }
}
