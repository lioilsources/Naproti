import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'grid.dart';
import 'rules.dart';
import 'session.dart';

/// Čtyři v řadě at the table (specs/games/ctyri.md): the grid lies across, discs slide in from the side,
/// seesaw, hints, undo, solo guide.
class CtyriGame extends StatefulWidget {
  const CtyriGame({super.key, required this.setup, required this.onExit, this.onSession, this.skin});

  /// The world's art; discs are L0 until a pack brings the `pawn` portrait.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;

  /// Called with each new game session (tests and the Gallery inspect it).
  final void Function(CtyriSession session)? onSession;

  @override
  State<CtyriGame> createState() => _CtyriGameState();
}

class _CtyriGameState extends State<CtyriGame> with TickerProviderStateMixin, TableShell<CtyriGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _game.result;
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesCtyri get _g => _s.tuning.games.ctyri;
  String get _loc => locale;

  late CtyriSession _game;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  ({int col, String text, Seat seat})? _hint;
  Timer? _hintTimer;

  /// The disc sliding in: its hole, rules seat and start time.
  ({int hole, Seat seat, double t0})? _anim;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _game = CtyriSession(config: CtyriConfig.fromTuning(_g), seed: roundSeed);
    widget.onSession?.call(_game);
    resetShell(first: first); // the draw decides who starts (4.7); a rematch lets the other seat start
    _undoAsk = null;
    _hint = null;
    _anim = null;
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _game.toMove == null ? null : phys(_game.toMove!);

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_game.result != null)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      setState(_game.timeout);
      afterMove();
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      _play(() => _game.play(_game.aiMove(rulesOf(mover), _s.aiLevel)));
    });
  }

  void _play(List<GameEvent>? Function() move) {
    final events = move();
    if (events == null) return;
    _hint = null;
    final seat = events.first.seat ?? Seat.a;
    setState(() => _anim = (hole: _game.lastCell, seat: seat, t0: _frame.value));
    _s.sound.play('place');
    Future.delayed(Duration(milliseconds: (_g.slideS * 1000).round() + 80), () {
      if (!mounted) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  void _onTable(SeatPointer p, CtyriView view) {
    if (p.phase != PointerPhase.up) return;
    final col = view.colAt(p.local);
    if (col < 0) return;
    _play(() => _game.drop(col));
  }

  void _askHint(Seat phys) {
    if (_anim != null || !takeHint(phys, _physToMove)) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    _hintTimer?.cancel();
    setState(() => _hint = (col: h.action.col, text: tr(_loc, hintKey(h.reason)), seat: phys));
    guideSpeak(hintKey(h.reason));
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  void _undo(Seat phys, {bool confirmed = false}) {
    if (!_game.canUndo || _anim != null) return;
    final needConfirm = _s.mode == SeatMode.naproti && _t.undo.confirm && !confirmed;
    if (needConfirm) {
      setState(() => _undoAsk = phys);
      return;
    }
    guideTimer?.cancel();
    setState(() {
      _game.undoFor(rulesOf(phys));
      _undoAsk = null;
      _hint = null;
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
            side / cols,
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
              touch: () => touchFor(_physToMove, busy: _anim != null || seesaw.swinging),
              onTable: (p) => _onTable(p, _view(side)),
            ),
          );
        },
      ),
    );
  }

  CtyriView _view(double side) => CtyriView(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      return CustomPaint(
        size: Size.square(side),
        painter: CtyriPainter(
          view: view,
          thickness: _t.tilt.thickness,
          board: _game.state.board,
          moving: _moving(view),
          lastHole: _game.lastCell,
          line: _anim == null ? _game.line : const [],
          hintCol: _hint?.col ?? -1,
        ),
      );
    },
  );

  /// The sliding disc: it speeds up towards the grid's bottom like a falling one (t²).
  MovingDisc? _moving(CtyriView view) {
    final a = _anim;
    if (a == null || a.hole < 0) return null;
    final t = ((_frame.value - a.t0) / _g.slideS).clamp(0.0, 1.0);
    final from = view.entry(a.hole % cols), to = view.center(a.hole);
    return (hole: a.hole, seat: a.seat, at: Offset.lerp(from, to, t * t)!);
  }

  Widget _apron(Seat phys) {
    final rulesSeat = rulesOf(phys);
    final toMove = phase == TablePhase.play && _physToMove == phys;
    final discs = rulesSeat.id.allMatches(_game.state.board).length;
    String? notice;
    if (_hint != null && _hint!.seat == phys) {
      notice = _hint!.text;
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    }
    final asked = _undoAsk != null && _undoAsk != phys;
    return Apron(
      turned: _s.mode == SeatMode.naproti && phys == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: phys,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '$discs',
        toMove: toMove,
        notice: notice,
        guide: isGuide(phys),
        hintsLeft: hints[phys],
        onHint: toMove ? () => _askHint(phys) : null,
        onUndo: phase == TablePhase.play && _game.canUndo && _undoAsk == null ? () => _undo(phys) : null,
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
