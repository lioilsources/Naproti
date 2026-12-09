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

import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

part 'board.dart';

/// Šipky 101 at the table (specs/games/sipky.md v2): the board turns to the thrower, who flicks up from their edge;
/// the guide counts each turn's sum in both aprons.
class SipkyGame extends StatefulWidget {
  const SipkyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(SipkyV2State state)? onState;

  /// The world's art (wall, darts, the thrower); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<SipkyGame> createState() => _SipkyGameState();
}

/// A line the guide says in both aprons.
typedef _Say = ({MessageKey key, Map<String, Object> args});

class _SipkyGameState extends State<SipkyGame> with TickerProviderStateMixin, TableShell<SipkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesSipky get _g => _s.tuning.games.sipky;
  TuningTable get _t => tableTuning;
  String get _loc => locale;

  final _rules = SipkyTable();
  late SipkyV2State _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);

  /// The finger aiming now (court coordinates).
  ({int pointer, Offset down, Offset at})? _aim;

  /// The dart in the air.
  ({Hit hit, Seat by, double t0})? _flight;

  /// Darts stuck in the board and whose they are (rules seat); kept after the turn ends while the guide counts.
  List<Hit> _shown = const [];
  Seat _shownSeat = Seat.a;
  _Say? _say;
  Timer? _flightTimer, _holdTimer, _hintTimer;
  ({SipkyV2Action action, MessageKey key, Seat seat})? _hint;
  final _ai = Prng(1); // the darts AI is deterministic (spec "AI")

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
    _loadSkin();
  }

  ui.Image? _wall, _dartImage;
  final Map<int, SpriteSheet> _throwers = {};

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_wall, _dartImage].whereType<ui.Image>().length + _throwers.length;

  /// The wall behind the board, the dart (`props.dart`) and each team's thrower, decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final wall = await skin.image('board.table');
    final dart = await skin.image('props.dart');
    final throwers = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.runner);
      if (sheet != null) throwers[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _wall = wall;
      _dartImage = dart;
      _throwers.addAll(throwers);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    final guide = _s.mode == SeatMode.solo ? rulesOf(Seat.b) : null;
    // Fér hra (8.4, `handicap.sport`): the helped seat's darts stray less, as if the board were target_scale bigger.
    int scatter(Seat s) =>
        ((s == guide ? _g.aiScatter[(_s.aiLevel - 1).clamp(0, 4)] : _g.playerScatter) / _targetScale(phys(s))).round();
    _st = _rules.start(SipkyV2Config.fromTuning(_g, scatterA: scatter(Seat.a), scatterB: scatter(Seat.b)), roundSeed);
    for (final t in [_flightTimer, _holdTimer, _hintTimer]) {
      t?.cancel();
    }
    _holdTimer = null;
    _aim = null;
    _flight = null;
    _shown = const [];
    _say = null;
    _hint = null;
    _court.value = _courtFor(phys(Seat.a));
    _tutTry = false;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules without scatter or sway, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['sipky']!, SipkyTutorial(_tutTable, sipkyTutorialConfig(_g)), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _court.value = 0;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (8.4, `handicap.sport`): steadier crosshair and smaller scatter of a physical seat.
  double _aimScale(Seat p) => _s.tuning.handicap.sport.aimScale[handicapEdge(p)];
  double _targetScale(Seat p) => _s.tuning.handicap.sport.targetScale[handicapEdge(p)];

  final _tutTable = SipkyTable();
  TutorialRun<SipkyV2State, SipkyV2Action>? _tut;
  bool _tutorialSeen = false;

  /// True while the player's tutorial dart flies (the next step follows when it lands).
  bool _tutTry = false;

  /// Throws the guide's demo dart of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final prev = tut.state;
      final a = tut.playDemo();
      _throwTutorial(prev, a, tut);
    });
  }

  void _throwTutorial(SipkyV2State prev, SipkyV2Action a, TutorialRun<SipkyV2State, SipkyV2Action> tut) {
    _st = tut.state;
    widget.onState?.call(_st);
    final seat = a.by!;
    setState(() {
      _aim = null;
      _flight = (hit: _st.lastHit, by: seat, t0: _frame.value);
    });
    _flightTimer = Timer(Duration(milliseconds: _g.flightMs), () => _landed(prev, seat));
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
      _shown = const [];
      _say = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _flightTimer?.cancel();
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
    for (final t in [_flightTimer, _holdTimer, _hintTimer]) {
      t?.cancel();
    }
    _ticker.dispose();
    _court.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// The board turns to the thrower only when two people sit face to face (4.5: solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _flight != null || _holdTimer != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || _busy || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const SipkyV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(
      mover,
      () => _busy ? null : _physToMove,
      () => _apply(_rules.aiAction(_st, rulesOf(mover), _s.aiLevel, _ai)),
      also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})],
    );
  }

  void _apply(SipkyV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    shellEvents(_rules.events(prev, a, _st));
    widget.onState?.call(_st);
    _hint = null;
    _aim = null;
    if (a.by == null) {
      afterMove();
      return;
    }
    final seat = a.by!;
    setState(() => _flight = (hit: _st.lastHit, by: seat, t0: _frame.value));
    _flightTimer = Timer(Duration(milliseconds: _g.flightMs), () => _landed(prev, seat));
  }

  /// The dart sticks; the guide counts. A finished turn stays on the board for `sum_ms`, then the board turns.
  void _landed(SipkyV2State prev, Seat seat) {
    if (!mounted) return;
    final hit = _st.lastHit;
    final turnDone = _st.over || _st.turn != prev.turn;
    final bust = prev.left(seat) - hit.points < 0;
    final darts = [...prev.hits, hit];
    _s.sound.play(hit.points == 0 ? 'flip' : (hit.mult >= 2 ? 'capture' : 'place'));
    final sum = darts.fold<int>(0, (s, h) => s + h.points);
    final left = _st.left(seat);
    final _Say say = bust
        ? (key: MessageKey.sipkyBust, args: {'left': left})
        : !turnDone && SipkyTable.oneDartFinish(left)
        ? (key: MessageKey.sipkyFinish, args: {'left': left})
        : (key: MessageKey.sipkySum, args: {'darts': darts.map((h) => h.points).join(' + '), 'sum': sum, 'left': left});
    setState(() {
      _flight = null;
      _shown = darts;
      _shownSeat = seat;
      _say = say;
    });
    if (_tut != null) {
      // The tutorial: praise follows the player's dart; the guide's demo waits for "next".
      if (_tutTry) {
        _tutTry = false;
        Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
      }
      return;
    }
    if (turnDone) {
      guideSpeak(say.key);
      _holdTimer = Timer(Duration(milliseconds: _g.sumMs), () {
        if (!mounted) return;
        setState(() {
          _holdTimer = null;
          _shown = const [];
        });
        afterMove();
      });
    } else {
      afterMove();
    }
  }

  /// Board units of the aim, with the crosshair's sway (UI only, the rules add their own scatter).
  (int, int) _aimPoint(_Board b) {
    final a = _aim!;
    final p = b.toBoard(b.centre + (a.at - a.down) + Offset(0, b.reach(_g.flickReachPct)));
    final w = _wobble;
    return ((p.dx + w.dx).round(), (p.dy + w.dy).round());
  }

  /// The crosshair's sway: none in the tutorial, steadier (÷ aim_scale) for a helped seat (8.4).
  Offset get _wobble {
    if (_tut != null) return Offset.zero;
    final t = _frame.value * 2 * math.pi * _g.wobbleHz;
    final w = _g.playerWobble / _aimScale(phys(_st.turn));
    return Offset(w * math.sin(t), w * math.sin(t * 1.37 + 1.1));
  }

  void _onTable(SeatPointer p, _Board b) {
    final tut = _tut;
    if (tut != null && (!tut.waitsForPlayer || p.seat != Seat.a || _tutTry)) return;
    if (!playing || _busy || (tut == null && isGuide(p.seat))) return;
    final at = b.court(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        if (_aim == null && b.inZone(at, _g.throwZone)) setState(() => _aim = (pointer: p.pointer, down: at, at: at));
      case PointerPhase.move:
        if (_aim?.pointer == p.pointer) setState(() => _aim = (pointer: p.pointer, down: _aim!.down, at: at));
      case PointerPhase.up:
        final a = _aim;
        if (a == null || a.pointer != p.pointer) return;
        _aim = (pointer: p.pointer, down: a.down, at: at);
        if (a.down.dy - at.dy < b.reach(_g.flickMinPct)) {
          setState(() => _aim = null);
          return;
        }
        final (x, y) = _aimPoint(b);
        if (tut != null) {
          final prev = _st;
          final a = SipkyV2Action(Seat.a, x, y);
          if (tut.tryMove(a)) {
            _tutTry = true;
            _throwTutorial(prev, a, tut);
          } else {
            setState(() => _aim = null);
          }
          return;
        }
        _apply(SipkyV2Action(_st.turn, x, y));
      case PointerPhase.cancel:
        if (_aim?.pointer == p.pointer) setState(() => _aim = null);
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, _ai);
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, key: key, seat: p));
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
                  size.height / 18,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame, _court]),
              builder: (context, _) => CustomPaint(size: size, painter: _BoardPainter(this, _boardOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _boardOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Board _boardOf(Size size) => _Board(
    size,
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
    angle: _court.value * math.pi,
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
    final toMove = phase == TablePhase.play && _physToMove == p;
    final say = _say == null ? null : tr(_loc, _say!.key, _say!.args);
    final hint = _hint != null && _hint!.seat == p ? tr(_loc, _hint!.key) : null;
    final notice = hint ?? say ?? (toMove && !isGuide(p) ? tr(_loc, MessageKey.sipkyFlick) : null);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.left(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: _DartChips(
          points: [if (_shownSeat == rulesSeat) ..._shown.map((h) => h.points)],
          size: _t.buttonDp * 0.62,
          team: rulesSeat == Seat.a ? 0 : 1,
        ),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// Three dart slots in the apron: the points of each dart of the turn, big digits for non-readers.
class _DartChips extends StatelessWidget {
  const _DartChips({required this.points, required this.size, required this.team});

  final List<int> points;
  final double size;
  final int team;

  @override
  // The hand slot can be narrow on a phone: the chips shrink to fit it.
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: _row());

  Widget _row() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: const EdgeInsets.only(left: Tokens.spaceSm / 2),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(
                i < points.length ? (team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB) : Tokens.colorUiButton,
              ),
            ),
            child: i < points.length
                ? Text(
                    '${points[i]}',
                    style: TextStyle(
                      color: Color(team == 0 ? Tokens.colorUiBackground : Tokens.colorUiText),
                      fontSize: size * 0.42,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : null,
          ),
        ),
    ],
  );
}
