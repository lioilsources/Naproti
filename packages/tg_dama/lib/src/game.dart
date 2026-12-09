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

import 'board_painter.dart';
import 'rules.dart';
import 'session.dart';
import 'table_rules.dart';
import 'tutorial.dart';

/// Dáma at the table (specs/games/dama.md): two seats, seesaw, figures, hints, undo, solo guide.
class DamaGame extends StatefulWidget {
  const DamaGame({super.key, required this.setup, required this.onExit, this.onSession, this.skin});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;

  /// Called with each new game session (tests and the Gallery inspect it).
  final void Function(DamaSession session)? onSession;

  @override
  State<DamaGame> createState() => _DamaGameState();
}

class _DamaGameState extends State<DamaGame> with TickerProviderStateMixin, TableShell<DamaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _game.result;
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  String get _loc => locale;

  late DamaSession _game;
  late final Ticker _ticker;
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x51ED),
    tuning: _s.tuning.figures,
    teamOf: (f) => _teamOn(_game.state.board, f as int) ?? _teamOn(_anim?.board, f),
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  final _frame = ValueNotifier<double>(0);
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  ({List<int> path, String text, Seat seat})? _hint;
  Timer? _hintTimer;

  // Move animation: board before the move, the path and when it started.
  ({String board, List<int> path, double t0})? _anim;
  static const _segS = 0.28;
  double _swingT0 = -10;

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
    for (final (team, role) in [(0, Role.pawn), (0, Role.king), (1, Role.pawn), (1, Role.king)]) {
      final sheet = await skin.figure(team, role);
      if (sheet != null) _figurePainter.sheets[(team, role)] = sheet;
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first); // the draw decides who starts (4.7); a rematch lets the other seat start
    _game = DamaSession(
      config: DamaConfig.fromTuning(_s.tuning.games.dama),
      seed: roundSeed,
      fewerA: _fewer(Seat.a),
      fewerB: _fewer(Seat.b),
    );
    _undoAsk = null;
    _hint = null;
    _anim = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      final tut = _tut = TutorialRun(tutorials['dama']!, DamaTutorial(_game.rules), _game.state);
      tutorialActive = true;
      _game.resetTo(tut.state);
      _game.accept = (a) {
        final ok = tut.tryMove(a);
        if (ok) {
          _tutorialMoved = true;
        } else {
          // A wrong try changes nothing: the piece only shakes its head (8.1).
          setState(() => _cues.apply(Direction(cues: [Cue(a.path.first, clip: 'sad')]), _frame.value));
        }
        return ok;
      };
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onSession?.call(_game);
  }

  /// Fér hra (specs/table.md 4.9, dama.md "Průvodce"): men the rules seat [rulesSeat] leaves out because the other
  /// physical seat is helped by 2 or more.
  int _fewer(Seat rulesSeat) {
    final helped = phys(rulesSeat).other;
    return _s.tuning.handicap.board.fewerPieces[handicapEdge(helped)];
  }

  TutorialRun<DamaV2State, DamaV2Action>? _tut;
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
      _play(() => _game.play(a));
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
      if (!tut.done) _game.resetTo(tut.state);
    });
    widget.onSession?.call(_game);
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

  static int? _teamOn(String? board, int sq) => switch (board?[sq]) {
    'a' || 'A' => 0,
    'b' || 'B' => 1,
    _ => null,
  };

  List<int> _piecesOf(String board, Seat seat) => [
    for (var i = 0; i < 32; i++)
      if (board[i].toLowerCase() == seat.id) i,
  ];

  /// Who plays which role of an event (7.3): the piece that moved, the captured ones, both teams.
  RoleCast _cast(GameEvent e, List<int> path) {
    final board = _game.state.board;
    final seat = e.seat ?? Seat.a;
    final actor = path.isEmpty ? const <int>[] : [path.last];
    return {
      'actor': actor,
      'victim': e.type == GameEventType.captured ? e.cells : const [],
      'team_of_actor': _piecesOf(board, seat),
      'team_of_victim': _piecesOf(board, seat.other),
    };
  }

  /// Two neighbouring figures of a team chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final board = _game.state.board;
    final pairs = <(Object, Object)>[];
    for (var i = 0; i < 32; i++) {
      for (var j = i + 1; j < 32; j++) {
        final ti = _teamOn(board, i);
        if (ti == null || ti != _teamOn(board, j)) continue;
        if ((rowOf(i) - rowOf(j)).abs() == 1 && (colOf(i) - colOf(j)).abs() == 1) pairs.add((i, j));
      }
    }
    final d = _director.idle(_frame.value, pairs);
    if (d != null) {
      _cues.apply(d, _frame.value);
      _babble(d);
    }
  }

  /// Figures cued to babble speak in their voice (7.4): men and kings of each team.
  void _babble(Direction d) {
    final board = _game.state.board;
    for (final c in d.cues) {
      final sq = c.figure;
      if (!c.babble || sq is! int) continue;
      final team = _teamOn(board, sq);
      if (team == null) continue;
      final role = board[sq] == board[sq].toUpperCase() ? Role.king : Role.pawn;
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

  Seat? get _physToMove => _game.toMove == null ? null : phys(_game.toMove!);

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
    if (finishIfOver(_game.result != null)) return;
    if (clock.elapsed.inSeconds >= _s.tuning.games.dama.timeCapS) {
      setState(() => shellEvents(_game.timeout()));
      afterMove();
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    swingAndGuide(mover, () => _physToMove, () => _play(() => _game.play(_game.aiMove(rulesOf(mover), _s.aiLevel))));
  }

  void _play(List<GameEvent>? Function() move) {
    final before = _game.state.board;
    final events = move();
    if (events == null) {
      setState(() {});
      return;
    }
    _hint = null;
    final path = _game.lastMove;
    setState(() => _anim = (board: before, path: path, t0: _frame.value));
    _cues.move(path.first, path.last);
    final d = _director.react(events, _frame.value, (e) => _cast(e, path));
    _cues.apply(d, _frame.value);
    _babble(d);
    _s.sound.play('place');
    for (final sfx in d.sfx) {
      _s.sound.play(sfx);
    }
    // The guide comments (8.3) under one limit: the game's events, then the Director's line.
    shellEvents(events);
    final key = d.guideLine == null ? null : guideLineKey(d.guideLine!);
    if (key != null) guideCommentLine(key);
    final ms = (math.max(1, path.length - 1) * _segS * 1000).round() + 120;
    Future.delayed(Duration(milliseconds: ms), () {
      if (!mounted) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  void _onTable(SeatPointer p, DamaView view) {
    if (p.phase != PointerPhase.up && p.phase != PointerPhase.down) return;
    final sq = view.squareAt(p.local, targets: _game.targets, snapCells: _t.snapCells);
    if (sq < 0) return;
    if (p.phase == PointerPhase.down && _game.partial.isNotEmpty && _game.targets.contains(sq)) return;
    if (p.phase == PointerPhase.up && (_game.partial.isEmpty || _game.partial.last == sq)) return;
    _play(() => _game.tap(sq));
  }

  void _askHint(Seat phys) {
    if (!takeHint(phys, _physToMove)) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    _hintTimer?.cancel();
    setState(() => _hint = (path: h.action.path, text: tr(_loc, hintKey(h.reason)), seat: phys));
    guideSpeak(hintKey(h.reason));
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  void _undo(Seat phys, {bool confirmed = false}) {
    if (!_game.canUndo || _anim != null) return;
    final needConfirm = undoNeedsConfirm(phys) && !confirmed;
    if (needConfirm) {
      setState(() => _undoAsk = phys);
      return;
    }
    guideTimer?.cancel();
    setState(() {
      _game.undoFor(rulesOf(phys));
      _undoAsk = null;
    });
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
          final maxDeg = TableProjection.safeDeg(
            Size.square(side),
            side / 8,
            deg: _t.tilt.deg,
            camera: _t.tilt.camera,
            minDp: _t.cellMinTiltedDp,
          );
          seesaw.maxDeg = _s.noSwing ? 0 : maxDeg;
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

  DamaView _view(double side) => DamaView(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final hintPath = _hint?.path ?? const <int>[];
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BoardPainter(
                view: view,
                deg: seesaw.deg,
                thickness: _t.tilt.thickness,
                highlights: phase == TablePhase.play && _anim == null && !isGuide(_physToMove ?? Seat.a)
                    ? (_game.partial.isEmpty ? const <int>{} : _game.targets)
                    : const {},
                selected: hintPath.isNotEmpty ? hintPath : _game.partial,
                lastMove: _game.lastMove,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: PiecesPainter(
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

  List<FigureInstance> _figures(DamaView view) {
    final now = _frame.value;
    final anim = _anim;
    final board = anim?.board ?? _game.state.board;
    final mover = _physToMove;
    final wobbleT = now - _swingT0;
    final wobble = wobbleT < 0.8 ? 0.08 * math.sin(wobbleT * 18) * (0.8 - wobbleT) : 0.0;
    final out = <FigureInstance>[];
    for (var i = 0; i < 32; i++) {
      final ch = board[i];
      if (ch == '.') continue;
      final rulesSeat = ch.toLowerCase() == 'a' ? Seat.a : Seat.b;
      final owner = phys(rulesSeat);
      var at = view.center(i);
      var hop = 0.0, alpha = 1.0;
      if (anim != null) {
        final t = (now - anim.t0) / _segS;
        if (i == anim.path.first) {
          final seg = t.clamp(0, anim.path.length - 1 - 1e-9).toDouble();
          final k = seg.floor();
          final f = seg - k;
          at = Offset.lerp(view.center(anim.path[k]), view.center(anim.path[k + 1]), f)!;
          hop = f;
        } else if (_game.state.board[i] == '.') {
          alpha = (1 - (t - _passedAt(anim.path, i, view))).clamp(0.0, 1.0);
        }
      }
      final screen = view.screen(at);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      final waves = anim == null && mover == owner && wobbleT < 1.2 && i == _game.state.board.indexOf(ch);
      final cue = _cues.at(anim != null && i == anim.path.first ? anim.path.last : i, now);
      out.add(
        FigureInstance(
          team: rulesSeat == Seat.a ? 0 : 1,
          role: ch == ch.toUpperCase() ? Role.king : Role.pawn,
          feet: screen + Offset(0, view.cell * 0.32 * view.projection.depthScale(view.physical(at))),
          scale: view.projection.depthScale(view.physical(at)),
          facing: facing,
          phase: i / 32,
          hop: waves ? (wobbleT / 0.6) % 1 : hop,
          wobble: wobble,
          alpha: alpha,
          clip: cue.clip,
          clipT: cue.clipT,
          bubble: cue.bubble,
          bubbleT: cue.bubbleT,
        ),
      );
    }
    return out;
  }

  /// When (in segments) the moving piece passes over captured square [sq].
  double _passedAt(List<int> path, int sq, DamaView view) {
    final p = view.center(sq);
    for (var k = 0; k + 1 < path.length; k++) {
      final a = view.center(path[k]), b = view.center(path[k + 1]);
      final ab = b - a, ap = p - a;
      final cross = (ab.dx * ap.dy - ab.dy * ap.dx).abs();
      if (cross < 1e-6 && ap.distance <= ab.distance) return k + ap.distance / ab.distance;
    }
    return 0;
  }

  Widget _apron(Seat phys) {
    final tut = _tut;
    if (tut != null && phys == Seat.b) {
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
    final rulesSeat = rulesOf(phys);
    final toMove = phase == TablePhase.play && _physToMove == phys;
    final pieces = countPieces(boardToGtt(_game.state.board), rulesSeat == Seat.a ? 'player' : 'ai');
    final turned = _s.mode == SeatMode.naproti;
    String? notice;
    if (_hint != null && _hint!.seat == phys) {
      notice = _hint!.text;
    } else if (toMove && _game.rules.mustCaptureNow(_game.state)) {
      notice = tr(_loc, MessageKey.damaMustCapture);
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    }
    final asked = _undoAsk != null && _undoAsk != phys;
    return Apron(
      turned: turned && phys == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: phys,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '$pieces',
        toMove: toMove,
        notice: notice,
        guide: isGuide(phys),
        hintsLeft: hintBadge(phys),
        onHint: toMove ? () => _askHint(phys) : null,
        onUndo: phase == TablePhase.play && _tut == null && _game.canUndo && _undoAsk == null ? () => _undo(phys) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
      overlay: asked
          ? ApronQuestion(
              text: tr(_loc, MessageKey.undoConfirm),
              buttonDp: _t.buttonDp,
              onYes: () => _undo(_undoAsk!, confirmed: true),
              onNo: () => setState(() => _undoAsk = null),
            )
          : null,
    );
  }
}
