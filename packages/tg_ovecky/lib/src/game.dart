import 'dart:async';
import 'dart:math' as math;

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

/// Ovečky a vlk at the table (specs/games/ovecky.md): checker board on the seesaw, sheep and wolf as figures.
class OveckyGame extends StatefulWidget {
  const OveckyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(OveckyState state)? onState;

  @override
  State<OveckyGame> createState() => _OveckyGameState();
}

class _OveckyGameState extends State<OveckyGame> with TickerProviderStateMixin, TableShell<OveckyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;

  static const _moveS = 0.32;

  final _rules = OveckyRules();
  late OveckyState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x51ED),
    tuning: _s.tuning.figures,
    teamOf: (f) => switch (_st.board[f as int]) {
      's' => 0,
      'w' => 1,
      _ => null,
    },
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  int _selected = -1;
  ({int from, int to})? _last;
  ({String board, int from, int to, double t0})? _anim;
  ({OveckyAction action, String text, Seat seat})? _hint;
  Timer? _hintTimer;
  double _swingT0 = -10;

  /// Games won per physical seat in this match (two games with swapped roles, spec "Naproti").
  final Map<Seat, int> _wins = {Seat.a: 0, Seat.b: 0};

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      _idle();
    })..start();
    _start(first: true);
    _loadSkin();
  }

  /// Figures with art in the world pack (L1/L2, 7.1); the rest stay L0.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final (team, role) in [(0, Role.pawn), (1, Role.heavy)]) {
      final sheet = await skin.figure(team, role);
      if (sheet != null) _figurePainter.sheets[(team, role)] = sheet;
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    final g = _s.tuning.games.ovecky;
    _st = _rules.init({
      'aiDepth': g.aiDepth,
      'aiErrorPct': g.aiErrorPct,
      'aiNodes': g.aiNodes,
      'fastPlies': g.fastPlies,
    }, roundSeed);
    resetShell(first: first);
    _selected = -1;
    _last = null;
    _anim = null;
    _hint = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['ovecky']!, OveckyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<OveckyState, OveckyAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _anim != null) return;
      final before = tut.state;
      final a = tut.playDemo();
      _animate(before, tut.state, a, then: () {});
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
      _last = null;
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

  List<int> _piecesOf(Seat seat) => [
    for (var i = 0; i < 64; i++)
      if (_st.board[i] == (seat == Seat.a ? 's' : 'w')) i,
  ];

  /// Neighbouring sheep chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final sheep = _piecesOf(Seat.a);
    final pairs = <(Object, Object)>[
      for (final i in sheep)
        for (final j in sheep)
          if (i < j && (rowOf(i) - rowOf(j)).abs() <= 1 && (colOf(i) - colOf(j)).abs() == 2) (i, j),
    ];
    final d = _director.idle(_frame.value, pairs);
    if (d != null) {
      _cues.apply(d, _frame.value);
      _babble(d);
    }
  }

  /// Figures cued to babble speak in their voice (7.4): sheep and the wolf.
  void _babble(Direction d) {
    for (final c in d.cues) {
      final sq = c.figure;
      if (!c.babble || sq is! int) continue;
      final ch = _st.board[sq];
      if (ch != 's' && ch != 'w') continue;
      final (team, role) = ch == 's' ? (0, Role.pawn) : (1, Role.heavy);
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(team, role, voices) ?? roleVoice(role, voices), sq);
    }
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _ticker.dispose();
    _sprites.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  @override
  void afterMove() {
    if (!mounted || _tut != null) return;
    if (finishIfOver(_st.over)) {
      final w = resignedWinner ?? (_st.winner == null ? null : phys(_st.winner!));
      if (w != null) _wins[w] = _wins[w]! + 1;
      return;
    }
    if (clock.elapsed.inSeconds >= _s.tuning.games.ovecky.timeCapS) {
      _apply(const OveckyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(OveckyAction a) {
    final prev = _st;
    final before = _st.board;
    _st = _rules.apply(_st, a);
    widget.onState?.call(_st);
    _selected = -1;
    _hint = null;
    if (a.by == null) {
      afterMove();
      return;
    }
    setState(() {
      _last = (from: a.from, to: a.to);
      _anim = (board: before, from: a.from, to: a.to, t0: _frame.value);
    });
    _cues.move(a.from, a.to);
    _s.sound.play('place');
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    _cues.apply(
      _director.react(events, _frame.value, (e) {
        final seat = e.seat ?? a.by!;
        return {
          'actor': seat == a.by ? [a.to] : const [],
          'team_of_actor': _piecesOf(seat),
          'team_of_victim': _piecesOf(seat.other),
        };
      }),
      _frame.value,
    );
    Future.delayed(Duration(milliseconds: (_moveS * 1000).round() + 60), () {
      if (!mounted) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  Set<int> get _targets => _selected < 0
      ? const {}
      : {
          for (final a in _rules.legalActions(_st, _st.turn))
            if (a.from == _selected) a.to,
        };

  /// Moves a piece on screen from [before] to [after] without the game flow (tutorial).
  void _animate(OveckyState before, OveckyState after, OveckyAction a, {required VoidCallback then}) {
    setState(() {
      _st = after;
      _last = (from: a.from, to: a.to);
      _anim = (board: before.board, from: a.from, to: a.to, t0: _frame.value);
    });
    _cues.move(a.from, a.to);
    widget.onState?.call(_st);
    Future.delayed(Duration(milliseconds: (_moveS * 1000).round() + 60), () {
      if (!mounted) return;
      setState(() => _anim = null);
      then();
    });
  }

  void _onTable(SeatPointer p, GridBoardView view) {
    if (p.phase != PointerPhase.down) return;
    final sq = view.cellAt(p.local, targets: _targets, snapCells: _t.snapCells);
    if (sq < 0) return;
    final tut = _tut;
    if (tut != null && _targets.contains(sq)) {
      final before = _st;
      final a = OveckyAction(_st.turn, _selected, sq);
      _selected = -1;
      if (tut.tryMove(a)) {
        _cues.apply(
          Direction(
            cues: [Cue(a.from, clip: 'cheer', bubble: 'star')],
          ),
          _frame.value,
        );
        _animate(before, tut.state, a, then: () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
      } else {
        // A wrong try changes nothing: the piece only shakes its head (8.1).
        setState(() => _cues.apply(Direction(cues: [Cue(a.from, clip: 'sad')]), _frame.value));
      }
      return;
    }
    if (_targets.contains(sq)) {
      _apply(OveckyAction(_st.turn, _selected, sq));
      return;
    }
    final own = _rules.legalActions(_st, _st.turn).any((a) => a.from == sq);
    setState(() => _selected = own ? sq : -1);
  }

  void _askHint(Seat p) {
    if (_anim != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.plies, seat));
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
                  side / oveckySide,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: _table(side),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && _anim == null ? Seat.a : null)
                  : touchFor(_physToMove, busy: _anim != null || seesaw.swinging),
              onTable: (p) => _onTable(p, _view(side)),
            ),
          );
        },
      ),
    );
  }

  GridBoardView _view(double side) => GridBoardView(
    side,
    oveckySide,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final hint = _hint?.action;
      final mine = playing && _anim == null && !isGuide(_physToMove ?? Seat.a);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: CheckerBoardPainter(
                view: view,
                thickness: _t.tilt.thickness,
                highlights: mine ? _targets : const {},
                selected: hint != null && hint.by != null ? [hint.from, hint.to] : [if (_selected >= 0) _selected],
                lastMove: _last == null ? const [] : [_last!.from, _last!.to],
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FiguresLayer(
                figures: _figures(view),
                painter: _figurePainter,
                timeS: _frame.value,
                heightDp: view.cell * 0.95,
              ),
            ),
          ),
        ],
      );
    },
  );

  List<FigureInstance> _figures(GridBoardView view) {
    final now = _frame.value;
    final anim = _anim;
    final board = anim?.board ?? _st.board;
    final mover = _physToMove;
    final wobbleT = now - _swingT0;
    final wobble = wobbleT < 0.8 ? 0.08 * math.sin(wobbleT * 18) * (0.8 - wobbleT) : 0.0;
    final out = <FigureInstance>[];
    for (var i = 0; i < board.length; i++) {
      final ch = board[i];
      if (ch == '.') continue;
      final rulesSeat = ch == 's' ? Seat.a : Seat.b;
      final owner = phys(rulesSeat);
      var at = view.center(i);
      var hop = 0.0;
      if (anim != null && i == anim.from) {
        final t = ((now - anim.t0) / _moveS).clamp(0.0, 1.0);
        at = Offset.lerp(view.center(anim.from), view.center(anim.to), t)!;
        hop = t;
      }
      final stand = view.stand(at);
      final cue = _cues.at(anim != null && i == anim.from ? anim.to : i, now);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      out.add(
        FigureInstance(
          team: rulesSeat == Seat.a ? 0 : 1,
          role: ch == 's' ? Role.pawn : Role.heavy,
          feet: stand.feet,
          scale: stand.scale * (ch == 'w' ? 1.15 : 1),
          facing: facing,
          phase: i / 64,
          hop: hop,
          wobble: wobble,
          clip: cue.clip,
          clipT: cue.clipT,
          bubble: cue.bubble,
          bubbleT: cue.bubbleT,
        ),
      );
    }
    return out;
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
          onNext: _anim == null && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final notice = _hint != null && _hint!.seat == p ? _hint!.text : (toMove ? tr(locale, MessageKey.yourTurn) : null);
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
