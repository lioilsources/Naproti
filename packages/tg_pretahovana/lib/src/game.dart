import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'field.dart';
import 'rules.dart';
import 'tutorial.dart';

/// The rules config from the tuning (spec "Config"); [pull] overrides the pull strength of seats A and B (fair play).
Map<String, Object?> pretahovanaConfig(TuningGamesPretahovana g, {List<int>? pull}) => {
  'goal': g.goal,
  'windowTicks': g.windowTicks,
  'cap': g.cap,
  'gameTicks': g.gameTicks,
  'nearPct': g.nearPct,
  'comebackPct': g.comebackPct,
  'starPct': g.starPct,
  'pull': pull ?? g.pull,
};

/// Roles of a team from the centre outwards: the last one is the anchor (heavy).
List<Role> teamRoles(int n) => [
  for (var i = 0; i < n; i++) i == n - 1 ? Role.heavy : (i.isEven ? Role.pawn : Role.runner),
];

/// Přetahovaná at the table (specs/games/pretahovana.md): each seat taps in its own half, both at once; the rope
/// moves by the difference. In solo the guide taps at its level's rate.
class PretahovanaGame extends StatefulWidget {
  const PretahovanaGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(PretahovanaState state)? onState;

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  @override
  State<PretahovanaGame> createState() => _PretahovanaGameState();
}

class _PretahovanaGameState extends State<PretahovanaGame> with TickerProviderStateMixin, TableShell<PretahovanaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPretahovana get _g => _s.tuning.games.pretahovana;

  final _rules = PretahovanaRules();
  late PretahovanaState _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  final _time = Stopwatch()..start();
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x7E6A),
    tuning: _s.tuning.figures,
    teamOf: (f) => (f as int) ~/ 10,
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late Map<Seat, Prng> _ai;
  late Prng _rate;
  double? _aiNextMs;
  int _secondsShown = -1;

  /// The drawn rope, easing after the rules' rope; effort 0–1 per rules seat; when the game ended (s).
  double _shown = 0;
  final Map<Seat, double> _effort = {Seat.a: 0, Seat.b: 0};
  double? _endT;

  double get _now => _time.elapsedMicroseconds / 1e6;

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
      frame: _onFrame,
    );
    _start(first: true);
    _loadSkin();
  }

  /// Figures with art in the world pack (L1/L2, 7.1); the rest stay L0.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final team in [0, 1]) {
      for (final role in teamRoles(_g.teamSize).toSet()) {
        final sheet = await skin.figure(team, role);
        if (sheet != null) _figurePainter.sheets[(team, role)] = sheet;
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init(pretahovanaConfig(_g, pull: _pull()), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _rate = Prng(roundSeed ^ 0x3A7E);
    _aiNextMs = null;
    _secondsShown = -1;
    _shown = 0;
    _effort.updateAll((_, _) => 0);
    _endT = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): the clock stands, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['pretahovana']!, PretahovanaTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      _shown = _st.rope.toDouble();
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fair play (8.4): the helped seat pulls with `handicap_pull[e]` per counted tap, the other with `pull`.
  List<int> _pull() => [
    for (final rules in Seat.values)
      handicapEdge(phys(rules)) > 0 ? _g.handicapPull[handicapEdge(phys(rules))] : _g.pull[rules == Seat.a ? 0 : 1],
  ];

  TutorialRun<PretahovanaState, PretahovanaAction>? _tut;
  bool _tutorialSeen = false;

  /// The tutorial step the player already fulfilled (a second tap waits for the next step).
  int _tutorialMet = -1;

  /// Plays the guide's demo tap of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      final by = Seat.fromId(tut.step.demo['by'] as String);
      tut.playDemo();
      _tutorialShow(tut, by);
    });
  }

  /// Shows a tutorial pull of [by]: the rope eases there and the team strains.
  void _tutorialShow(TutorialRun<PretahovanaState, PretahovanaAction> tut, Seat by) {
    _effort[by] = 1;
    setState(() => _st = tut.state);
    widget.onState?.call(_st);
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

  /// A tap of the player during the tutorial: in seat A's half it pulls; the other half changes nothing (8.1).
  void _tutorialTap(Seat p) {
    final tut = _tut!;
    if (p != Seat.a || !tut.waitsForPlayer || _tutorialMet == tut.index) return;
    if (!tut.tryMove(const PretahovanaAction.tap(Seat.a))) return;
    _tutorialMet = tut.index;
    _tutorialShow(tut, Seat.a);
    Future.delayed(const Duration(milliseconds: 900), () {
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

  void _onFrame() {
    _shown += (_st.rope - _shown) * _g.ropeEase;
    for (final s in Seat.values) {
      _effort[s] = _effort[s]! * (1 - _g.ropeEase * 0.5);
    }
    _frame.value++;
  }

  void _apply(PretahovanaAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    for (final s in Seat.values) {
      final pulled = _st.pullsOf(s) - prev.pullsOf(s);
      if (pulled > 0) _effort[s] = math.max(_effort[s]!, pulled / (_g.cap * _st.config.pullOf(s)));
    }
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    if (events.isNotEmpty) _react(events);
    if (_st.over && _endT == null) _endT = _now;
    final secs = (_st.ticksLeft + _g.tickHz - 1) ~/ _g.tickHz;
    if (secs != _secondsShown || _st.over || events.isNotEmpty || prev.pullsA + prev.pullsB == 0) {
      _secondsShown = secs;
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  /// The director casts the teams (7.3): the event's seat is the actor's team, the other one the victim's.
  void _react(List<GameEvent> events) {
    final n = _g.teamSize;
    List<Object> team(Seat s) => [for (var i = 0; i < n; i++) (s == Seat.a ? 0 : 10) + i];
    final d = _director.react(events, _now, (e) {
      final seat = e.seat ?? Seat.a;
      return {'actor': team(seat).take(1).toList(), 'team_of_actor': team(seat), 'team_of_victim': team(seat.other)};
    });
    _cues.apply(d, _now);
    for (final sfx in d.sfx) {
      _s.sound.play(sfx);
    }
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const PretahovanaAction.timeout());
        break;
      }
      _apply(const PretahovanaAction.tick(1));
      _guide();
    }
  }

  /// Solo: the guide taps at its level's rate with jitter (spec "AI").
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    final nowMs = _st.tick * 1000 / _g.tickHz;
    _aiNextMs ??= nowMs + _interval();
    while (!_st.over && nowMs >= _aiNextMs!) {
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
      _aiNextMs = _aiNextMs! + _interval();
    }
  }

  double _interval() {
    final j = _g.aiJitterPct;
    return 1000 / _g.aiTapsPerS[_s.aiLevel - 1] * (100 + _rate.nextInt(2 * j + 1) - j) / 100;
  }

  void _onTable(SeatPointer p) {
    if (p.phase != PointerPhase.down || !playing || _st.over || isGuide(p.seat)) return;
    if (_tut != null) return _tutorialTap(p.seat);
    _apply(PretahovanaAction.tap(rulesOf(p.seat)));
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
            apronMin: tableTuning.apronMinDp,
            square: false,
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final field = RopeField(layout.table.size, lineShare: _g.lineShare, figureShare: _g.figureShare);
          return shellStack(
            layout: layout,
            table: ClipRect(
              child: AnimatedBuilder(
                animation: _frame,
                builder: (context, _) => CustomPaint(
                  size: field.size,
                  painter: RopePainter(
                    field: field,
                    shift: _shift(field),
                    figures: _figures(field),
                    painter: _figurePainter,
                    timeS: _now,
                  ),
                ),
              ),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () =>
                  playing ? HalfTouch((local) => field.isBottom(local) ? Seat.a : Seat.b) : const TurnTouch(null),
              onTable: _onTable,
            ),
          );
        },
      ),
    );
  }

  /// The ribbon's offset in px: rules seat A pulls towards its physical edge.
  double _shift(RopeField f) => _shown / _st.config.goal * f.line * (phys(Seat.a) == Seat.a ? 1 : -1);

  List<FigureInstance> _figures(RopeField f) {
    final now = _now;
    final shift = _shift(f);
    final winner = _st.over ? _rules.result(_st)!.winner : null;
    final out = <FigureInstance>[];
    for (final seat in Seat.values) {
      final p = phys(seat);
      final team = seat == Seat.a ? 0 : 1;
      final roles = teamRoles(_g.teamSize);
      for (var i = 0; i < roles.length; i++) {
        final id = team * 10 + i;
        final cue = _cues.at(id, now);
        var wobble = _g.strain * _effort[seat]! * math.sin(now * 18 + i * 1.7);
        if (_endT != null && winner == seat.other) {
          // The losing team falls over towards the centre.
          wobble = (i.isEven ? 1 : -1) * 1.3 * ((now - _endT!) / 0.4).clamp(0.0, 1.0);
        }
        out.add(
          FigureInstance(
            team: team,
            role: roles[i],
            feet: f.feet(p == Seat.a, i, shift),
            facing: SeatTransform.angleFor(p),
            phase: i / roles.length + team * 0.5,
            wobble: wobble,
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
    final fresh = _st.pullsA + _st.pullsB + _st.tapsA + _st.tapsB == 0 && !isGuide(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.pullsOf(seat)}',
        toMove: playing,
        guide: isGuide(p),
        notice: phase != TablePhase.play
            ? null
            : fresh
            ? tr(locale, MessageKey.pretahovanaPull)
            : _rules.near(_st, seat)
            ? tr(locale, MessageKey.pretahovanaNear)
            : tr(locale, MessageKey.pretahovanaTime, {'s': math.max(0, _secondsShown)}),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
