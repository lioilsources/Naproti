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

/// Desetitisíc at the table (specs/games/desetitisic.md v2): the tray, the kept dice and the score board turn to
/// the seat to move; roll and bank sit in its apron.
class DesetitisicGame extends StatefulWidget {
  const DesetitisicGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.skin,
    this.onState,
    this.junior = false,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;
  final void Function(DesetitisicV2State state)? onState;

  /// Junior variant: play to `target_junior` (spec "Config").
  final bool junior;

  @override
  State<DesetitisicGame> createState() => _DesetitisicGameState();
}

class _DesetitisicGameState extends State<DesetitisicGame> with TickerProviderStateMixin, TableShell<DesetitisicGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesDesetitisic get _g => _s.tuning.games.desetitisic;
  String get _loc => locale;

  final _rules = DesetitisicTable();
  late DesetitisicV2State _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _dice = DicePainter();
  final Map<String, TextPainter> _text = {};
  SpriteSheet? _d6;

  ({DesetitisicV2Action action, String text, Seat seat})? _hint;
  Timer? _hintTimer, _rollTimer;

  /// Dice of the current roll the mover picked (human) — indices into `roll`.
  Set<int> _sel = {};

  /// Dice of the current roll already kept (they left the tray for the kept row).
  Set<int> _out = {};

  /// Values kept earlier in this turn since the last roll with all six dice (UI only).
  final List<int> _kept = [];

  /// The roll in flight: the values it lands on; [bust] keeps them on the table for `bust_ms`.
  ({List<int> values, double t0, bool bust, Seat seat})? _roll;

  /// The bust in flight was rescued by a spare roll (fair play): nothing is lost.
  bool _again = false;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  @override
  void initState() {
    super.initState();
    initShell();
    // The aprons read _busy: rebuild them once the court has turned, or the roll button stays dimmed.
    _court = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _t.rotateCourtMs),
    )..addStatusListener((s) => s.isAnimating || !mounted ? null : setState(() {}));
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    widget.skin?.die('d6').then((s) => mounted ? setState(() => _d6 = s) : null);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // Fair play (8.4): the helped seat may roll a bust again, extra_rolls[edge] times per turn (rules seat order).
    final extra = _s.tuning.handicap.dice.extraRolls;
    _st = _rules.start(
      desetitisicConfig(_g, junior: widget.junior),
      roundSeed,
      extraRolls: [for (final r in Seat.values) extra[handicapEdge(phys(r))]],
    );
    _rollTimer?.cancel();
    _hint = null;
    _roll = null;
    _sel = {};
    _out = {};
    _kept.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['desetitisic']!, DesetitisicTutorial(_rules), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    _court.value = _courtFor(phys(Seat.a));
    widget.onState?.call(_st);
  }

  TutorialRun<DesetitisicV2State, DesetitisicV2Action>? _tut;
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

  /// The player's try in the tutorial: the expected move plays, anything else changes nothing (8.1).
  void _tutorialTry(DesetitisicV2Action a) {
    final tut = _tut!;
    if (!tut.tryMove(a)) {
      setState(() => _sel = {});
      return;
    }
    _apply(a, to: tut.state);
    final ms = _s.tuning.dice.rollMs + (a.isRoll ? _g.bustMs : 0) + 600;
    Future.delayed(Duration(milliseconds: ms), _tutorialNext);
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null || !mounted) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
      _sel = {};
      _out = {};
      _kept.clear();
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

  /// The dice shown in the tray: a roll in flight (also a bust), else the current roll.
  List<int> get _tray => _roll?.values ?? (_st.phase == 'keep' || _st.phase == 'decide' ? _st.roll : const []);

  /// Value of the picked dice, null when they do not all score.
  int? get _selValue => _sel.isEmpty ? null : scoreSelection([for (final i in _sel) _st.roll[i]]);

  @override
  void afterMove() {
    if (!mounted || _tut != null || _roll != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const DesetitisicV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      _apply(_rules.aiAction(_st, rulesOf(mover), _s.aiLevel, _ai[rulesOf(mover)]!));
    }, also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})]);
  }

  /// Applies [a]; [then] continues the game (false when a keep is followed at once by the human's roll or bank).
  /// [to] is the state the tutorial already computed (8.1); the table shows it the same way.
  void _apply(DesetitisicV2Action a, {bool then = true, DesetitisicV2State? to}) {
    final prev = _st;
    _st = to ?? _rules.apply(prev, a);
    widget.onState?.call(_st);
    if (to == null) shellEvents(_rules.events(prev, a, _st));
    _hint = null;
    _sel = {};
    if (a.isKeep) {
      _kept.addAll([for (final i in a.dice) prev.roll[i]]);
      _out = a.dice.toSet();
      _s.sound.play('place');
    } else if (a.isRoll) {
      final bust = _st.lastBust;
      // A rescued bust (fair play) keeps the turn: the kept row stays and the seat rolls again.
      _again = bust && rescued(prev, _st);
      if (prev.dice == 6) _kept.clear();
      _out = {};
      final seat = phys(a.by!);
      _roll = (values: bust ? thrownBy(prev) : _st.roll, t0: _frame.value, bust: bust, seat: seat);
      _s.sound.play('roll');
      final ms = _s.tuning.dice.rollMs + (bust ? _g.bustMs : 0);
      _rollTimer = Timer(Duration(milliseconds: ms), () {
        if (!mounted) return;
        setState(() {
          _roll = null;
          if (bust && !_again) _kept.clear();
          _again = false;
        });
        afterMove();
      });
      setState(() {});
      return;
    } else {
      _kept.clear();
      _out = {};
      if (a.isBank) _s.sound.play('place');
    }
    setState(() {});
    if (then) afterMove();
  }

  /// The human's roll or bank; a pending pick is kept first (GTT: keep, then decide).
  void _commit(Seat p, {required bool bank}) {
    if (_physToMove != p || _busy || !playing || isGuide(p)) return;
    final seat = _st.turn;
    if (_tut != null) {
      // Tutorial: one rules step per try (a pick is only kept, the guide then moves on).
      if (!_tut!.waitsForPlayer) return;
      if (_st.phase == 'keep') {
        if (_selValue != null) _tutorialTry(DesetitisicV2Action.keep(seat, _sel.toList()..sort()));
      } else if (bank) {
        if (_st.phase == 'decide') _tutorialTry(DesetitisicV2Action.bank(seat));
      } else {
        _tutorialTry(DesetitisicV2Action.roll(seat));
      }
      return;
    }
    switch (_st.phase) {
      case 'roll':
        if (!bank) _apply(DesetitisicV2Action.roll(seat));
      case 'keep':
        if (_selValue == null) return;
        _apply(DesetitisicV2Action.keep(seat, _sel.toList()..sort()), then: false);
        _apply(bank ? DesetitisicV2Action.bank(seat) : DesetitisicV2Action.roll(seat));
      case 'decide':
        _apply(bank ? DesetitisicV2Action.bank(seat) : DesetitisicV2Action.roll(seat));
    }
  }

  bool get _canRoll => _st.phase == 'roll' || _st.phase == 'decide' || _selValue != null;
  bool get _canBank => _st.phase == 'decide' || (_st.phase == 'keep' && _selValue != null);

  void _onTable(SeatPointer p, _Court court) {
    if (p.phase != PointerPhase.down || _st.phase != 'keep' || _roll != null) return;
    final i = court.hit(p.local, _st.roll.length, _out);
    if (i == null) return;
    setState(() => _sel.contains(i) ? _sel.remove(i) : _sel.add(i));
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(
      _st,
      seat,
      _s.tuning.ai.hintLevel,
      seatAiPrng(_s.seed ^ (_st.round * 64 + _st.turnScore ~/ 50), seat),
    );
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() {
      _hint = (action: a, text: tr(_loc, key), seat: p);
      if (a.isKeep) _sel = a.dice.toSet();
    });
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
            aspect: 0.72,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 12,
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
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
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
    final bust = _roll != null && _roll!.bust && _roll!.seat == p;
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : bust
        ? tr(_loc, _again ? MessageKey.desetitisicAgain : MessageKey.desetitisicBust)
        : toMove
        ? tr(_loc, _st.phase == 'keep' && _roll == null ? MessageKey.desetitisicPick : MessageKey.yourTurn)
        : null;
    final human = toMove && !isGuide(p);
    final idle = human && !_busy;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.score(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: human
            ? _ActButtons(
                size: _t.buttonDp,
                roll: (s) => _RollButton(
                  size: s,
                  label: tr(_loc, MessageKey.desetitisicRoll),
                  onTap: idle && _canRoll ? () => _commit(p, bank: false) : null,
                ),
                bank: (s) => Semantics(
                  button: true,
                  label: tr(_loc, MessageKey.desetitisicBank),
                  child: GlyphButton(
                    glyph: Glyph.yes,
                    size: s,
                    strong: true,
                    onTap: idle && _canBank ? () => _commit(p, bank: true) : null,
                  ),
                ),
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: toMove && _st.phase == 'keep' ? () => _askHint(p) : null,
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
