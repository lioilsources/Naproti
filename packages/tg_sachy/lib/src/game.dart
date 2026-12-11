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

import 'figures.dart';
import 'rules.dart';
import 'tutorial.dart';

/// Šachy at the table (specs/games/sachy.md): checker board on the seesaw, the pieces as Farma figures.
class SachyGame extends StatefulWidget {
  const SachyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin, this.junior = false});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(SachyState state)? onState;

  /// Small chess on 5 × 6 squares.
  final bool junior;

  @override
  State<SachyGame> createState() => _SachyGameState();
}

class _SachyGameState extends State<SachyGame> with TickerProviderStateMixin, TableShell<SachyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;

  static const _moveS = 0.32;

  final _rules = SachyRules();
  late SachyState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x51ED),
    tuning: _s.tuning.figures,
    teamOf: (f) {
      final ch = _st.board[f as int];
      return ch == '.' ? null : teamOf(ch);
    },
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  int _selected = -1;
  ({int from, int to})? _last;

  /// The board before the move and the pieces gliding (two for castling).
  ({String board, List<(int, int)> moves, double t0})? _anim;
  ({SachyAction action, String text, Seat seat})? _hint;
  Timer? _hintTimer;
  double _swingT0 = -10;

  /// Games won per physical seat in this match.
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
    for (final team in [0, 1]) {
      for (final role in chessRoles) {
        final sheet = await skin.figure(team, role);
        if (sheet != null) _figurePainter.sheets[(team, role)] = sheet;
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first); // the draw decides who plays white (4.7); the rules seats follow from it
    final g = _s.tuning.games.sachy;
    final fewerA = _fewer(Seat.a), fewerB = _fewer(Seat.b);
    _st = _rules.init({
      'junior': widget.junior,
      'aiDepth': g.aiDepth,
      'aiErrorPct': g.aiErrorPct,
      'aiNodes': g.aiNodes,
      'drawHalfmoves': g.drawHalfmoves,
      if (fewerA > 0 || fewerB > 0) 'start': oddsStart(junior: widget.junior, fewerA: fewerA, fewerB: fewerB),
    }, roundSeed);
    _selected = -1;
    _last = null;
    _anim = null;
    _hint = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen && !widget.junior) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw. Full board only.
      final tut = _tut = TutorialRun(tutorials['sachy']!, SachyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = tut.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Fér hra (specs/table.md 4.9, sachy.md "Průvodce"): pieces the rules seat [rulesSeat] starts without because
  /// the other physical seat is helped by 2 or more.
  int _fewer(Seat rulesSeat) {
    final helped = phys(rulesSeat).other;
    return _s.tuning.handicap.board.fewerPieces[handicapEdge(helped)];
  }

  TutorialRun<SachyState, SachyAction>? _tut;
  bool _tutorialSeen = false;
  bool _tutorialMoved = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _anim != null) return;
      final a = tut.adapter.demo(tut.step.demo, tut.state);
      tut.playDemo();
      _apply(a);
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
      _tutorialMoved = false;
      _start(first: true);
    });
  }

  List<int> _piecesOf(Seat seat) => [
    for (var i = 0; i < _st.board.length; i++)
      if (_st.board[i] != '.' && teamOf(_st.board[i]) == (seat == Seat.a ? 0 : 1)) i,
  ];

  /// Neighbouring pawns chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final w = _st.w;
    final pairs = <(Object, Object)>[
      for (var i = 0; i + 1 < _st.board.length; i++)
        if (i % w + 1 < w && _st.board[i].toLowerCase() == 'p' && _st.board[i + 1] == _st.board[i]) (i, i + 1),
    ];
    final d = _director.idle(_frame.value, pairs);
    if (d != null) {
      _cues.apply(d, _frame.value);
      _babble(d);
    }
  }

  /// Figures cued to babble speak in their voice (7.4).
  void _babble(Direction d) {
    for (final c in d.cues) {
      final sq = c.figure;
      if (!c.babble || sq is! int || _st.board[sq] == '.') continue;
      final ch = _st.board[sq];
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(teamOf(ch), roleOf(ch), voices) ?? roleVoice(roleOf(ch), voices), sq);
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
    if (!mounted) return;
    if (_tut != null) {
      // The player did what the step asked: praise, then the next step.
      if (_tutorialMoved) {
        _tutorialMoved = false;
        Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
      }
      return;
    }
    if (finishIfOver(_st.over)) {
      final w = resignedWinner ?? (_st.winner == null ? null : phys(_st.winner!));
      if (w != null) _wins[w] = _wins[w]! + 1;
      return;
    }
    if (clock.elapsed.inSeconds >= _s.tuning.games.sachy.timeCapS) {
      _apply(const SachyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(SachyAction a) {
    final prev = _st;
    _st = _rules.apply(_st, a);
    widget.onState?.call(_st);
    _selected = -1;
    _hint = null;
    if (a.by == null) {
      afterMove();
      return;
    }
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    final moved = events.first.cells;
    setState(() {
      _last = (from: a.from, to: a.to);
      _anim = (
        board: prev.board,
        moves: [for (var k = 0; k + 1 < moved.length; k += 2) (moved[k], moved[k + 1])],
        t0: _frame.value,
      );
    });
    _cues.move(a.from, a.to);
    _s.sound.play('place');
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

  void _onTable(SeatPointer p, GridBoardView view) {
    if (p.phase != PointerPhase.down) return;
    final sq = view.cellAt(p.local, targets: _targets, snapCells: _t.snapCells);
    if (sq < 0) return;
    if (_targets.contains(sq)) {
      final a = SachyAction(_st.turn, _selected, sq);
      final tut = _tut;
      if (tut != null) {
        if (!tut.tryMove(a)) {
          // A wrong try changes nothing: the piece only shakes its head (8.1).
          setState(() {
            _selected = -1;
            _cues.apply(Direction(cues: [Cue(a.from, clip: 'sad')]), _frame.value);
          });
          return;
        }
        _tutorialMoved = true;
      }
      _apply(a);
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
                  side / _st.h,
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
                  ? TurnTouch(_tut!.waitsForPlayer && _anim == null && !_tutorialMoved ? Seat.a : null)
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
    _st.h,
    cols: _st.w,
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
    final t = anim == null ? 1.0 : ((now - anim.t0) / _moveS).clamp(0.0, 1.0);
    final out = <FigureInstance>[];
    for (var i = 0; i < board.length; i++) {
      final ch = board[i];
      if (ch == '.') continue;
      final team = teamOf(ch);
      final owner = phys(team == 0 ? Seat.a : Seat.b);
      var at = view.center(i);
      var hop = 0.0;
      var cueAt = i;
      for (final (from, to) in anim?.moves ?? const <(int, int)>[]) {
        if (i != from) continue;
        at = Offset.lerp(view.center(from), view.center(to), t)!;
        hop = t;
        cueAt = to;
      }
      final stand = view.stand(at);
      final cue = _cues.at(cueAt, now);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      out.add(
        FigureInstance(
          team: team,
          role: roleOf(ch),
          feet: stand.feet,
          scale: stand.scale * sizeOf(ch),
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
    final check = toMove && _st.pos.inCheck;
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : (check ? tr(locale, MessageKey.sachyCheck) : (toMove ? tr(locale, MessageKey.yourTurn) : null));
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
