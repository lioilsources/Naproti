import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board.dart';
import 'painter.dart';
import 'rules.dart';
import 'tutorial.dart';

/// Závod šneků at the table (specs/games/sneci.md): six lanes across the seesaw; first each seat picks two snails
/// by tapping their lanes, then each taps its own colour die and the rolled colour's snail crawls one field.
class SneciGame extends StatefulWidget {
  const SneciGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(SneciState state)? onState;

  /// The world's art (ground, rim, fields, the snails); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<SneciGame> createState() => _SneciGameState();
}

class _SneciGameState extends State<SneciGame> with TickerProviderStateMixin, TableShell<SneciGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesSneci get _g => _s.tuning.games.sneci;

  final _rules = SneciRules();
  late SneciState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  SneciBoard? _board;
  final List<Timer> _timers = [];

  ({Seat seat, int face, double t0})? _roll;
  ({int snail, int from, int to, double t0})? _crawl;
  ({int snail, double t0})? _wave;
  final Map<Seat, int> _shown = {};
  ({Seat seat, String text, int? snail})? _hint;
  Timer? _hintTimer;

  /// Games won per physical seat in this match.
  final Map<Seat, int> _wins = {Seat.a: 0, Seat.b: 0};

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  SneciArt? _art;

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages {
    final a = _art;
    if (a == null) return 0;
    return [a.table, a.edge, a.light, a.dark, a.snail?.still].whereType<ui.Image>().length;
  }

  /// The ground, rim and field shades and the world's racer for all six snails, decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final SneciArt art = (
      table: await skin.image('board.table'),
      edge: await skin.image('board.edge'),
      light: await skin.image('board.light'),
      dark: await skin.image('board.dark'),
      snail: await skin.figure(null, Role.racer),
    );
    if (!mounted) return;
    setState(() => _art = art);
  }

  Map<String, Object?> get _config => {
    'length': _g.length,
    'head': _g.head,
    // Fair play (8.4): the helped seat rolls a face of another snail again, extra_rolls[edge] times.
    'extraRolls': [for (final r in Seat.values) _s.tuning.handicap.dice.extraRolls[handicapEdge(phys(r))]],
  };

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _cancelTimers();
    resetShell(first: first);
    _st = _rules.init(_config, roundSeed);
    _roll = null;
    _crawl = null;
    _wave = null;
    _hint = null;
    _shown.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['sneci']!, SneciTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<SneciState, SneciAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step || _busy) return;
      final a = tut.playDemo();
      _apply(a, to: tut.state);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null || !mounted) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    _cancelTimers();
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
      _roll = null;
      _crawl = null;
      _wave = null;
      _shown.clear();
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// The player's move: in the tutorial only the expected one plays (8.1), otherwise any legal one.
  void _human(SneciAction a) {
    final tut = _tut;
    if (tut == null) {
      _apply(a);
    } else if (tut.tryMove(a)) {
      _apply(a, to: tut.state);
      Future.delayed(Duration(milliseconds: _s.tuning.dice.rollMs + _g.stepMs + 900), _tutorialNext);
    }
  }

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void dispose() {
    disposeShell();
    _cancelTimers();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _roll != null || _crawl != null || _wave != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null) return;
    if (finishIfOver(_st.over)) {
      final w = resignedWinner ?? (_st.winner == null ? null : phys(_st.winner!));
      if (w != null) _wins[w] = _wins[w]! + 1;
      return;
    }
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const SneciAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  Duration _ms(double s) => Duration(milliseconds: (s * 1000).round());

  /// Applies [a]; [to] is the state the tutorial already computed (8.1), shown the same way.
  void _apply(SneciAction a, {SneciState? to}) {
    final prev = _st;
    _st = to ?? _rules.apply(prev, a);
    widget.onState?.call(_st);
    if (to == null) shellEvents(_rules.events(prev, a, _st));
    _hint = null;
    final now = _frame.value;
    if (a.op == SneciOp.timeout) {
      afterMove();
      return;
    }
    if (a.op == SneciOp.pick) {
      _s.sound.play('place');
      setState(() => _wave = (snail: a.snail!, t0: now));
      _timers.add(
        Timer(_ms(_g.pickMs / 1000), () {
          if (!mounted) return;
          setState(() => _wave = null);
          afterMove();
        }),
      );
      return;
    }
    final m = SneciRules.stepOf(prev, _st)!;
    final owner = phys(a.by!);
    final rollS = _s.tuning.dice.rollMs / 1000;
    final crawlS = m.to == m.from ? 0.0 : _g.stepMs / 1000;
    setState(() {
      _roll = (seat: owner, face: _st.last, t0: now);
      if (crawlS > 0) _crawl = (snail: m.snail, from: m.from, to: m.to, t0: now + rollS);
    });
    _shown[owner] = _st.last;
    _s.sound.play('roll');
    _timers.add(Timer(_ms(rollS), () => mounted ? setState(() => _roll = null) : null));
    if (crawlS > 0) _timers.add(Timer(_ms(rollS), () => _s.sound.play('place')));
    _timers.add(
      Timer(_ms(rollS + crawlS + 0.06), () {
        if (!mounted) return;
        setState(() => _crawl = null);
        afterMove();
      }),
    );
  }

  void _onTable(SeatPointer p, TableProjection pr) {
    final board = _board;
    if (p.phase != PointerPhase.down || board == null || _busy || p.seat != _physToMove) return;
    final at = pr.toBoard(p.local);
    final seat = rulesOf(p.seat);
    if (_st.drafting) {
      final lane = board.laneAt(at);
      if (lane != null && _st.owner[lane] == null) _human(SneciAction.pick(seat, lane));
      return;
    }
    if ((at - board.die(p.seat)).distance <= board.dieSide) _human(SneciAction.roll(seat));
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    _hintTimer?.cancel();
    final drafting = _st.drafting;
    // The hint uses its own stream so it never shifts the guide's choices.
    final a = drafting ? _rules.aiAction(_st, rulesOf(p), 5, Prng(roundSeed ^ (_st.plies + 1) * 0x9E37)) : null;
    final key = drafting ? MessageKey.sneciHintPick : MessageKey.sneciHintRoll;
    setState(() => _hint = (seat: p, text: tr(locale, key), snail: a?.snail));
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
            puppets: _s.mode == SeatMode.loutky,
          );
          final side = layout.table.width;
          final board = _board?.side == side ? _board! : (_board = SneciBoard(side, _st.config.length));
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  Size.square(side),
                  board.cell,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.75,
                );
          return shellStack(
            layout: layout,
            table: _table(board),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _projection(side)),
            ),
          );
        },
      ),
    );
  }

  TableProjection _projection(double side) =>
      TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera);

  /// How physical seat [p]'s die looks now: tumbling while it rolls, else the last colour.
  SneciDieLook _dieLook(Seat p) {
    final roll = _roll;
    final ready = playing && !_busy && !_st.drafting && _physToMove == p && !isGuide(p) && !seesaw.swinging;
    if (roll != null && roll.seat == p) {
      final t = (_frame.value - roll.t0) / (_s.tuning.dice.rollMs / 1000);
      final f = rollFrame(DieType.color, roll.face, t, seed: _st.plies);
      return (face: f.face, angle: f.angle, lift: f.lift, ready: false);
    }
    return (face: _shown[p] ?? (p == Seat.a ? 1 : 4), angle: 0, lift: 0, ready: ready);
  }

  SneciSnailLook _snailLook(int i) {
    final now = _frame.value;
    final c = _crawl;
    if (c != null && c.snail == i) {
      final k = ((now - c.t0) / (_g.stepMs / 1000)).clamp(0.0, 1.0);
      return (pos: c.from + (c.to - c.from) * _ease(k), bounce: 0);
    }
    final w = _wave;
    if (w != null && w.snail == i) {
      final k = ((now - w.t0) / (_g.pickMs / 1000)).clamp(0.0, 1.0);
      return (pos: _st.pos[i].toDouble(), bounce: (k * 2) % 1);
    }
    // The winner keeps hopping on the finish.
    final won = _st.over && _st.pos[i] == _st.config.length && _st.owner[i] == _st.winner && _st.winner != null;
    return (pos: _st.pos[i].toDouble(), bounce: won ? (now * 1.6) % 1 : 0);
  }

  Widget _table(SneciBoard board) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(
      size: Size.square(board.side),
      painter: SneciTablePainter(
        board: board,
        projection: _projection(board.side),
        thickness: _t.tilt.thickness,
        snails: [for (var i = 0; i < sneciSnails; i++) _snailLook(i)],
        ownerTeam: [for (final o in _st.owner) o?.index],
        dice: {for (final p in Seat.values) p: _dieLook(p)},
        highlight: _hint?.snail,
        art: _art,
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
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : (toMove ? tr(locale, _st.drafting ? MessageKey.sneciPick : MessageKey.sneciRoll) : null);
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
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// A snail crawls slowly off and slowly in.
double _ease(double k) => 0.5 - math.cos(math.pi * k) / 2;
