import 'dart:async';
import 'dart:math' as math;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board_painter.dart';
import 'rules.dart';
import 'session.dart';
import 'table_rules.dart';

enum _Phase { draw, play, result }

/// Dáma at the table (specs/games/dama.md): two seats, seesaw, figures, hints, undo, solo guide.
class DamaGame extends StatefulWidget {
  const DamaGame({super.key, required this.setup, required this.onExit, this.onSession});

  final TableSetup setup;
  final VoidCallback onExit;

  /// Called with each new game session (tests and the Gallery inspect it).
  final void Function(DamaSession session)? onSession;

  @override
  State<DamaGame> createState() => _DamaGameState();
}

class _DamaGameState extends State<DamaGame> with TickerProviderStateMixin {
  TableSetup get _s => widget.setup;
  TuningTable get _t => _s.tuning.table;
  String get _loc => _s.locale;

  late DamaSession _game;
  late final SeesawController _seesaw;
  late final Ticker _ticker;
  late final AppLifecycleListener _life;
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  final _frame = ValueNotifier<double>(0);
  final _clock = Stopwatch();

  _Phase _phase = _Phase.draw;
  bool _paused = false;
  late bool _flip;
  int _round = 0;
  Seat? _resignedWinner;
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  final Map<Seat, int> _hints = {};
  ({List<int> path, String text, Seat seat})? _hint;
  Timer? _aiTimer, _hintTimer;

  // Move animation: board before the move, the path and when it started.
  ({String board, List<int> path, double t0})? _anim;
  static const _segS = 0.28;
  double _swingT0 = -10;

  @override
  void initState() {
    super.initState();
    _seesaw = SeesawController(this, maxDeg: 0, swingMs: _t.tilt.swingMs, bounce: _t.tilt.bounce);
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _life = AppLifecycleListener(onHide: () => _setPaused(true));
    _newGame(first: true);
  }

  void _newGame({bool first = false}) {
    final seed = _s.seed + _round;
    _game = DamaSession(config: DamaConfig.fromTuning(_s.tuning.games.dama), seed: seed);
    widget.onSession?.call(_game);
    // The draw decides who starts (4.7); a rematch lets the other seat start.
    _flip = first ? Prng(seed).nextInt(2) == 1 : !_flip;
    _phase = _Phase.draw;
    _resignedWinner = null;
    _undoAsk = null;
    _hint = null;
    _anim = null;
    for (final s in Seat.values) {
      _hints[s] = _t.hintsPerGame;
    }
    _clock
      ..reset()
      ..stop();
    _seesaw.swingTo(null, animate: false);
  }

  @override
  void dispose() {
    _aiTimer?.cancel();
    _hintTimer?.cancel();
    _ticker.dispose();
    _life.dispose();
    _seesaw.dispose();
    _sprites.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat _phys(Seat rulesSeat) => _flip ? rulesSeat.other : rulesSeat;
  Seat _rulesOf(Seat phys) => _flip ? phys.other : phys;
  bool _isGuide(Seat phys) => _s.mode == SeatMode.solo && phys == Seat.b;
  Seat? get _physToMove => _game.toMove == null ? null : _phys(_game.toMove!);

  void _setPaused(bool p) {
    if (_phase != _Phase.play || _paused == p) return;
    setState(() => _paused = p);
    if (p) {
      _clock.stop();
      _aiTimer?.cancel();
      _seesaw.swingTo(null);
    } else {
      _clock.start();
      _afterMove();
    }
  }

  void _startPlay() {
    setState(() => _phase = _Phase.play);
    _clock.start();
    _afterMove();
  }

  /// After a move (or the draw): swing to the seat to move, let the guide play, or end the game.
  void _afterMove() {
    if (!mounted) return;
    if (_game.result != null || _resignedWinner != null) {
      _clock.stop();
      _seesaw.swingTo(null);
      setState(() => _phase = _Phase.result);
      return;
    }
    if (_clock.elapsed.inSeconds >= _s.tuning.games.dama.timeCapS) {
      setState(_game.timeout);
      _afterMove();
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    _seesaw.swingTo(_s.noSwing ? null : mover).then((_) {
      if (!mounted || _paused || _phase != _Phase.play || !_isGuide(mover)) return;
      _aiTimer = Timer(Duration(milliseconds: _s.tuning.ai.thinkMs), () {
        if (!mounted || _paused || _physToMove != mover) return;
        _play(() => _game.play(_game.aiMove(_rulesOf(mover), _s.aiLevel)));
      });
    });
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
    final ms = (math.max(1, path.length - 1) * _segS * 1000).round() + 120;
    Future.delayed(Duration(milliseconds: ms), () {
      if (!mounted) return;
      setState(() => _anim = null);
      _afterMove();
    });
  }

  TableTouch _touch() {
    final mover = _physToMove;
    if (_phase != _Phase.play || _paused || _anim != null || _seesaw.swinging || mover == null || _isGuide(mover)) {
      return const TurnTouch(null);
    }
    return TurnTouch(mover);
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
    if (_physToMove != phys || (_hints[phys] ?? 0) <= 0) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    _hintTimer?.cancel();
    setState(() {
      _hints[phys] = _hints[phys]! - 1;
      _hint = (path: h.action.path, text: tr(_loc, _hintKey(h.reason)), seat: phys);
    });
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  void _undo(Seat phys, {bool confirmed = false}) {
    if (!_game.canUndo || _anim != null) return;
    final needConfirm = _s.mode == SeatMode.naproti && _t.undo.confirm && !confirmed;
    if (needConfirm) {
      setState(() => _undoAsk = phys);
      return;
    }
    _aiTimer?.cancel();
    setState(() {
      _game.undoFor(_rulesOf(phys));
      _undoAsk = null;
    });
    _afterMove();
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
          _seesaw.maxDeg = _s.noSwing ? 0 : maxDeg;
          return Stack(
            children: [
              Positioned.fromRect(rect: layout.table, child: _table(side)),
              Positioned.fromRect(rect: layout.apronB, child: _apron(Seat.b)),
              Positioned.fromRect(rect: layout.apronA, child: _apron(Seat.a)),
              Positioned.fill(
                child: SeatPointerRouter(layout: layout, touch: _touch, onTable: (p) => _onTable(p, _view(side))),
              ),
              if (_phase == _Phase.draw)
                Positioned.fill(
                  child: DrawOverlay(start: _phys(Seat.a), ms: _t.draw.arrowMs, onDone: _startPlay, locale: _loc),
                ),
              if (_paused)
                Positioned.fill(
                  child: PauseOverlay(
                    locale: _loc,
                    buttonDp: _t.buttonDp,
                    puppets: _s.mode != SeatMode.naproti,
                    onResume: () => _setPaused(false),
                    onGiveUp: (seat) {
                      setState(() {
                        _paused = false;
                        _resignedWinner = seat.other;
                      });
                      _afterMove();
                    },
                  ),
                ),
              if (_phase == _Phase.result) Positioned.fill(child: _resultOverlay()),
            ],
          );
        },
      ),
    );
  }

  DamaView _view(double side) => DamaView(
    side,
    flip: _flip,
    projection: TableProjection(Size.square(side), deg: _seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([_seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final hintPath = _hint?.path ?? const <int>[];
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BoardPainter(
                view: view,
                deg: _seesaw.deg,
                thickness: _t.tilt.thickness,
                highlights: _phase == _Phase.play && _anim == null && !_isGuide(_physToMove ?? Seat.a)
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
      final owner = _phys(rulesSeat);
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
    final rulesSeat = _rulesOf(phys);
    final toMove = _phase == _Phase.play && _physToMove == phys;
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
        guide: _isGuide(phys),
        hintsLeft: _hints[phys],
        onHint: toMove ? () => _askHint(phys) : null,
        onUndo: _phase == _Phase.play && _game.canUndo && _undoAsk == null ? () => _undo(phys) : null,
        onPause: _phase == _Phase.play ? () => _setPaused(true) : null,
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

  Widget _resultOverlay() {
    final r = _game.result;
    final winner = _resignedWinner ?? (r?.winner == null ? null : _phys(r!.winner!));
    final solo = _s.mode == SeatMode.solo;
    return ResultOverlay(
      locale: _loc,
      buttonDp: _t.buttonDp,
      winner: winner,
      puppets: _s.mode != SeatMode.naproti,
      stars: solo && !_flip && _resignedWinner == null ? r?.stars : null,
      onRematch: () => setState(() {
        _round++;
        _newGame();
      }),
      onOther: widget.onExit,
    );
  }
}

MessageKey _hintKey(HintReason r) => switch (r) {
  HintReason.capture => MessageKey.hintCapture,
  HintReason.block => MessageKey.hintBlock,
  HintReason.threat => MessageKey.hintThreat,
  HintReason.safe => MessageKey.hintSafe,
  HintReason.develop => MessageKey.hintDevelop,
  HintReason.score => MessageKey.hintScore,
  HintReason.risk => MessageKey.hintRisk,
  HintReason.generic => MessageKey.hintGeneric,
};
