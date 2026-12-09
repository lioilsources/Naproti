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

import 'helpers.dart';
import 'rules.dart';
import 'tutorial.dart';

/// Halma at the table (specs/games/halma.md): grid board on the seesaw, both teams as pawns, jump chains.
class HalmaGame extends StatefulWidget {
  const HalmaGame({super.key, required this.setup, required this.onExit, this.onState, this.skin, this.junior = false});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(HalmaState state)? onState;

  /// Junior variant: smaller board, fewer pieces (spec "Config").
  final bool junior;

  @override
  State<HalmaGame> createState() => _HalmaGameState();
}

class _HalmaGameState extends State<HalmaGame> with TickerProviderStateMixin, TableShell<HalmaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesHalma get _g => _s.tuning.games.halma;
  double get _hopS => _g.hopMs / 1000;

  final _rules = HalmaRules();
  late HalmaState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x4A1A),
    tuning: _s.tuning.figures,
    teamOf: (f) => switch (_st.board[f as int]) {
      'a' => 0,
      'b' => 1,
      _ => null,
    },
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  final List<HalmaState> _history = [];
  int _selected = -1;
  List<int> _last = const [];
  ({String board, List<int> path, double t0})? _anim;
  ({HalmaAction action, String text, Seat seat})? _hint;
  Timer? _hintTimer;
  Seat? _undoAsk; // physical seat waiting for the other's yes
  double _swingT0 = -10;

  int get _n => _st.config.size;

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

  /// Pawns with art in the world pack (L1/L2, 7.1); the rest stay L0.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.pawn);
      if (sheet != null) _figurePainter.sheets[(team, Role.pawn)] = sheet;
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init(halmaConfig(_g, junior: widget.junior), roundSeed);
    resetShell(first: first);
    _history.clear();
    _selected = -1;
    _last = const [];
    _anim = null;
    _hint = null;
    _undoAsk = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['halma']!, HalmaTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<HalmaState, HalmaAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _anim != null) return;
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

  /// Neighbouring pieces of one team chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final d = _director.idle(_frame.value, neighbourPairs(_st));
    if (d == null) return;
    _cues.apply(d, _frame.value);
    for (final c in d.cues) {
      final sq = c.figure;
      if (!c.babble || sq is! int || _st.board[sq] == '.') continue;
      final team = _st.board[sq] == 'a' ? 0 : 1;
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(team, Role.pawn, voices) ?? roleVoice(Role.pawn, voices), sq);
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
    if (finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const HalmaAction.timeout());
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(HalmaAction a) {
    final prev = _st;
    final next = _rules.apply(_st, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      _selected = -1;
      _hint = null;
      afterMove();
      return;
    }
    _history.add(prev);
    shellEvents(_rules.events(prev, a, next));
    _show(prev, a, next, then: afterMove);
  }

  /// Shows [a] from [prev] to [next]: the piece hops along its path, then [then] (the game flow, or the tutorial).
  void _show(HalmaState prev, HalmaAction a, HalmaState next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _selected = -1;
    _hint = null;
    final path = HalmaRules.path(prev, a.from, a.to);
    setState(() {
      _last = path;
      _anim = (board: prev.board, path: path, t0: _frame.value);
    });
    _cues.move(a.from, a.to);
    _s.sound.play('place');
    final d = _director.react(_rules.events(prev, a, _st), _frame.value, (e) {
      final seat = e.seat ?? a.by!;
      return {
        'actor': seat == a.by ? [a.to] : const [],
        'team_of_actor': _st.piecesOf(seat),
        'team_of_victim': _st.piecesOf(seat.other),
      };
    });
    _cues.apply(d, _frame.value);
    // The Director's guide line goes under the comment gap (8.3).
    final line = d.guideLine == null ? null : guideLineKey(d.guideLine!);
    if (line != null && _tut == null) guideCommentLine(line);
    Future.delayed(Duration(milliseconds: _g.hopMs * (path.length - 1) + 60), () {
      if (!mounted) return;
      setState(() => _anim = null);
      then();
    });
  }

  Set<int> get _targets => _selected < 0
      ? const {}
      : {
          for (final a in _rules.legalActions(_st, _st.turn))
            if (a.from == _selected) a.to,
        };

  void _onTable(SeatPointer p, GridBoardView view) {
    if (p.phase != PointerPhase.down) return;
    final targets = _targets;
    final sq = view.cellAt(p.local, targets: targets, snapCells: _t.snapCells);
    if (sq < 0) return;
    final tut = _tut;
    if (tut != null && targets.contains(sq)) {
      final before = _st;
      final a = HalmaAction(_st.turn, _selected, sq);
      if (tut.tryMove(a)) {
        _show(
          before,
          a,
          tut.state,
          then: () => Future.delayed(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null),
        );
      } else {
        // A wrong try changes nothing: the piece only shakes its head (8.1).
        setState(() {
          _cues.apply(Direction(cues: [Cue(_selected, clip: 'sad')]), _frame.value);
          _selected = -1;
        });
      }
      return;
    }
    if (targets.contains(sq)) {
      _apply(HalmaAction(_st.turn, _selected, sq));
      return;
    }
    final own = _rules.legalActions(_st, _st.turn).any((a) => a.from == sq);
    setState(() => _selected = own ? sq : -1);
  }

  void _askHint(Seat p) {
    if (_anim != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(roundSeed ^ _st.plies, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (action: a, text: tr(locale, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  /// Takes back moves until it is [p]'s turn again (one ply in naproti, two in solo).
  void _undo(Seat p, {bool confirmed = false}) {
    if (_history.isEmpty || _anim != null) return;
    if (undoNeedsConfirm(p) && !confirmed) {
      setState(() => _undoAsk = p);
      return;
    }
    guideTimer?.cancel();
    final seat = rulesOf(p);
    setState(() {
      while (_history.isNotEmpty) {
        _st = _history.removeLast();
        if (_st.turn == seat) break;
      }
      _undoAsk = null;
      _selected = -1;
      _last = const [];
    });
    widget.onState?.call(_st);
    afterMove();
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
                  side / _n,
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
    _n,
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
                lastMove: _last,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: HalmaGoalPainter(view: view, geo: _st.geo),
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
      final rulesSeat = Seat.fromId(ch);
      var at = view.center(i);
      var hop = 0.0;
      final moving = anim != null && i == anim.path.first;
      if (moving) (at, hop) = pathPoint(view, anim.path, (now - anim.t0) / _hopS);
      final stand = view.stand(at);
      final cue = _cues.at(moving ? anim.path.last : i, now);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(phys(rulesSeat));
      out.add(
        FigureInstance(
          team: rulesSeat == Seat.a ? 0 : 1,
          role: Role.pawn,
          feet: stand.feet,
          scale: stand.scale,
          facing: facing,
          phase: i / board.length,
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
    final asked = _undoAsk != null && _undoAsk != p;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${HalmaRules.homeCount(_st, rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onUndo: phase == TablePhase.play && _tut == null && _history.isNotEmpty && _undoAsk == null && !isGuide(p)
            ? () => _undo(p)
            : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
      overlay: asked
          ? ApronQuestion(
              text: tr(locale, MessageKey.undoConfirm),
              buttonDp: _t.buttonDp,
              onYes: () => _undo(_undoAsk!, confirmed: true),
              onNo: () => setState(() => _undoAsk = null),
            )
          : null,
    );
  }
}
