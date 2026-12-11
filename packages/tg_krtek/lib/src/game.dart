import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'field.dart';
import 'table_rules.dart';
import 'tutorial.dart';

/// Krtek at the table (specs/games/krtek.md v2): each seat whacks the moles in its own half, both at once; the
/// moles pop up in the same holes at the same time for both. In solo the guide whacks after its reaction time.
class KrtekGame extends StatefulWidget {
  const KrtekGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(KrtekV2State state)? onState;
  final Skin? skin;

  @override
  State<KrtekGame> createState() => _KrtekGameState();
}

class _KrtekGameState extends State<KrtekGame> with TickerProviderStateMixin, TableShell<KrtekGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesKrtek get _g => _s.tuning.games.krtek;

  final _rules = KrtekTable();
  late KrtekV2State _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  final _sprites = FigureSprites.l0();
  late final _figures = FigurePainter(_sprites);
  late Map<Seat, Prng> _ai;
  late Prng _react;
  int? _aiDue;
  int _secondsShown = -1;

  /// Recent whacks per physical seat: hole → clock ms of the whack.
  final Map<Seat, Map<int, int>> _hits = {Seat.a: {}, Seat.b: {}};

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play && _tut == null,
      ticks: _ticks,
      frame: () => _frame.value++,
    );
    _start(first: true);
    _loadSkin();
  }

  /// The world's critter (9.2 "vylézá v Krtkovi") for both halves; L0 code drawing otherwise.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final sheet = await skin.figure(null, Role.critter);
    if (sheet == null || !mounted) return;
    setState(() {
      _figures.sheets[(0, Role.critter)] = sheet;
      _figures.sheets[(1, Role.critter)] = sheet;
    });
  }

  @override
  void newGame() => _start(first: false);

  /// Pace 1–5: the guide's level in solo, the tuning's `level` at the table.
  int get _pace => _s.mode == SeatMode.solo ? _s.aiLevel : _g.level;

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init(krtekConfig(_g, _pace, delay: _delay()), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _react = Prng(roundSeed ^ 0x4B27);
    _aiDue = null;
    _secondsShown = -1;
    for (final m in _hits.values) {
      m.clear();
    }
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): a frozen board over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['krtek']!, KrtekTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      clock.start(); // flashes and clips run on the table clock; the rules clock stands
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fair play (8.4, postreh): the stronger seat's moles stay underground `delay_ms[e]` longer (rules `delay`,
  /// ticks of rules seats A and B).
  List<int> _delay() {
    final ms = _s.tuning.handicap.postreh.delayMs;
    int of(Seat rules) => ms[handicapEdge(phys(rules).other)] * _g.tickHz ~/ 1000;
    return [of(Seat.a), of(Seat.b)];
  }

  TutorialRun<KrtekV2State, KrtekV2Action>? _tut;
  bool _tutorialSeen = false;

  /// The tutorial step the player already fulfilled (a second tap waits for the next step).
  int _tutorialMet = -1;

  /// Plays the guide's demo whack of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      final a = tut.playDemo();
      _s.sound.play('capture');
      setState(() {
        _hits[Seat.a]![a.hole] = clock.elapsedMilliseconds;
        _st = tut.state;
      });
      widget.onState?.call(_st);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) return _endTutorial();
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() => setState(() {
    tutorialEnded(completed: _tut?.done ?? false);
    _tut = null;
    _tutorialSeen = true;
    _start(first: true);
  });

  /// A whack of the player during the tutorial: the expected one plays, any other changes nothing (8.1).
  void _tutorialHit(Seat p, int hole) {
    final tut = _tut!;
    if (p != Seat.a || !tut.waitsForPlayer || _tutorialMet == tut.index) return;
    final a = KrtekV2Action.hit(Seat.a, hole);
    final before = tut.state;
    if (!tut.tryMove(a)) return;
    _tutorialMet = tut.index;
    _s.sound.play(before.seen(Seat.a, hole).kind == 'bomb' ? 'flip' : 'capture');
    setState(() {
      _hits[Seat.a]![hole] = clock.elapsedMilliseconds;
      _st = tut.state;
    });
    widget.onState?.call(_st);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    _sprites.dispose();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(KrtekV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    var changed = false;
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    for (final e in events) {
      switch (e.type) {
        case GameEventType.scored:
          _s.sound.play('capture');
          changed = true;
        case GameEventType.mismatched:
          _s.sound.play('flip');
          changed = true;
        default:
      }
    }
    if (a.op == KrtekOp.hit) _hits[phys(a.by!)]![a.hole] = clock.elapsedMilliseconds;
    final secs = (_st.ticksLeft + _g.tickHz - 1) ~/ _g.tickHz;
    if (changed || secs != _secondsShown || _st.over) {
      _secondsShown = secs;
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const KrtekV2Action.timeout());
        break;
      }
      _apply(const KrtekV2Action.tick(1));
      _guide();
    }
  }

  /// Solo: once a mole shows in the guide's half, it whacks after its reaction time (spec "AI").
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    if (_st.targets(seat).isEmpty) {
      _aiDue = null;
      return;
    }
    _aiDue ??= _st.tick + _reactTicks();
    if (_st.tick < _aiDue!) return;
    _aiDue = null;
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  int _reactTicks() {
    final ms = _g.aiReactMs[_s.aiLevel - 1] + _react.nextInt(2 * _g.aiJitterMs + 1) - _g.aiJitterMs;
    return math.max(1, ms * _g.tickHz ~/ 1000);
  }

  void _onTable(SeatPointer p, KrtekField field) {
    if (p.phase != PointerPhase.down || !playing || _st.over || isGuide(p.seat)) return;
    final hole = field.holeAt(p.seat, p.local);
    if (hole != null && _tut != null) return _tutorialHit(p.seat, hole);
    if (hole != null) _apply(KrtekV2Action.hit(rulesOf(p.seat), hole));
  }

  KrtekHalf _half(Seat p) {
    final now = clock.elapsedMilliseconds;
    final hits = _hits[p]!..removeWhere((_, t) => now - t > _g.hitMs);
    final seat = rulesOf(p);
    return KrtekHalf(
      phys: p,
      team: seat == Seat.a ? 0 : 1,
      // A mole held back by fair play is still underground for this seat.
      holes: [for (var i = 0; i < _st.config.base.holes; i++) _st.seen(seat, i)],
      hits: {for (final e in hits.entries) e.key: (now - e.value) / _g.hitMs},
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final t = tableTuning;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: t.apronMinDp,
            square: false,
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final field = KrtekField(layout.table.size, holes: _g.holes, turnTop: _s.mode == SeatMode.naproti);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(
                size: field.size,
                painter: KrtekPainter(
                  field: field,
                  halves: [_half(Seat.a), _half(Seat.b)],
                  figures: _figures,
                  upTicks: _g.upTicks[_pace - 1],
                  riseTicks: _g.riseTicks,
                  timeS: clock.elapsedMilliseconds / 1000,
                ),
              ),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing ? HalfTouch(field.halfOf) : const TurnTouch(null),
              onTable: (p) => _onTable(p, field),
            ),
          );
        },
      ),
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
          buttonDp: tableTuning.buttonDp,
          onNext: tut.waitsForPlayer ? null : _tutorialNext,
          onSkip: _endTutorial,
        ),
      );
    }
    final seat = rulesOf(p);
    final fresh = _st.scoreA + _st.scoreB + _st.hitsA + _st.hitsB == 0 && !isGuide(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(seat)}',
        toMove: playing,
        guide: isGuide(p),
        notice: phase != TablePhase.play
            ? null
            : fresh
            ? tr(locale, MessageKey.krtekWhack)
            : tr(locale, MessageKey.krtekTime, {'s': math.max(0, _secondsShown)}),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
