import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'card_face.dart';
import 'pack_paint.dart';
import 'rules.dart';
import 'tutorial.dart';

part 'table_view.dart';

/// Přebíjená at the table (specs/games/prebijena.md): both seats flip their top card by tapping their half of the
/// level table, the higher takes the battle, equal values start a war. In solo the guide flips after a short delay.
class PrebijenaGame extends StatefulWidget {
  const PrebijenaGame({super.key, required this.setup, required this.onExit, this.ranks, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table cloth and rim, the teams' kings by the piles); null draws everything by code (L0).
  final Skin? skin;

  /// Card values per suit; default `ranks` from tuning (junior `ranks_junior`).
  final int? ranks;

  /// Called after every state change (tests and the Gallery).
  final void Function(PrebijenaState state)? onState;

  @override
  State<PrebijenaGame> createState() => _PrebijenaGameState();
}

class _PrebijenaGameState extends State<PrebijenaGame> with TickerProviderStateMixin, TableShell<PrebijenaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPrebijena get _g => _s.tuning.games.prebijena;

  final _rules = PrebijenaRules();
  late PrebijenaState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _faces = NumberCardPainter();
  final _backs = TilePainter();
  final _figures = FigurePainter(FigureSprites.l0());
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x7E57),
    tuning: _s.tuning.figures,
    teamOf: (f) => f == Seat.a ? 0 : 1,
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);

  /// The newest cards of a seat slide from its pile: cards from index [from] of its battle, since [t0].
  final Map<Seat, ({int from, double t0})> _slide = {};

  /// A decided battle stays in the middle, then slides to the winner's pile (spec: Naproti).
  ({Map<Seat, Flips> battle, Seat winner, double t0})? _shown;
  Timer? _showTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      if (_tut == null && playing && !_st.over && clock.elapsed.inSeconds >= _g.timeCapS) _apply(const PrebijenaAction.timeout());
    })..start();
    _start(first: true);
    _loadSkin();
  }

  PrebijenaArt _art = PrebijenaArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  PrebijenaArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadPrebijenaArt(skin);
    _figures.sheets.addAll(art.kings);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({'ranks': widget.ranks ?? _g.ranks, 'suits': _g.suits, 'warHidden': _g.warHidden}, roundSeed);
    resetShell(first: first);
    _showTimer?.cancel();
    _shown = null;
    _slide.clear();
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): fixed piles over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['prebijena']!, PrebijenaTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PrebijenaState, PrebijenaAction>? _tut;
  bool _tutorialSeen = false;

  /// A demo is about to play, or the player's flip is done: taps wait for the next step.
  bool _tutBusy = false;

  /// Plays the guide's demo flip of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    _tutBusy = true;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      _tutBusy = false;
      final prev = tut.state;
      final a = tut.playDemo();
      _present(prev, a, tut.state, _rules.events(prev, a, tut.state));
      widget.onState?.call(_st);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    _tutBusy = false;
    setState(() {
      tut.next();
      if (!tut.done && tut.step.setup.isNotEmpty) {
        _showTimer?.cancel();
        _shown = null;
        _slide.clear();
      }
      if (!tut.done) _st = tut.state;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  void _tutorialTap() {
    final tut = _tut!;
    if (!tut.waitsForPlayer || _tutBusy || _busy) return;
    final prev = tut.state;
    const a = PrebijenaAction(Seat.a);
    if (!tut.tryMove(a)) return; // a wrong try changes nothing (8.1)
    _tutBusy = true;
    _present(prev, a, tut.state, _rules.events(prev, a, tut.state));
    widget.onState?.call(_st);
    final wait = tut.state.battles > prev.battles ? _g.flipMs + _g.revealMs + _g.collectMs : _g.flipMs;
    Future.delayed(Duration(milliseconds: wait + 600), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  @override
  void dispose() {
    disposeShell();
    _showTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool get _busy => _shown != null;

  /// A tutorial step with `highlight: legal` that waits for seat A: its pile glows.
  bool get _glowA {
    final tut = _tut;
    return tut != null && tut.waitsForPlayer && !_tutBusy && tut.step.highlight == 'legal' && _st.mayFlip(Seat.a);
  }

  @override
  void afterMove() {
    if (!mounted || _tut != null || _busy || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
    if (_s.mode != SeatMode.solo || !playing) return;
    final guide = rulesOf(Seat.b);
    // The guide waits for the child: it flips only after the child flipped in this round (spec: AI).
    bool ready() => _st.mayFlip(guide) && _st.table[guide]!.length < _st.table[guide.other]!.length;
    if (!ready()) return;
    guideTimer?.cancel();
    guideTimer = Timer(Duration(milliseconds: _g.aiFlipMs), () {
      if (!mounted || !playing || _busy || !ready()) return;
      _apply(_rules.aiAction(_st, guide, _s.aiLevel, Prng(1)));
    });
  }

  int _shownCount(Seat s) => _st.table[s]!.fold(0, (n, f) => n + f.length);

  void _apply(PrebijenaAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    _present(prev, a, next, events);
    widget.onState?.call(_st);
    afterMove();
  }

  /// Shows one flip on the table: the card slides from its pile, a decided battle stays, figures react.
  void _present(PrebijenaState prev, PrebijenaAction a, PrebijenaState next, List<GameEvent> events) {
    final now = _frame.value;
    setState(() {
      if (a.by != null) _slide[a.by!] = (from: _shownCount(a.by!), t0: now);
      _st = next;
      if (next.battles > prev.battles) {
        _shown = (battle: next.last, winner: next.lastWinner!, t0: now);
        _showTimer?.cancel();
        _showTimer = Timer(Duration(milliseconds: _g.flipMs + _g.revealMs + _g.collectMs), _endShow);
      }
      for (final e in events) {
        switch (e.type) {
          case GameEventType.moved:
            _s.sound.play('flip');
          case GameEventType.captured:
            _s.sound.play('capture');
          default:
        }
      }
      _cues.apply(
        _director.react(events, now, (e) {
          final w = e.seat;
          if (w == null) return const {};
          return {
            'actor': [w],
            'victim': [w.other],
            'team_of_actor': [w],
            'team_of_victim': [w.other],
          };
        }),
        now,
      );
    });
  }

  void _endShow() {
    if (!mounted || _shown == null) return;
    _showTimer?.cancel();
    setState(() {
      _shown = null;
      _slide.clear();
    });
    afterMove();
  }

  void _onTable(SeatPointer p) {
    if (p.phase != PointerPhase.down || !playing || isGuide(p.seat)) return;
    if (_tut != null) {
      if (p.seat == Seat.a) _tutorialTap();
      return;
    }
    if (_busy) {
      _endShow(); // a tap shortens the reveal (spec: Naproti)
      return;
    }
    final seat = rulesOf(p.seat);
    if (_st.mayFlip(seat)) _apply(PrebijenaAction(seat));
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
          final size = layout.table.size;
          seesaw.maxDeg = 0; // simultaneous: the table stays level (4.8)
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(size: size, painter: _TablePainter(this, _Geo(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () =>
                  playing ? HalfTouch((local) => local.dy >= size.height / 2 ? Seat.a : Seat.b) : const TurnTouch(null),
              onTable: _onTable,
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
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rs = rulesOf(p);
    final live = phase == TablePhase.play && !_st.over;
    final may = live && !_busy && _st.mayFlip(rs);
    String? notice;
    if (may) {
      notice = tr(locale, _st.atWar ? MessageKey.prebijenaWar : MessageKey.prebijenaTap);
    } else if (live && !_busy && _st.table[rs]!.length > _st.table[rs.other]!.length) {
      notice = tr(locale, MessageKey.prebijenaWait);
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rs == Seat.a ? 0 : 1,
        score: '${_st.cardsOf(rs)}',
        toMove: may,
        notice: isGuide(p) ? null : notice,
        guide: isGuide(p),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The world art Přebíjená uses (specs/pack.md slots); whatever is missing stays drawn by code.
class PrebijenaArt {
  ui.Image? table, edge;

  /// The teams' kings standing by their piles, keyed like `FigurePainter.sheets`.
  final Map<(int, Role), SpriteSheet> kings = {};

  /// How many pack images are in use.
  int get count => [table, edge].whereType<ui.Image>().length + kings.length;
}

/// Loads Přebíjená's art from [skin]; images are decoded once here, never per frame.
Future<PrebijenaArt> loadPrebijenaArt(Skin skin) async {
  final art = PrebijenaArt()
    ..table = await skin.image('board.table')
    ..edge = await skin.image('board.edge');
  for (final team in const [0, 1]) {
    final king = await skin.figure(team, Role.king);
    if (king != null) art.kings[(team, Role.king)] = king;
  }
  return art;
}
