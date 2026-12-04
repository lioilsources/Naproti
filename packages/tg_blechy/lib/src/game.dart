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

import 'config.dart';
import 'model.dart';
import 'rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

part 'field.dart';

/// Blechy at the table (specs/games/blechy.md v1): a bowl in the middle, each seat flicks its counters from its own
/// edge or from where they lie by dragging from a counter to the aim. The counter hops, nudged ones slide aside,
/// and only when everything rests does the table swing to the next player.
class BlechyGame extends StatefulWidget {
  const BlechyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (field, rim, bowl, the fleas); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(BlechyState state)? onState;

  @override
  State<BlechyGame> createState() => _BlechyGameState();
}

/// The finger aiming now: rules seat, counter, where it starts and the aim in world mm.
typedef _Aim = ({Seat seat, int piece, double fx, double fy, double x, double y, Offset down, bool far});

class _BlechyGameState extends State<BlechyGame> with TickerProviderStateMixin, TableShell<BlechyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesBlechy get _g => _s.tuning.games.blechy;
  String get _loc => locale;

  final _rules = BlechyRules();
  late BlechyState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  _Aim? _aim;

  /// The flick now: who, which counter, the state before it and when it started (seconds of [_frame]).
  ({Seat seat, int piece, BlechyState before, double t0})? _hop;
  ({Seat seat, int piece, int x, int y, String text, Seat phys})? _hint;
  ({Seat phys, String text})? _note;
  Timer? _hopTimer, _hintTimer;

  /// World art (specs/pack.md): the field, its rim, the bowl as the world's pit and each team's figure on its fleas.
  ui.Image? _lightImg, _edgeImg, _pitImg;
  final Map<int, SpriteSheet> _fleas = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_lightImg, _edgeImg, _pitImg].nonNulls.length + _fleas.length;

  /// The flea's role in the world's cast.
  static const _fleaRole = Role.pawn;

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
    skin.beginScene();
    final light = await skin.image('board.light');
    final edge = await skin.image('board.edge');
    final pit = await skin.image('board.pit');
    final fleas = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, _fleaRole);
      if (sheet != null) fleas[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _lightImg = light;
      _edgeImg = edge;
      _pitImg = pit;
      _fleas.addAll(fleas);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // In solo the guide sits at physical B; its rules seat depends on the draw.
    final solo = _s.mode == SeatMode.solo;
    final lv = _s.aiLevel - 1;
    int base(Seat rulesSeat) => solo ? (phys(rulesSeat) == Seat.b ? _g.aiScatter[lv] : _g.scatter[lv]) : _g.seatScatter;
    // Fér hra (8.4, flick): the helped seat scatters less, as if the bowl were `target_scale` times bigger.
    int scatter(Seat rulesSeat) =>
        (base(rulesSeat) / _s.tuning.handicap.flick.targetScale[handicapEdge(phys(rulesSeat))]).round();
    _st = _rules.start(blechyConfig(_g, scatterA: scatter(Seat.a), scatterB: scatter(Seat.b)), roundSeed);
    _aim = null;
    _hop = null;
    _hint = null;
    _note = null;
    _hopTimer?.cancel();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw. The same scatter for
      // everyone, so the guide's demos land where the lesson says.
      final c = blechyConfig(_g, scatterA: _g.seatScatter, scatterB: _g.seatScatter);
      _tut = TutorialRun(tutorials['blechy']!, BlechyTutorial(_rules, c), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<BlechyState, BlechyAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _play(before, a, tut.state, () {});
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
    _hopTimer?.cancel();
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// The player's flick in the tutorial: played when the step accepts it, otherwise nothing changes (8.1).
  void _tutorialFlick(BlechyAction a) {
    final tut = _tut!;
    final before = tut.state;
    if (!tut.tryMove(a)) {
      _s.sound.play('flip');
      return;
    }
    _play(before, a, tut.state, () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
  }

  @override
  void dispose() {
    disposeShell();
    _hopTimer?.cancel();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _hop != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const BlechyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(BlechyAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _play(prev, a, next, afterMove);
  }

  /// Shows the flick [a] from [prev]: the hop, the landing and the nudges, then [then] with the state [next].
  void _play(BlechyState prev, BlechyAction a, BlechyState next, VoidCallback then) {
    final by = a.by!;
    _st = next;
    widget.onState?.call(_st);
    _hintTimer?.cancel();
    final events = _rules.events(prev, a, next);
    setState(() {
      _hint = null;
      _note = null;
      _aim = null;
      _hop = (seat: by, piece: a.piece, before: prev, t0: _frame.value);
    });
    _s.sound.play('flip');
    _hopTimer = Timer(Duration(milliseconds: _g.hopMs), () {
      if (!mounted) return;
      final potted = events.any((e) => e.type == GameEventType.scored);
      final nudged = events.any((e) => e.detail == 'nudge');
      _s.sound.play(potted ? 'goal' : 'place');
      final text = potted ? MessageKey.blechyBowl : (nudged ? MessageKey.blechyNudge : null);
      setState(() => _note = text == null ? null : (phys: phys(by), text: tr(_loc, text)));
      _hopTimer = Timer(Duration(milliseconds: _g.nudgeMs + _g.restMs), () {
        if (!mounted) return;
        setState(() => _hop = null);
        then();
      });
    });
  }

  void _onTable(SeatPointer p, _Field f) {
    final mover = _physToMove;
    if (mover == null || p.seat != mover || _busy || isGuide(p.seat)) return;
    final seat = rulesOf(mover);
    final w = f.toWorld(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        final piece = _pick(seat, w.x, w.y);
        if (piece < 0) return;
        final c = _st.of(seat)[piece];
        final fx = c.x.toDouble(), fy = c.y.toDouble();
        setState(() => _aim = (seat: seat, piece: piece, fx: fx, fy: fy, x: fx, y: fy, down: p.local, far: false));
      case PointerPhase.move:
        final a = _aim;
        if (a == null) return;
        final far = a.far || (p.local - a.down).distance >= _g.minDragDp;
        final (x, y) = _clamp(w.x, w.y);
        setState(() => _aim = (seat: seat, piece: a.piece, fx: a.fx, fy: a.fy, x: x, y: y, down: a.down, far: far));
      case PointerPhase.up:
        final a = _aim;
        setState(() => _aim = null);
        if (a == null || !a.far || !playing) return;
        final act = BlechyAction(seat, a.piece, a.x.round(), a.y.round());
        if (!_rules.isLegal(_st, seat, act)) return;
        if (_tut != null) {
          if (_tut!.waitsForPlayer) _tutorialFlick(act);
        } else {
          _apply(act);
        }
      case PointerPhase.cancel:
        setState(() => _aim = null);
    }
  }

  /// The flickable counter of [seat] nearest to the finger within `pick_mm`, or −1.
  int _pick(Seat seat, double x, double y) {
    var best = -1;
    var bestD = _g.pickMm.toDouble();
    for (final i in _st.flickable(seat)) {
      final c = _st.of(seat)[i];
      final d = math.sqrt((c.x - x) * (c.x - x) + (c.y - y) * (c.y - y));
      if (d <= bestD) {
        best = i;
        bestD = d;
      }
    }
    return best;
  }

  (double, double) _clamp(double x, double y) {
    final r = _g.counterR.toDouble();
    return (x.clamp(r, _g.widthMm - r), y.clamp(r, _g.lengthMm - r));
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.usedOf(seat), seat));
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (seat: seat, piece: a.piece, x: a.x, y: a.y, text: tr(_loc, key), phys: p));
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
            aspect: _g.widthMm / _g.lengthMm,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.width * _g.counterR * 4 / _g.widthMm,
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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final shown = _hop?.before ?? _st;
    final toMove = phase == TablePhase.play && !_busy && _physToMove == p;
    final String? notice;
    if (_hint != null && _hint!.phys == p) {
      notice = _hint!.text;
    } else if (_note != null && _note!.phys == p) {
      notice = _note!.text;
    } else if (toMove && shown.usedOf(rulesSeat) == 0 && !isGuide(p)) {
      notice = tr(_loc, MessageKey.blechyAim);
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    } else {
      notice = tr(_loc, MessageKey.blechyFlicks, {'n': shown.flicksLeft(rulesSeat)});
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${shown.potted(rulesSeat)}',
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
