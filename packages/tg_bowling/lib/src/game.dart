import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';
import 'world_art.dart';

part 'lane.dart';

/// Kuželky at the table (specs/games/bowling.md v3): the lane turns to the seat to move, which rolls by
/// swiping from its own end towards the pins; the roll plays back from the integer simulation.
class BowlingGame extends StatefulWidget {
  const BowlingGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, gutters, ball, pins, the bowler); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(BowlingV2State state)? onState;

  @override
  State<BowlingGame> createState() => _BowlingGameState();
}

class _BowlingGameState extends State<BowlingGame> with TickerProviderStateMixin, TableShell<BowlingGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesBowling get _g => _s.tuning.games.bowling;
  String get _loc => locale;

  final _rules = BowlingTable();
  late BowlingV2State _st;
  late final AnimationController _court;
  late final FramePlayback _playback = FramePlayback(this, () => paused);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// The bodies of the roll being played back; null when the lane is at rest.
  List<_B>? _anim;

  /// The rules seat whose roll plays or settles; its lane is shown until the next swing.
  Seat? _roller;
  Timer? _settle, _hintTimer, _toastTimer;
  ({BowlingV2Action action, String text, Seat seat})? _hint;
  String? _toast;
  ({int pointer, Offset from, Offset to})? _drag;
  ({int x, int aim, int power})? _dragRoll;

  /// World art (specs/pack.md): the table, the gutters, ball and pins, and each team's bowler beside the foul line.
  ui.Image? _tableImg, _edgeImg, _ballImg, _pinImg;
  final Map<int, SpriteSheet> _bowlers = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_tableImg, _edgeImg, _ballImg, _pinImg].nonNulls.length + _bowlers.length;

  /// The bowler's role in the world's cast.
  static const _bowlerRole = Role.heavy;

  @override
  void initState() {
    super.initState();
    initShell();
    _court = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: tableTuning.rotateCourtMs),
    );
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final table = await skin.image('board.table');
    final edge = await skin.image('board.edge');
    final ball = await skin.image('props.ball');
    final pin = await skin.image('props.pin');
    final bowlers = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, _bowlerRole);
      if (sheet != null) bowlers[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _tableImg = table;
      _edgeImg = edge;
      _ballImg = ball;
      _pinImg = pin;
      _bowlers.addAll(bowlers);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    // In solo the guide sits at physical B; people roll with `human_level` scatter, the guide too (fair lane).
    // Fér hra (8.4): the helped seat rolls a bigger ball (× target_scale), a wider path through the pins.
    _st = _rules.start(
      BowlingV2Config.fromJson(
        bowlingConfigJson(
          _g,
          ballRA: (_g.ballR * _targetScale(phys(Seat.a))).round(),
          ballRB: (_g.ballR * _targetScale(phys(Seat.b))).round(),
        ),
      ),
      roundSeed,
    );
    _playback.cancel();
    _settle?.cancel();
    _anim = null;
    _roller = null;
    _hint = null;
    _toast = null;
    _drag = null;
    _dragRoll = null;
    _court.value = _courtFor(phys(Seat.a));
    _tutTry = false;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules without scatter, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['bowling']!, BowlingTutorial(_rules, bowlingTutorialConfig(_g)), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _court.value = 0;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, `handicap.sport`): aim line length and ball size of a physical seat.
  double _aimScale(Seat p) => _s.tuning.handicap.sport.aimScale[handicapEdge(p)];
  double _targetScale(Seat p) => _s.tuning.handicap.sport.targetScale[handicapEdge(p)];

  TutorialRun<BowlingV2State, BowlingV2Action>? _tut;
  bool _tutorialSeen = false;

  /// True while the player's tutorial roll plays (the next step follows when it settles).
  bool _tutTry = false;

  /// Plays the guide's demo roll of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final a = tut.playDemo();
      _roll(a, next: tut.state);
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
      _drag = null;
      _dragRoll = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _playback.cancel();
    _settle?.cancel();
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  @override
  void dispose() {
    disposeShell();
    _playback.cancel();
    _settle?.cancel();
    _hintTimer?.cancel();
    _toastTimer?.cancel();
    _court.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  Seat get _shownSeat => _roller ?? _st.turn;

  /// The lane turns to the seat to move only when two people sit face to face (4.5: solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _anim != null || _roller != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      final prev = _st;
      _st = _rules.apply(prev, const BowlingV2Action.timeout());
      widget.onState?.call(_st);
      afterMove();
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _roll(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    }, also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})]);
  }

  /// Plays roll [a] from the current state; [next] is the state after it when already applied (tutorial).
  void _roll(BowlingV2Action a, {BowlingV2State? next}) {
    final lane = _laneOf(_size);
    final frames = lane.playback(_rules.trace(_st, a, 1));
    final prev = _st;
    _st = next ?? _rules.apply(prev, a);
    widget.onState?.call(_st);
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    final c = _st.config.of(a.by!);
    final gutter = frames.isNotEmpty && !frames.last[0].on && frames.last[0].y < c.deckY0;
    var hit = false;
    _s.sound.play('roll');
    setState(() {
      _roller = a.by;
      _hint = null;
      _toast = null;
      _drag = null;
      _dragRoll = null;
      _anim = frames.isEmpty ? null : frames.first;
    });
    _playback.play<List<_B>>(frames, (f) {
      if (!hit && f[0].y >= c.headY - c.ballR - c.pinR) {
        hit = true;
        if (_st.lane(a.by!).lastKnocked > 0) _s.sound.play('capture');
      }
      setState(() => _anim = f);
    }, () => _landed(events, gutter));
  }

  void _landed(List<GameEvent> events, bool gutter) {
    if (!mounted) return;
    MessageKey? say;
    for (final e in events) {
      if (e.type == GameEventType.scored && e.detail == 'strike') say = MessageKey.bowlingStrike;
      if (e.type == GameEventType.scored && e.detail == 'spare') say = MessageKey.bowlingSpare;
      if (e.type == GameEventType.missed && gutter) say = MessageKey.bowlingGutter;
    }
    if (say != null && say != MessageKey.bowlingGutter) _s.sound.play('goal');
    _toastTimer?.cancel();
    setState(() => _toast = say == null ? null : tr(_loc, say));
    if (say != null) {
      _toastTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _toast = null) : null);
    }
    _settle = Timer(Duration(milliseconds: _g.settleMs), () {
      if (!mounted) return;
      setState(() {
        _anim = null;
        _roller = null;
      });
      if (_tut != null) {
        // The tutorial: praise follows the player's roll; the guide's demo waits for "next".
        if (_tutTry) {
          _tutTry = false;
          _tutorialNext();
        }
        return;
      }
      afterMove();
    });
  }

  void _onTable(SeatPointer p, _Lane lane) {
    final tut = _tut;
    if (tut != null && (!tut.waitsForPlayer || p.seat != Seat.a)) return;
    if (_physToMove != p.seat || _busy || (tut == null && isGuide(p.seat)) || !playing) return;
    final q = lane.court(p.local);
    final d = _drag;
    switch (p.phase) {
      case PointerPhase.down:
        if (d == null && lane.inApproach(q)) setState(() => _drag = (pointer: p.pointer, from: q, to: q));
      case PointerPhase.move:
        if (d == null || d.pointer != p.pointer) return;
        setState(() {
          _drag = (pointer: d.pointer, from: d.from, to: q);
          _dragRoll = lane.swipe(d.from, q);
        });
      case PointerPhase.up:
        if (d == null || d.pointer != p.pointer) return;
        final r = lane.swipe(d.from, q);
        setState(() {
          _drag = null;
          _dragRoll = null;
        });
        if (r == null) return;
        // A helped seat's bigger ball keeps clear of the gutter edge (the rules' limits are per seat).
        final c = _st.config.of(_st.turn);
        final a = BowlingV2Action.roll(_st.turn, r.x.clamp(c.ballR, c.laneW - c.ballR), r.aim, r.power);
        if (tut == null) {
          _roll(a);
        } else if (tut.tryMove(a)) {
          _tutTry = true;
          _roll(a, next: tut.state);
        }
      case PointerPhase.cancel:
        if (d?.pointer == p.pointer) {
          setState(() {
            _drag = null;
            _dragRoll = null;
          });
        }
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final lane = _st.lane(seat);
    final a = _rules.aiAction(
      _st,
      seat,
      _s.tuning.ai.hintLevel,
      seatAiPrng(_s.seed ^ (lane.rolls.length * 4 + seat.index), seat),
    );
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, text: tr(_loc, key), seat: p));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  Size _size = Size.zero;

  _Lane _laneOf(Size size) => _Lane(
    size,
    _st.config.a,
    projection: TableProjection(size, deg: seesaw.deg, camera: tableTuning.tilt.camera),
    angle: _court.value * math.pi,
    g: _g,
  );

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
            aspect: _g.courtAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          _size = size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 18,
                  deg: t.tilt.deg,
                  camera: t.tilt.camera,
                  minDp: t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _court]),
              builder: (context, _) => CustomPaint(size: size, painter: _LanePainter(this, _laneOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _laneOf(size)),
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
          locale: _loc,
          sound: _s.sound,
          buttonDp: tableTuning.buttonDp,
          onNext: !_busy && !_tutTry && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final lane = _st.lane(rulesSeat);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final hint = _hint != null && _hint!.seat == p ? _hint!.text : null;
    final round = tr(_loc, MessageKey.bowlingRound, {'n': lane.frame, 'of': _st.config.frames});
    final notice = _toast ?? hint ?? (toMove && !_busy && !isGuide(p) ? tr(_loc, MessageKey.bowlingSwipe) : round);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${lane.score}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: _Sheet(rolls: lane.rolls, frames: _st.config.frames, current: lane.over ? 0 : lane.frame),
        hintsLeft: hintBadge(p),
        onHint: toMove && !_busy ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
