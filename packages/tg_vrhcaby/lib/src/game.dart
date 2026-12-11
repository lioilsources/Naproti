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

import 'board.dart';
import 'rules.dart';
import 'tutorial.dart';

part 'painter.dart';

/// Vrhcáby at the table (specs/games/vrhcaby.md): the board across the table on the seesaw, checkers L0,
/// d6 dice from dice_kit. Roll by a tap on the table or the apron button, move by tapping a checker, then its target.
class VrhcabyGame extends StatefulWidget {
  const VrhcabyGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.skin,
    this.junior = false,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(VrhcabyState state)? onState;
  final Skin? skin;

  /// 8 checkers instead of 15.
  final bool junior;

  @override
  State<VrhcabyGame> createState() => _VrhcabyGameState();
}

class _VrhcabyGameState extends State<VrhcabyGame> with TickerProviderStateMixin, TableShell<VrhcabyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesVrhcaby get _g => _s.tuning.games.vrhcaby;

  final _rules = VrhcabyRules();
  late VrhcabyState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dicePainter = DicePainter();
  SpriteSheet? _d6;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  int _selected = -1;
  List<int> _last = const [];
  ({Pos before, Seat seat, int from, int to, double t0})? _anim;
  double? _roll;

  /// The physical seat that rolled without a move, while its notice shows.
  Seat? _noMove;
  ({VrhcabyAction action, String text, Seat seat})? _hint;
  Timer? _hintTimer, _timer;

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
    _st = _rules.init({
      'junior': widget.junior,
      'aiErrorPct': _g.aiErrorPct,
      'aiReplies': _g.aiReplies,
      'aiNodes': _g.aiNodes,
    }, roundSeed);
    resetShell(first: first);
    _timer?.cancel();
    _selected = -1;
    _last = const [];
    _anim = null;
    _roll = null;
    _noMove = null;
    _hint = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw, the dice already rolled.
      _tut = TutorialRun(tutorials['vrhcaby']!, VrhcabyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<VrhcabyState, VrhcabyAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _show(before, a, tut.state, then: () {});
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
      _selected = -1;
      _last = const [];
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

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _timer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _anim != null || _roll != null || _noMove != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const VrhcabyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(VrhcabyAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      _hint = null;
      _selected = -1;
      afterMove();
      return;
    }
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    _show(prev, a, next, events: events, then: afterMove);
  }

  /// Shows [a] from [prev] to [next]: the dice roll or a checker moves, then [then] (the game flow, or the tutorial).
  void _show(
    VrhcabyState prev,
    VrhcabyAction a,
    VrhcabyState next, {
    List<GameEvent>? events,
    required VoidCallback then,
  }) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    _selected = -1;
    if (a.roll) {
      _s.sound.play('roll');
      setState(() => _roll = _frame.value);
      _timer = Timer(Duration(milliseconds: _s.tuning.dice.rollMs), () {
        if (!mounted) return;
        setState(() => _roll = null);
        if (_st.turn == a.by || _st.over) {
          then();
          return;
        }
        // No legal move: tell the roller before the turn moves on.
        setState(() => _noMove = phys(a.by!));
        _timer = Timer(Duration(milliseconds: _g.passMs), () {
          if (!mounted) return;
          setState(() => _noMove = null);
          then();
        });
      });
      return;
    }
    final hit = (events ?? _rules.events(prev, a, next)).any((e) => e.type == GameEventType.captured);
    _s.sound.play(hit ? 'capture' : 'place');
    setState(() {
      _last = [a.from, a.to];
      _anim = (before: prev.pos, seat: a.by!, from: a.from, to: a.to, t0: _frame.value);
    });
    _timer = Timer(Duration(milliseconds: _g.moveMs + 40), () {
      if (!mounted) return;
      setState(() => _anim = null);
      then();
    });
  }

  bool get _human => playing && !_busy && _physToMove != null && !isGuide(_physToMove!);

  /// Legal steps of the current state, computed once per state (the painter asks every frame).
  List<VrhcabyAction> get _moves {
    if (!identical(_movesOf, _st)) {
      _movesOf = _st;
      _movesCache = _st.dice.isEmpty || _st.over ? const [] : _rules.legalActions(_st, _st.turn);
    }
    return _movesCache;
  }

  VrhcabyState? _movesOf;
  List<VrhcabyAction> _movesCache = const [];

  /// The selected source: the bar while the mover has checkers there.
  int get _from => _st.dice.isNotEmpty && _st.pos.bar(_st.turn) > 0 ? vrhcabyBar : _selected;

  Set<int> get _targets => {
    for (final a in _moves)
      if (a.from == _from) a.to,
  };

  List<int> get _highlights => _human ? _targets.toList() : const [];
  List<int> get _selectedCells {
    final h = _hint?.action;
    if (h != null && h.isMove) return [h.from, h.to];
    return _human && _from >= 0 ? [_from] : const [];
  }

  List<int> get _lastCells => _anim == null ? _last : const [];

  void _rollNow(Seat p) {
    if (_tut != null || _physToMove != p || !_human || _st.dice.isNotEmpty) return;
    _apply(VrhcabyAction.roll(_st.turn));
  }

  void _onTable(SeatPointer p, VrhcabyGeo geo) {
    if (p.phase != PointerPhase.down) return;
    if (_st.dice.isEmpty) {
      _rollNow(_physToMove!);
      return;
    }
    final code = geo.hit(p.local);
    if (code < 0) return;
    if (_targets.contains(code)) {
      final a = _moves.firstWhere((a) => a.from == _from && a.to == code);
      final tut = _tut;
      if (tut == null) {
        _apply(a);
      } else if (tut.tryMove(a)) {
        _show(
          _st,
          a,
          tut.state,
          then: () => _timer = Timer(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null),
        );
      } else {
        // A wrong try changes nothing (8.1).
        setState(() => _selected = -1);
      }
      return;
    }
    final own = _moves.any((a) => a.from == code);
    setState(() => _selected = own ? code : -1);
  }

  void _askHint(Seat p) {
    if (_busy || _st.dice.isEmpty || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.turns, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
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
            puppets: _s.mode == SeatMode.loutky,
          );
          final side = layout.table.width;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  Size.square(side),
                  side / 14,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.6,
                );
          return shellStack(
            layout: layout,
            table: _table(side),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _geo(side)),
            ),
          );
        },
      ),
    );
  }

  VrhcabyGeo _geo(double side) => VrhcabyGeo(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(size: Size.square(side), painter: _BoardPainter(this, _geo(side))),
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
    } else if (_noMove == p) {
      notice = tr(locale, MessageKey.vrhcabyNoMove);
    } else if (mine && !_busy) {
      notice = tr(locale, _st.dice.isEmpty ? MessageKey.yourTurn : MessageKey.vrhcabyPick);
    } else {
      notice = null;
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.pos.off(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: mine && _st.dice.isEmpty
            ? _RollButton(
                size: _t.buttonDp,
                label: tr(locale, MessageKey.vrhcabyRoll),
                onTap: _human ? () => _rollNow(p) : null,
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: mine && _st.dice.isNotEmpty ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The roll button in the apron of the seat to move: two dice.
class _RollButton extends StatelessWidget {
  const _RollButton({required this.size, required this.label, required this.onTap});

  final double size;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: SizedBox(
          width: size * 1.4,
          height: size,
          child: const CustomPaint(painter: _RollGlyph()),
        ),
      ),
    ),
  );
}

class _RollGlyph extends CustomPainter {
  const _RollGlyph();

  static final _dice = DicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height * 0.5;
    _dice.paint(canvas, Offset(size.width * 0.32, size.height * 0.55), s, DieType.d6, 5, angle: -0.25);
    _dice.paint(canvas, Offset(size.width * 0.68, size.height * 0.45), s, DieType.d6, 3, angle: 0.2);
  }

  @override
  bool shouldRepaint(_RollGlyph old) => false;
}
