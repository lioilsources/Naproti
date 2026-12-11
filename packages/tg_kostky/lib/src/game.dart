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
import 'table_rules.dart';
import 'tutorial.dart';

part 'court.dart';

/// Kostkový poker at the table (specs/games/kostky.md v2): the tray and the score sheet turn to the seat to move.
class KostkyGame extends StatefulWidget {
  const KostkyGame({super.key, required this.setup, required this.onExit, this.skin, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;
  final void Function(KostkyV2State state)? onState;

  @override
  State<KostkyGame> createState() => _KostkyGameState();
}

class _KostkyGameState extends State<KostkyGame> with TickerProviderStateMixin, TableShell<KostkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  String get _loc => locale;

  final _rules = KostkyTable();
  late KostkyV2State _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  final Map<String, TextPainter> _text = {};
  SpriteSheet? _d6;

  ({KostkyV2Action action, String text, Seat seat})? _hint;
  Timer? _hintTimer, _rollTimer;
  List<bool> _held = List.filled(5, false);
  ({List<int> rolled, double t0})? _roll;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  TutorialRun<KostkyV2State, KostkyV2Action>? _tut;
  bool _tutorialSeen = false;

  @override
  void initState() {
    super.initState();
    initShell();
    _court = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _t.rotateCourtMs),
    );
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    widget.skin?.die('d6').then((s) => mounted ? setState(() => _d6 = s) : null);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // Fér hra (8.4 dice): the helped seat rolls more often per turn; the adapter takes it per rules seat.
    final extra = _s.tuning.handicap.dice.extraRolls;
    _st = _rules.start(
      KostkyConfig.fromTuning(_s.tuning.games.kostky),
      roundSeed,
      extraRolls: [for (final seat in Seat.values) extra[handicapEdge(phys(seat))]],
    );
    _hint = null;
    _roll = null;
    _rollTimer?.cancel();
    _held = List.filled(5, false);
    _court.value = _courtFor(phys(Seat.a));
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['kostky']!, KostkyTutorial(_rules), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      _court.value = 0;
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
      _show(prev, a, tut.state, then: () {});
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
      _held = List.filled(5, false);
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
  void _act(KostkyV2Action a) {
    final tut = _tut;
    if (tut == null) {
      _apply(a);
      return;
    }
    final prev = tut.state;
    if (!tut.tryMove(a)) return;
    _show(
      prev,
      a,
      tut.state,
      then: () =>
          Future.delayed(const Duration(milliseconds: 600), () => mounted && _tut == tut ? _tutorialNext() : null),
    );
  }

  int get _maxRolls => _rules.maxRolls(_st.turn);

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _rollTimer?.cancel();
    _ticker.dispose();
    _court.dispose();
    _frame.dispose();
    for (final t in _text.values) {
      t.dispose();
    }
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// The court turns to the seat to move only when two people sit face to face (4.5: solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _roll != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _s.tuning.games.kostky.timeCapS) {
      _apply(const KostkyV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      final a = _rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!);
      if (a.isRoll && _st.rolls > 0) setState(() => _held = [for (var i = 0; i < 5; i++) a.keep.contains(i)]);
      _apply(a);
    }, also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})]);
  }

  void _apply(KostkyV2Action a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    _show(prev, a, next, then: afterMove);
    shellEvents(_rules.events(prev, a, next));
  }

  /// Puts [next] on the table: a roll tumbles for `dice.roll_ms`, then [then] runs.
  void _show(KostkyV2State prev, KostkyV2Action a, KostkyV2State next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    if (a.isRoll) {
      final rolled = [
        for (var i = 0; i < 5; i++)
          if (prev.rolls == 0 || !a.keep.contains(i)) i,
      ];
      setState(() => _roll = (rolled: rolled, t0: _frame.value));
      _s.sound.play('roll');
      _rollTimer = Timer(Duration(milliseconds: _s.tuning.dice.rollMs), () {
        if (!mounted) return;
        setState(() => _roll = null);
        then();
      });
      return;
    }
    if (a.isScore) _s.sound.play('place');
    setState(() => _held = List.filled(5, false));
    then();
  }

  void _rollNow(Seat p) {
    if (_physToMove != p || _busy || _st.rolls >= _maxRolls || !playing) return;
    if (_tut != null && (p != Seat.a || !_tut!.waitsForPlayer)) return;
    final keep = _st.rolls == 0
        ? const <int>[]
        : [
            for (var i = 0; i < 5; i++)
              if (_held[i]) i,
          ];
    if (keep.length == 5) return;
    _act(KostkyV2Action.roll(_st.turn, keep));
  }

  void _onTable(SeatPointer p, _Court court) {
    if (p.phase != PointerPhase.down) return;
    final hit = court.hit(p.local);
    if (hit == null) return;
    if (_tut != null && (p.seat != Seat.a || !_tut!.waitsForPlayer)) return;
    if (hit.die >= 0 && _st.rolls > 0 && _st.rolls < _maxRolls) {
      setState(() => _held[hit.die] = !_held[hit.die]);
    } else if (hit.cat >= 0 && _st.rolls > 0 && _st.table(_st.turn)[hit.cat] < 0) {
      _act(KostkyV2Action.score(_st.turn, hit.cat));
    }
  }

  void _askHint(Seat p) {
    if (_busy || _tut != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(
      _st,
      seat,
      _s.tuning.ai.hintLevel,
      seatAiPrng(_s.seed ^ (_st.round * 4 + _st.rolls), seat),
    );
    _hintTimer?.cancel();
    setState(() {
      _hint = (action: a, text: tr(_loc, hintKey(_rules.explain(_st, a))), seat: p);
      guideSpeak(hintKey(_rules.explain(_st, a)));
      if (a.isRoll && _st.rolls > 0) _held = [for (var i = 0; i < 5; i++) a.keep.contains(i)];
    });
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
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 18,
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
    angle: _court.value * math.pi,
    trayShare: _s.tuning.dice.trayShare,
  );

  Widget _table(Size size) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame, _court]),
    builder: (context, _) => CustomPaint(size: size, painter: _CourtPainter(this, _courtOf(size))),
  );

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
          onNext: !tut.waitsForPlayer && _roll == null ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final notice = _hint != null && _hint!.seat == p ? _hint!.text : (toMove ? tr(_loc, MessageKey.yourTurn) : null);
    final canRoll = toMove && !_busy && _st.rolls < _maxRolls && !isGuide(p) && !_held.every((h) => h && _st.rolls > 0);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${tableTotal(_st.table(rulesSeat), _rules.config)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: toMove && !isGuide(p)
            ? _RollButton(
                left: _maxRolls - _st.rolls,
                size: _t.buttonDp,
                onTap: canRoll ? () => _rollNow(p) : null,
                label: tr(_loc, MessageKey.kostkyRoll, {'n': _maxRolls - _st.rolls}),
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }

  TextPainter _label(String s, double size, int color, {bool bold = false}) {
    final key = '$s|${size.toStringAsFixed(1)}|$color|$bold';
    return _text.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(color: Color(color), fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      ),
    );
  }
}
