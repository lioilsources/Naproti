import 'dart:async';
import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'tutorial.dart';

part 'court.dart';

/// Trefa at the table (specs/games/trefa.md): a target in the middle, each seat picks dice at its edge and rolls.
class TrefaGame extends StatefulWidget {
  const TrefaGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  /// The world's art; without it the dice are L0.
  final Skin? skin;
  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(TrefaState state)? onState;

  @override
  State<TrefaGame> createState() => _TrefaGameState();
}

/// The die type of a die with [sides] sides.
DieType dieTypeOf(int sides) => DieType.values.firstWhere((t) => t != DieType.color && t.faces == sides);

class _TrefaGameState extends State<TrefaGame> with TickerProviderStateMixin, TableShell<TrefaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesTrefa get _g => _s.tuning.games.trefa;

  final _rules = TrefaRules();
  late TrefaState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  final Map<DieType, SpriteSheet?> _sheets = {};
  final Map<String, TextPainter> _numbers = {};
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  final List<Timer> _timers = [];

  /// Dice each physical seat has picked for its next roll (sides, ascending).
  final Map<Seat, List<int>> _picked = {Seat.a: [], Seat.b: []};

  /// The physical seat whose dice tumble now.
  ({Seat seat, double t0})? _roll;

  /// The finished round kept on the table for `round_pause_ms`.
  TrefaRound? _reveal;
  ({Seat seat, String text})? _hint;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    for (final sides in _g.pool) {
      final sheet = await skin.die('d$sides');
      if (mounted) setState(() => _sheets[dieTypeOf(sides)] = sheet);
    }
  }

  Map<String, Object?> get _config => {
    'goal': _g.goal,
    'maxDice': _g.maxDice,
    'targetMin': _g.targetMin,
    'targetMax': _g.targetMax,
    'pool': _g.pool,
    'maxRounds': _g.maxRounds,
    'aiErrorPct': _g.aiErrorPct,
    'aiAwareLevel': _g.aiAwareLevel,
    // Fair play (8.4): the helped seat throws extra_rolls[edge] times more, the nearest throw counts.
    'extraRolls': [for (final r in Seat.values) _s.tuning.handicap.dice.extraRolls[handicapEdge(phys(r))]],
  };

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _cancelTimers();
    resetShell(first: first);
    _st = _rules.init(_config, roundSeed);
    _roll = null;
    _reveal = null;
    _hint = null;
    for (final p in Seat.values) {
      _picked[p] = [];
    }
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['trefa']!, TrefaTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<TrefaState, TrefaAction>? _tut;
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
      _reveal = null;
      for (final p in Seat.values) {
        _picked[p] = [];
      }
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
  bool get _busy => _roll != null || _reveal != null;
  int get _shownTarget => _reveal?.target ?? _st.target;

  @override
  void afterMove() {
    if (!mounted || _tut != null) return;
    if (finishIfOver(_st.over)) return;
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  /// Applies [a]; [to] is the state the tutorial already computed (8.1), shown the same way.
  void _apply(TrefaAction a, {TrefaState? to}) {
    final prev = _st;
    _st = to ?? _rules.apply(prev, a);
    widget.onState?.call(_st);
    if (to == null) shellEvents(_rules.events(prev, a, _st));
    final owner = phys(a.by);
    final ended = _st.round != prev.round;
    final now = _frame.value;
    setState(() {
      _hint = null;
      _picked[owner] = [];
      _roll = (seat: owner, t0: now);
      if (ended) _reveal = _st.last;
    });
    _s.sound.play('roll');
    final exact = _rules.events(prev, a, _st).any((e) => e.type == GameEventType.matched);
    final rollMs = _s.tuning.dice.rollMs;
    _timers.add(
      Timer(Duration(milliseconds: rollMs), () {
        if (!mounted) return;
        setState(() => _roll = null);
        if (exact) _s.sound.play('place');
      }),
    );
    _timers.add(
      Timer(Duration(milliseconds: rollMs + (ended ? _g.roundPauseMs : 60)), () {
        if (!mounted) return;
        setState(() => _reveal = null);
        afterMove();
      }),
    );
  }

  void _onTable(SeatPointer p, TrefaCourt court, TableProjection pr) {
    if (p.phase != PointerPhase.down || _busy || p.seat != _physToMove) return;
    final picked = _picked[p.seat]!;
    final i = court.poolHit(p.seat, p.local, pr);
    if (i >= 0) {
      final sides = court.pool[i];
      if (!picked.contains(sides) && picked.length >= _g.maxDice) return;
      setState(() {
        _picked[p.seat] = picked.contains(sides) ? (picked.toList()..remove(sides)) : ([...picked, sides]..sort());
      });
      return;
    }
    if (picked.isNotEmpty && court.trayHit(p.seat, p.local, pr)) {
      final a = TrefaAction(rulesOf(p.seat), picked);
      final tut = _tut;
      if (tut == null) {
        _apply(a);
      } else if (tut.tryMove(a)) {
        _apply(a, to: tut.state);
        Future.delayed(Duration(milliseconds: _s.tuning.dice.rollMs + 900), _tutorialNext);
      } else {
        // A wrong try changes nothing (8.1): the dice go back to the row.
        setState(() => _picked[p.seat] = []);
      }
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final rolled = Seat.values.where(_st.rolled).length;
    final prng = seatAiPrng(_s.seed ^ (_st.round * 2 + rolled), seat);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, prng);
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() {
      _picked[p] = [...a.dice];
      _hint = (seat: p, text: tr(locale, key));
    });
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  /// Every die on the table now: both pools at the edges and the dice in the trays (spec "Naproti").
  List<_DieLook> _diceLooks(TrefaCourt c) {
    final out = <_DieLook>[];
    for (final p in Seat.values) {
      // Numbered dice turn to their thrower; d6 has pips and never turns (4.2).
      final turn = _s.mode == SeatMode.naproti && p == Seat.b ? math.pi : 0.0;
      double angleOf(DieType t) => t == DieType.d6 ? 0 : turn;
      final picking = _physToMove == p && playing && !_busy;
      for (var i = 0; i < c.pool.length; i++) {
        final sides = c.pool[i];
        final t = dieTypeOf(sides);
        final held = picking && _picked[p]!.contains(sides);
        out.add((at: c.poolAt(p, i), type: t, face: sides, angle: angleOf(t), lift: 0, held: held, side: c.die));
      }
      final rs = rulesOf(p);
      final rev = _reveal;
      final List<int> sides, faces;
      if (rev != null) {
        (sides, faces) = (rev.dice[rs.index], rev.faces[rs.index]);
      } else if (_st.rolled(rs)) {
        (sides, faces) = (_st.dice[rs.index], _st.faces[rs.index]);
      } else {
        (sides, faces) = (picking ? _picked[p]! : const <int>[], picking ? _picked[p]! : const <int>[]);
      }
      final roll = _roll;
      for (var i = 0; i < sides.length; i++) {
        final t = dieTypeOf(sides[i]);
        var look = (face: faces[i], angle: angleOf(t), lift: 0.0);
        if (roll != null && roll.seat == p) {
          final f = rollFrame(t, faces[i], (_frame.value - roll.t0) * 1000 / _s.tuning.dice.rollMs, seed: i + 1);
          look = (face: f.face, angle: look.angle + f.angle, lift: f.lift);
        }
        out.add((
          at: c.trayAt(p, i, sides.length),
          type: t,
          face: look.face,
          angle: look.angle,
          lift: look.lift,
          held: false,
          side: c.die * 1.15,
        ));
      }
    }
    return out;
  }

  TextPainter _number(int n, double size) => _numbers.putIfAbsent(
    '$n@${size.round()}',
    () => TextPainter(
      text: TextSpan(
        text: '$n',
        style: TextStyle(color: const Color(Tokens.colorTrefaInk), fontSize: size, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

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
            aspect: _g.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          final court = TrefaCourt(size, _g.pool);
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  court.die,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.75,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _TrefaPainter(this, court, _projection(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, court, _projection(size)),
            ),
          );
        },
      ),
    );
  }

  TableProjection _projection(Size size) => TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera);

  /// The apron line of physical seat [p]: the target, the sums and the round's outcome, each its own copy.
  String? _notice(Seat p, bool toMove) {
    if (_hint != null && _hint!.seat == p) return _hint!.text;
    if (phase != TablePhase.play) return null;
    final rs = rulesOf(p), ro = rs.other;
    final rev = _reveal;
    int sum(List<int> f) => f.fold(0, (x, y) => x + y);
    if (rev != null) {
      final args = {'mine': sum(rev.faces[rs.index]), 'theirs': sum(rev.faces[ro.index])};
      final key = switch (rev.points[rs.index]) {
        2 => MessageKey.trefaExact,
        1 => MessageKey.trefaCloser,
        _ => rev.points[ro.index] == 0 ? MessageKey.trefaTie : MessageKey.trefaLost,
      };
      return tr(locale, key, args);
    }
    final target = _st.target;
    if (_st.rolled(rs)) return tr(locale, MessageKey.trefaMine, {'target': target, 'mine': _st.sumOf(rs)});
    if (!toMove) return tr(locale, MessageKey.trefaTarget, {'target': target});
    if (_st.rolled(ro)) return tr(locale, MessageKey.trefaBeat, {'target': target, 'theirs': _st.sumOf(ro)});
    final key = _picked[p]!.isEmpty ? MessageKey.trefaPick : MessageKey.trefaRoll;
    return tr(locale, key, {'target': target});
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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.score[rulesSeat.index]}',
        toMove: toMove,
        notice: _notice(p, toMove),
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
