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
import 'swipe.dart';
import 'table_rules.dart';
import 'table_state.dart';
import 'tutorial.dart';
import 'world_art.dart';

/// Hadi at the table (specs/games/had.md v2): each player steers a snake by swiping in the own apron pad or the
/// own half of the field, relative to where they sit. In solo the guide turns its snake just before each step.
class HadGame extends StatefulWidget {
  const HadGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (field cells, rim, the snakes' heads, food); null or a missing slot draws by code (L0).
  final Skin? skin;
  final void Function(HadV2State state)? onState;

  @override
  State<HadGame> createState() => _HadGameState();
}

class _HadGameState extends State<HadGame> with TickerProviderStateMixin, TableShell<HadGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesHad get _g => _s.tuning.games.had;

  final _rules = HadTable();
  late HadV2State _st;
  late final TickLoop _loop;
  late final SwipeTracker _swipes = SwipeTracker(_g.swipeDp);
  final _frame = ValueNotifier<int>(0);
  late Prng _ai;

  /// World art (specs/pack.md): light and dark cells, the rim, food and each team's figure on its snake's head.
  ui.Image? _lightImg, _darkImg, _edgeImg, _foodImg;
  final Map<int, SpriteSheet> _heads = {};

  /// How many world images the game draws (tests).
  @visibleForTesting
  int get worldArt => [_lightImg, _darkImg, _edgeImg, _foodImg].nonNulls.length + _heads.length;

  /// The snake head's role in the world's cast.
  static const _headRole = Role.runner;

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play && _tut == null,
      ticks: _ticks,
      frame: () => _frame.value++,
    );
    _start(first: true);
    _loadSkin();
  }

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final light = await skin.image('board.light');
    final dark = await skin.image('board.dark');
    final edge = await skin.image('board.edge');
    final food = await skin.image('props.food');
    final heads = <int, SpriteSheet>{};
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, _headRole);
      if (sheet != null) heads[team] = sheet;
    }
    if (!mounted) return;
    setState(() {
      _lightImg = light;
      _darkImg = dark;
      _edgeImg = edge;
      _foodImg = food;
      _heads.addAll(heads);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.start(HadV2Config.fromTuning(_g, speedPct: _speedPct()), roundSeed);
    _ai = seatAiPrng(roundSeed, rulesOf(Seat.b));
    _swipes.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): the clock stands, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['had']!, HadTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fair play (8.4, realtime): the stronger seat's snake runs at `speed_scale[e]` (rules `speedPct` of rules
  /// seats A and B).
  List<int> _speedPct() {
    final scale = _s.tuning.handicap.realtime.speedScale;
    int of(Seat rules) => (scale[handicapEdge(phys(rules).other)] * 100).round();
    return [of(Seat.a), of(Seat.b)];
  }

  TutorialRun<HadV2State, HadV2Action>? _tut;
  bool _tutorialSeen = false;

  /// The tutorial step the player already fulfilled (a second tap waits for the next step).
  int _tutorialMet = -1;

  /// Plays the guide's demo turn of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      final before = tut.state;
      tut.playDemo();
      if (tut.state.a.eaten > before.a.eaten) _s.sound.play('capture');
      setState(() => _st = tut.state);
      widget.onState?.call(_st);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) return _endTutorial();
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
    });
    _swipes.clear();
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() => setState(() {
    _tut = null;
    tutorialActive = false;
    _tutorialSeen = true;
    _start(first: true);
  });

  /// A swipe of the player during the tutorial: the expected turn plays one step, any other changes nothing (8.1).
  void _tutorialTurn(Seat phys, int dir) {
    final tut = _tut!;
    if (phys != Seat.a || !tut.waitsForPlayer || _tutorialMet == tut.index) return;
    if (!tut.tryMove(HadV2Action.turn(Seat.a, dir))) return;
    _tutorialMet = tut.index;
    setState(() => _st = tut.state);
    widget.onState?.call(_st);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(HadV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    if (identical(prev, _st)) return;
    final ev = _rules.events(prev, a, _st);
    shellEvents(ev);
    if (ev.any((e) => e.type == GameEventType.scored) && !_st.over) _s.sound.play('capture');
    if (ev.isNotEmpty) setState(() {});
    if (_st.over) afterMove();
  }

  void _ticks(int n) {
    final guide = rulesOf(Seat.b);
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const HadV2Action.timeout());
        break;
      }
      final m = _st.snake(guide)!;
      if (_s.mode == SeatMode.solo && m.t + 1 >= _st.config.stepTicks(guide, m.interval)) {
        _apply(_rules.aiAction(_st, guide, _s.aiLevel, _ai));
      }
      _apply(const HadV2Action.tick(1));
    }
    widget.onState?.call(_st);
  }

  /// A swipe of physical seat [phys], in the frame of [view] (who sees the touched surface upright).
  void _swipe(Seat phys, int pointer, Offset p, PointerPhase phase, Seat view) {
    if (isGuide(phys)) return;
    final d = _swipes.feed(pointer, p, phase, view);
    if (d == null || !playing || _st.over) return;
    if (_tut != null) return _tutorialTurn(phys, d);
    _apply(HadV2Action.turn(rulesOf(phys), d));
  }

  /// The field is drawn with rules seat A at the bottom unless [flip]; its points are seen by seat A (or B).
  Seat get _fieldView => flip ? Seat.b : Seat.a;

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
            aspect: _g.w / _g.h,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(size: size, painter: _FieldPainter(this)),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () =>
                  playing ? HalfTouch((local) => local.dy >= size.height / 2 ? Seat.a : Seat.b) : const TurnTouch(null),
              onTable: (p) => _swipe(p.seat, p.pointer, p.local, p.phase, _fieldView),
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
          onNext: tut.waitsForPlayer ? null : _tutorialNext,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final turned = _s.mode == SeatMode.naproti && p == Seat.b;
    // The pad sits in the apron's own frame: turned for B, then the field may be flipped on top.
    final view = (turned != flip) ? Seat.b : Seat.a;
    return Apron(
      turned: turned,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.snake(rulesSeat)!.eaten}',
        toMove: playing,
        guide: isGuide(p),
        hand: isGuide(p)
            ? null
            : SwipePad(
                key: ValueKey('had-pad-${p.id}'),
                onPointer: (id, local, phase) => _swipe(p, id, local, phase, view),
              ),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The field in rules coordinates (A at the bottom), turned 180° when [flip]: grid, food and both snakes.
class _FieldPainter extends CustomPainter {
  _FieldPainter(this.g);

  final _HadGameState g;

  @override
  void paint(Canvas canvas, Size size) {
    final c = g._g;
    final s = g._st;
    final view = WorldView.fit(size, 0, 0, c.w.toDouble(), c.h.toDouble());
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    Rect cell(int x, int y) => Rect.fromPoints(view.p(x, y + 1), view.p(x + 1, y));
    final field = Rect.fromPoints(view.p(0, c.h), view.p(c.w, 0));
    final edge = g._edgeImg, light = g._lightImg, dark = g._darkImg;
    if (edge != null) {
      paintTexture(canvas, edge, field.inflate(4), tileDp: view.k * 4);
    } else {
      canvas.drawRect(field.inflate(4), Paint()..color = const Color(Tokens.colorBoardEdge));
    }
    if (light != null) {
      paintTexture(canvas, light, field, tileDp: view.k * 2);
    } else {
      canvas.drawRect(field, Paint()..color = const Color(Tokens.colorBoardLight));
    }
    final alt = Paint()..color = const Color(Tokens.colorBoardDark).withValues(alpha: 0.25);
    final cells = Path();
    for (var y = 0; y < c.h; y++) {
      for (var x = (y % 2); x < c.w; x += 2) {
        if (dark != null) {
          cells.addRect(cell(x, y));
        } else {
          canvas.drawRect(cell(x, y), alt);
        }
      }
    }
    if (dark != null) paintTexture(canvas, dark, field, tileDp: view.k * 2, path: cells, opacity: 0.3);
    final food = cell(s.food.$1, s.food.$2).center;
    final foodImg = g._foodImg;
    if (foodImg != null) {
      paintProp(canvas, foodImg, Rect.fromCircle(center: food, radius: view.k * 0.48));
    } else {
      canvas.drawCircle(food, view.k * 0.38, Paint()..color = const Color(Tokens.colorCardBall));
    }
    for (final seat in Seat.values) {
      final m = s.snake(seat);
      if (m == null) continue;
      final a = seat == Seat.a;
      final body = Paint()..color = Color(a ? Tokens.colorTeamA : Tokens.colorTeamB);
      final dark = Paint()..color = Color(a ? Tokens.colorTeamADark : Tokens.colorTeamBDark);
      for (var i = m.body.length - 1; i >= 0; i--) {
        final r = cell(m.body[i].$1, m.body[i].$2).deflate(view.k * (i == 0 ? 0.02 : 0.1));
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(view.k * 0.3)), i == 0 ? dark : body);
      }
      final head = g._heads[a ? 0 : 1];
      if (head != null) {
        // The team's figure rides the head, upright for its own seat; a crashed one fades.
        final box = cell(m.head.$1, m.head.$2).inflate(view.k * 0.25);
        paintFigureIn(canvas, head, box, angle: a ? 0 : math.pi, opacity: m.crash ? 0.5 : 1);
      } else {
        _eyes(canvas, cell(m.head.$1, m.head.$2), m.dir, view.k, m.crash);
      }
    }
  }

  /// Two eyes looking along [dir] (rules frame, y up); a crashed snake has them shut.
  void _eyes(Canvas canvas, Rect r, int dir, double k, bool crash) {
    final d = hadDirs[dir];
    final fwd = Offset(d.$1.toDouble(), -d.$2.toDouble());
    final side = Offset(-fwd.dy, fwd.dx);
    for (final sgn in [-1.0, 1.0]) {
      final o = r.center + fwd * (k * 0.18) + side * (k * 0.22 * sgn);
      if (crash) {
        canvas.drawLine(
          o - side * (k * 0.1),
          o + side * (k * 0.1),
          Paint()
            ..color = const Color(Tokens.colorFigurePupil)
            ..strokeWidth = math.max(1.5, k * 0.06),
        );
      } else {
        canvas.drawCircle(o, k * 0.13, Paint()..color = const Color(Tokens.colorFigureEye));
        canvas.drawCircle(o + fwd * (k * 0.05), k * 0.06, Paint()..color = const Color(Tokens.colorFigurePupil));
      }
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}
