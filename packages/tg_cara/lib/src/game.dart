import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'table_rules.dart';
import 'tutorial.dart';

part 'field.dart';

/// Čára at the table (specs/games/cara.md v3): a line across the middle, each seat throws a coin from its own edge
/// by dragging towards the line. The coin slides to rest; only then does the table swing to the next thrower.
class CaraGame extends StatefulWidget {
  const CaraGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(CaraV2State state)? onState;

  /// The world's art (field, rim, line, coins, the two throwers); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<CaraGame> createState() => _CaraGameState();
}

class _CaraGameState extends State<CaraGame> with TickerProviderStateMixin, TableShell<CaraGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesCara get _g => _s.tuning.games.cara;
  String get _loc => locale;

  final _rules = CaraTable();
  late CaraV2State _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Lateral place of each rules seat's coin in world mm (view only; the rules know just the distance).
  final Map<Seat, double> _x = {};

  /// The finger aiming now: rules seat, aim in mm and lateral place.
  ({Seat seat, int y, double x, Offset down, bool far})? _aim;

  /// The coin sliding now, with the state before the throw (aprons show it until the coin rests).
  ({Seat seat, int land, double t0, CaraV2State before})? _throw;
  ({int y, String text, Seat phys})? _hint;
  ({Seat phys, String text})? _note;
  Timer? _throwTimer, _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  ui.Image? _fieldArt, _edgeArt, _lineArt, _coinArt;
  final Map<int, SpriteSheet> _throwers = {};

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_fieldArt, _edgeArt, _lineArt, _coinArt].whereType<ui.Image>().length + _throwers.length;

  /// The field, its rim and line, the coin (`props.coin`) and each team's thrower, decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final field = await skin.image('board.table');
    final edge = await skin.image('board.edge');
    final line = await skin.image('board.line');
    final coin = await skin.image('props.coin');
    final throwers = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.pawn);
      if (sheet != null) throwers[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _fieldArt = field;
      _edgeArt = edge;
      _lineArt = line;
      _coinArt = coin;
      _throwers.addAll(throwers);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // In solo the guide sits at physical B; its rules seat depends on the draw.
    final solo = _s.mode == SeatMode.solo;
    final lv = _s.aiLevel - 1;
    // Fér hra (8.4, `handicap.flick`): the helped seat scatters less and its line is wider (× target_scale).
    int scatter(Seat rulesSeat) {
      final base = solo ? (phys(rulesSeat) == Seat.b ? _g.aiScatter[lv] : _g.scatter[lv]) : _g.seatScatter;
      return (base / _targetScale(phys(rulesSeat))).round();
    }

    int lineTol(Seat rulesSeat) => (_g.coinMm / 2 * (_targetScale(phys(rulesSeat)) - 1)).round();
    _st = _rules.start(
      CaraV2Config.fromTuning(
        _g,
        scatterA: scatter(Seat.a),
        scatterB: scatter(Seat.b),
        lineTolA: lineTol(Seat.a),
        lineTolB: lineTol(Seat.b),
      ),
      roundSeed,
    );
    _x
      ..clear()
      ..addAll({Seat.a: _g.widthMm / 2, Seat.b: _g.widthMm / 2});
    _aim = null;
    _throw = null;
    _hint = null;
    _note = null;
    _throwTimer?.cancel();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules without scatter, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['cara']!, CaraTutorial(_tutTable, caraTutorialConfig(_g)), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, `handicap.flick`): aim line length and target size of a physical seat.
  double _aimScale(Seat p) => _s.tuning.handicap.flick.aimScale[handicapEdge(p)];
  double _targetScale(Seat p) => _s.tuning.handicap.flick.targetScale[handicapEdge(p)];

  final _tutTable = CaraTable();
  TutorialRun<CaraV2State, CaraV2Action>? _tut;
  bool _tutorialSeen = false;

  /// True while the player's tutorial coin slides (the next step follows when it rests).
  bool _tutTry = false;

  /// Plays the guide's demo throw of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _st = tut.state;
      widget.onState?.call(_st);
      _slide(a.by!, before, x: _g.widthMm / 2, then: () {});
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
      _aim = null;
      _note = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _throwTimer?.cancel();
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutTry = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  @override
  void dispose() {
    disposeShell();
    _throwTimer?.cancel();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _throw != null;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const CaraV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      // The guide throws a little off the middle, on its own left.
      final off = _g.widthMm * 0.12 * (seat == Seat.a ? -1 : 1);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!), x: _g.widthMm / 2 + off);
    });
  }

  void _apply(CaraV2Action a, {double? x}) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    shellEvents(_rules.events(prev, a, _st));
    widget.onState?.call(_st);
    final by = a.by;
    if (by == null) {
      afterMove();
      return;
    }
    _slide(by, prev, x: x, then: afterMove);
  }

  /// The coin of [by] slides to its landing in [_st], rests, then [then] runs.
  void _slide(Seat by, CaraV2State prev, {double? x, required VoidCallback then}) {
    _hintTimer?.cancel();
    final coin = _st.coinOf(by);
    setState(() {
      _hint = null;
      _note = null;
      _aim = null;
      if (x != null) _x[by] = x;
      _throw = (seat: by, land: coin.y, t0: _frame.value, before: prev);
    });
    _s.sound.play('flip');
    _throwTimer = Timer(Duration(milliseconds: _g.throwMs), () {
      if (!mounted) return;
      _s.sound.play('place');
      final text = coin.y == 0 ? MessageKey.caraLine : (coin.burnt ? MessageKey.caraBurnt : null);
      setState(() => _note = text == null ? null : (phys: phys(by), text: tr(_loc, text)));
      _throwTimer = Timer(Duration(milliseconds: _g.restMs), () {
        if (!mounted) return;
        setState(() => _throw = null);
        then();
      });
    });
  }

  void _onTable(SeatPointer p, _Field f) {
    final mover = _physToMove;
    if (mover == null || p.seat != mover || _busy) return;
    final tut = _tut;
    if (tut != null && (!tut.waitsForPlayer || p.seat != Seat.a || _tutTry)) return;
    final seat = rulesOf(mover);
    final w = f.toWorld(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        // The throw starts in the thrower's own half.
        if (f.rulesY(seat, w.y) >= 0) return;
        setState(() => _aim = (seat: seat, y: _aimOf(f, seat, w.y), x: _lateral(w.x), down: p.local, far: false));
      case PointerPhase.move:
        final a = _aim;
        if (a == null) return;
        final far = a.far || (p.local - a.down).distance >= _g.minDragDp;
        setState(() => _aim = (seat: seat, y: _aimOf(f, seat, w.y), x: _lateral(w.x), down: a.down, far: far));
      case PointerPhase.up:
        final a = _aim;
        setState(() => _aim = null);
        if (a == null || !a.far || !playing) return;
        if (tut != null) {
          final before = _st;
          if (!tut.tryMove(CaraV2Action(seat, a.y))) return;
          _tutTry = true;
          _st = tut.state;
          widget.onState?.call(_st);
          _slide(
            seat,
            before,
            x: a.x,
            then: () {
              _tutTry = false;
              Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
            },
          );
          return;
        }
        _apply(CaraV2Action(seat, a.y), x: a.x);
      case PointerPhase.cancel:
        setState(() => _aim = null);
    }
  }

  int _aimOf(_Field f, Seat seat, double worldY) => f.rulesY(seat, worldY).round().clamp(_g.aimMin, _g.aimMax);

  double _lateral(double x) => x.clamp(_g.coinMm.toDouble(), (_g.widthMm - _g.coinMm).toDouble());

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.round, seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (y: a.y, text: tr(_loc, key), phys: p));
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
            aspect: _g.widthMm / (2 * _g.halfMm),
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.width * _g.coinMm / _g.widthMm * 2,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _FieldPainter(this, _fieldOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _fieldOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Field _fieldOf(Size size) => _Field(
    size,
    _g,
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
    flip: flip,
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
          onNext: !_busy && !_tutTry && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final shown = _throw?.before ?? _st;
    final toMove = phase == TablePhase.play && !_busy && _physToMove == p;
    final String? notice;
    if (_hint != null && _hint!.phys == p) {
      notice = _hint!.text;
    } else if (_note != null && _note!.phys == p) {
      notice = _note!.text;
    } else if (toMove) {
      notice = tr(_loc, shown.round == 1 && !isGuide(p) ? MessageKey.caraAim : MessageKey.yourTurn);
    } else {
      notice = tr(_loc, MessageKey.caraRound, {'n': math.min(shown.round, _g.rounds), 'm': _g.rounds});
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${shown.pointsOf(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && !isGuide(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
