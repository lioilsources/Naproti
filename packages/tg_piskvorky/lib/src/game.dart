import 'dart:async';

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

/// Piškvorky at the table (specs/games/piskvorky.md): squared paper on the seesaw, team tokens, hints, undo,
/// solo guide. The board side follows the smallest touch target (4.1): `size` when its cells fit, else
/// `size_phone`; the junior variant is `size_junior` with `line_junior` in a row.
class PiskvorkyGame extends StatefulWidget {
  const PiskvorkyGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.skin,
    this.junior = false,
    this.size,
    this.onSession,
  });

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art; stones are drawn by code (L0), so it is not read yet.
  final Skin? skin;

  /// Junior variant: small board, shorter line.
  final bool junior;

  /// Board side override (tests, Gallery); default by the touch-size rule above.
  final int? size;

  /// Called with each new game session (tests and the Gallery inspect it).
  final void Function(PiskvorkySession session)? onSession;

  @override
  State<PiskvorkyGame> createState() => _PiskvorkyGameState();
}

class _PiskvorkyGameState extends State<PiskvorkyGame> with TickerProviderStateMixin, TableShell<PiskvorkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _game.result;
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPiskvorky get _g => _s.tuning.games.piskvorky;
  String get _loc => locale;

  late PiskvorkySession _game;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  int? _size;
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  ({int cell, String text, Seat seat})? _hint;
  Timer? _hintTimer, _dropTimer;
  double _dropT0 = -10;
  bool _dropping = false;

  static const _dropS = 0.22;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size != null) return;
    _size = widget.junior ? _g.sizeJunior : widget.size ?? _deviceSize(MediaQuery.of(context));
    _start(first: true);
  }

  /// `size` when its cells keep `cell_min_dp` on this table, else the phone board (4.1).
  int _deviceSize(MediaQueryData mq) {
    final side = TableLayout.compute(
      mq.size,
      topInset: mq.padding.top,
      bottomInset: mq.padding.bottom,
      apronMin: _t.apronMinDp,
      puppets: _s.mode == SeatMode.loutky,
    ).table.width;
    return side / _g.size >= _t.cellMinDp ? _g.size : _g.sizePhone;
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first); // the draw decides who starts (4.7); a rematch lets the other seat start
    final cfg = PiskvorkyConfig.fromTuning(_s.tuning.games.piskvorky);
    _game = PiskvorkySession(
      config: PiskvorkyConfig(
        size: _size!,
        aiErrorPct: cfg.aiErrorPct,
        defensePct: cfg.defensePct,
        fastMoves: cfg.fastMoves,
      ),
      seed: roundSeed,
      line: widget.junior ? _g.lineJunior : gttLine,
    );
    _undoAsk = null;
    _hint = null;
    _dropping = false;
    if (_s.tutorial && !_tutorialSeen && !widget.junior && _size! >= tutorialSide) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw. Five in a row only.
      final tut = _tut = TutorialRun(tutorials['piskvorky']!, PiskvorkyTutorial(_game.rules), _game.state);
      tutorialActive = true;
      _game.resetTo(tut.state);
      // A wrong try changes nothing (8.1): the stone is not placed.
      _game.accept = (a) => _tutorialMoved = tut.tryMove(a);
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onSession?.call(_game);
  }

  TutorialRun<PiskvorkyV2State, PiskvorkyV2Action>? _tut;
  bool _tutorialSeen = false;
  bool _tutorialMoved = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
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

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _dropTimer?.cancel();
    _ticker.dispose();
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
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      setState(() => shellEvents(_game.timeout()));
      afterMove();
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _physToMove, () => _play(() => _game.play(_game.aiMove(rulesOf(mover), _s.aiLevel))));
  }

  void _play(List<GameEvent>? Function() move) {
    final events = move();
    if (events == null) {
      setState(() {});
      return;
    }
    _hint = null;
    shellEvents(events); // the guide comments (8.3)
    _s.sound.play('place');
    if (events.any((e) => e.type == GameEventType.blocked || e.type == GameEventType.nearWin)) {
      _s.sound.play('capture');
    }
    setState(() {
      _dropT0 = _frame.value;
      _dropping = true;
    });
    _dropTimer?.cancel();
    _dropTimer = Timer(Duration(milliseconds: (_dropS * 1000).round() + 80), () {
      if (!mounted) return;
      setState(() => _dropping = false);
      afterMove();
    });
  }

  void _onTable(SeatPointer p, GridBoardView view) {
    if (p.phase != PointerPhase.down) return;
    final cell = view.cellAt(p.local);
    if (cell < 0) return;
    _play(() => _game.tap(cell, confirm: view.cell < _t.buttonDp));
  }

  void _askHint(Seat phys) {
    if (_dropping || !takeHint(phys, _physToMove)) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    _hintTimer?.cancel();
    setState(() => _hint = (cell: h.action.cell, text: tr(_loc, hintKey(h.reason)), seat: phys));
    guideSpeak(hintKey(h.reason));
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  void _undo(Seat phys, {bool confirmed = false}) {
    if (!_game.canUndo || _dropping) return;
    if (undoNeedsConfirm(phys) && !confirmed) {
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
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  Size.square(side),
                  side / _game.size,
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
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy && !_tutorialMoved ? Seat.a : null)
                  : touchFor(_physToMove, busy: _dropping || seesaw.swinging),
              onTable: (p) => _onTable(p, _view(side)),
            ),
          );
        },
      ),
    );
  }

  GridBoardView _view(double side) => GridBoardView(
    side,
    _game.size,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final mover = _game.toMove;
      return CustomPaint(
        size: Size.square(side),
        painter: PiskvorkyBoardPainter(
          view: _view(side),
          thickness: _t.tilt.thickness,
          board: _game.state.board,
          picked: phase == TablePhase.play ? _game.picked : -1,
          pickedTeam: mover == Seat.b ? 1 : 0,
          hint: _hint?.cell ?? -1,
          lastMove: _game.lastMove,
          lastPop: ((_frame.value - _dropT0) / _dropS).clamp(0.0, 1.0),
          winLine: _game.winLine,
        ),
      );
    },
  );

  bool get _busy => _dropping;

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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(phys);
    final toMove = phase == TablePhase.play && _physToMove == phys;
    String? notice;
    if (_hint != null && _hint!.seat == phys) {
      notice = _hint!.text;
    } else if (toMove && _game.picked >= 0) {
      notice = tr(_loc, MessageKey.piskvorkyConfirm);
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    }
    final stones = rulesSeat.id.allMatches(_game.state.board).length;
    final asked = _undoAsk != null && _undoAsk != phys;
    return Apron(
      turned: _s.mode == SeatMode.naproti && phys == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: phys,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '$stones',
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
