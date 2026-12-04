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

import 'art.dart';
import 'board.dart';
import 'solver.dart';
import 'table_rules.dart';
import 'tutorial.dart';

/// The rules config from the tuning (spec "Config") for shuffle level [level] 1–5.
Map<String, Object?> posuvneConfig(TuningGamesPosuvne g, int level) => {
  'size': g.size,
  'shuffle': g.raceShuffle[(level - 1).clamp(0, g.raceShuffle.length - 1)],
  'aiErrorPct': g.aiErrorPct,
  'aiBudget': g.aiBudget,
  'nearDist': g.nearDist,
};

/// Posuvné puzzle at the table (specs/games/posuvne.md): each seat races on its own copy of one shuffle in its half
/// of the table, turned toward it. Both slide tiles at once; in solo the guide solves its copy at its own pace.
class PosuvneGame extends StatefulWidget {
  const PosuvneGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(PosuvneTableState state)? onState;

  /// The world's art (table, frame, the puzzle picture); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<PosuvneGame> createState() => _PosuvneGameState();
}

class _PosuvneGameState extends State<PosuvneGame> with TickerProviderStateMixin, TableShell<PosuvneGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPosuvne get _g => _s.tuning.games.posuvne;
  bool get _turned => _s.mode == SeatMode.naproti;

  final _rules = PosuvneTable();
  late PosuvneTableState _st;
  late Map<Seat, Prng> _ai;
  Timer? _beat;
  int _playMs = 0, _guideMs = 0;

  /// Fingers on a board: physical seat, start point in board coordinates, and whether they already slid.
  final Map<int, ({Seat phys, Offset start, bool done})> _fingers = {};

  /// A lit hint per physical seat: the tile, until the board changes or the time runs out.
  final Map<Seat, int> _hint = {};
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _beat = Timer.periodic(Duration(milliseconds: _g.beatMs), (_) => _onBeat());
    _start(first: true);
    _loadSkin();
  }

  ui.Image? _tableArt, _frameArt, _pictureArt;

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_tableArt, _frameArt, _pictureArt].whereType<ui.Image>().length;

  /// The table, the frames and the puzzle picture, decoded once. The picture is the world's `puzzle.picture`;
  /// until a pack has one, the live picture of the world's king of team A stands in for it.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final table = await skin.image('board.table');
    final frame = await skin.image('board.edge');
    final picture = await skin.image('puzzle.picture') ?? (await skin.portrait(0, Role.king))?.still;
    if (!mounted) return;
    setState(() {
      _tableArt = table;
      _frameArt = frame;
      _pictureArt = picture;
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    final level = _s.mode == SeatMode.solo ? _s.aiLevel : _g.naprotiLevel;
    _st = _rules.init(posuvneConfig(_g, level), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _playMs = 0;
    _guideMs = 0;
    _fingers.clear();
    _hint.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw, no clock.
      _tut = TutorialRun(tutorials['posuvne']!, PosuvneTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PosuvneTableState, PosuvneTableAction>? _tut;
  bool _tutorialSeen = false;

  /// The tutorial step the player already fulfilled (a second tap waits for the next step).
  int _tutorialMet = -1;

  /// Plays the guide's demo slide of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      tut.playDemo();
      _s.sound.play('place');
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
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() => setState(() {
    _tut = null;
    tutorialActive = false;
    _tutorialSeen = true;
    _start(first: true);
  });

  /// A slide of the player during the tutorial: only a single tile next to the gap, and only the expected one
  /// plays; anything else changes nothing (8.1).
  void _tutorialSlide(Seat p, List<int> line) {
    final tut = _tut!;
    if (p != Seat.a || !tut.waitsForPlayer || _tutorialMet == tut.index || line.length != 1) return;
    if (!tut.tryMove(PosuvneTableAction(Seat.a, line.single))) return;
    _tutorialMet = tut.index;
    _s.sound.play('place');
    setState(() => _st = tut.state);
    widget.onState?.call(_st);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  /// Fair play (8.4, postreh; UI only, the rules have no clock): the stronger seat's puzzle starts
  /// `delay_ms[e]` after the other one; until then its board is dimmed and does not take touch.
  int _delayMs(Seat p) => _s.tuning.handicap.postreh.delayMs[handicapEdge(p.other)];
  bool _held(Seat p) => _tut == null && _delayMs(p) > 0 && (phase != TablePhase.play || _playMs < _delayMs(p));

  @override
  void dispose() {
    disposeShell();
    _beat?.cancel();
    _hintTimer?.cancel();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(PosuvneTableAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    for (final e in events) {
      if (e.type == GameEventType.moved) _s.sound.play('place');
      if (e.type == GameEventType.nearWin) _s.sound.play('flip');
    }
    if (a.by != null) _hint.remove(phys(a.by!));
    setState(() {});
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  /// The UI clock: the time cap and, in solo, the guide's next move every `ai_move_ms`.
  void _onBeat() {
    if (!mounted || !playing || _st.over || _tut != null) return;
    final held = Seat.values.where(_held).toSet();
    _playMs += _g.beatMs;
    // A held board that just started shows itself.
    if (held.any((p) => !_held(p))) setState(() {});
    if (_playMs >= _g.timeCapS * 1000) {
      _apply(const PosuvneTableAction.timeout());
      return;
    }
    if (_s.mode != SeatMode.solo || _held(Seat.b)) return;
    _guideMs += _g.beatMs;
    if (_guideMs < _g.aiMoveMs[(_s.aiLevel - 1).clamp(0, _g.aiMoveMs.length - 1)]) return;
    _guideMs = 0;
    final seat = rulesOf(Seat.b);
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  bool _canTouch(Seat p) => playing && !_st.over && !isGuide(p) && !_held(p);

  Rect _board(Size table, Seat p) => posuvneBoardRect(table, p, turned: _turned, share: _g.boardShare);

  void _onTable(SeatPointer e, Size table) {
    final p = e.seat;
    final at = posuvneToBoard(table, p, e.local, turned: _turned);
    switch (e.phase) {
      case PointerPhase.down:
        if (_canTouch(p)) _fingers[e.pointer] = (phys: p, start: at, done: false);
      case PointerPhase.move:
        final f = _fingers[e.pointer];
        if (f == null || f.done || (at - f.start).distance < _g.slideDp) return;
        _fingers[e.pointer] = (phys: p, start: f.start, done: true);
        _slide(table, p, f.start, at - f.start);
      case PointerPhase.up:
        final f = _fingers.remove(e.pointer);
        if (f != null && !f.done) _slide(table, p, f.start, Offset.zero);
      case PointerPhase.cancel:
        _fingers.remove(e.pointer);
    }
  }

  /// A tap ([drag] zero) or a slide from [start]: moves the tiles between the touched one and the gap. A slide
  /// counts only toward the gap.
  void _slide(Size table, Seat p, Offset start, Offset drag) {
    if (!_canTouch(p)) return;
    final seat = rulesOf(p);
    final n = _st.size;
    final tiles = _st.tilesOf(seat);
    final board = _board(table, p);
    final cell = posuvneCellAt(board, n, start);
    if (cell == null) return;
    final line = slideLine(tiles, n, cell);
    if (line.isEmpty) return;
    if (_tut != null) return _tutorialSlide(p, line);
    if (drag != Offset.zero) {
      final toGap = posuvneCellCentre(board, n, tiles.indexOf(0)) - posuvneCellCentre(board, n, cell);
      final along = drag.dx * toGap.dx + drag.dy * toGap.dy;
      if (along <= 0) return;
    }
    for (final tile in line) {
      if (_st.over) break;
      _apply(PosuvneTableAction(seat, tile));
    }
  }

  void _askHint(Seat p) {
    if (!_canTouch(p) || !spendHint(p)) return;
    final seat = rulesOf(p);
    final action = PosuvneTableAction(seat, _rules.bestTile(_st, seat));
    guideSpeak(hintKey(_rules.explain(_st, action)));
    setState(() => _hint[p] = action.tile);
    _hintTimer?.cancel();
    _hintTimer = Timer(Duration(milliseconds: _g.hintMs), () {
      if (mounted) setState(_hint.clear);
    });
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
            apronMin: tableTuning.apronMinDp,
            square: false,
            aspect: _g.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          return shellStack(
            layout: layout,
            table: CustomPaint(size: size, painter: _TablePainter(this)),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing ? HalfTouch((local) => posuvneHalfOf(size, local)) : const TurnTouch(null),
              onTable: (e) => _onTable(e, size),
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
    final seat = rulesOf(p);
    final notice = _st.winner == seat
        ? tr(locale, MessageKey.posuvneDone)
        : _st.movesOf(seat) == 0 && !isGuide(p)
        ? tr(locale, MessageKey.posuvneGoal)
        : null;
    return Apron(
      turned: _turned && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.movesOf(seat)}',
        toMove: playing && !_st.over,
        guide: isGuide(p),
        notice: notice,
        hintsLeft: hintBadge(p),
        onHint: _canTouch(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// Both puzzles: physical A in the bottom half, B in the top half (turned 180° in naproti).
class _TablePainter extends CustomPainter {
  _TablePainter(this.g);

  final _PosuvneGameState g;

  @override
  void paint(Canvas canvas, Size size) {
    final table = g._tableArt;
    if (table != null) paintTexture(canvas, table, RRect.fromRectAndRadius(Offset.zero & size, Radius.zero));
    final line = Paint()
      ..color = const Color(Tokens.colorUiApron)
      ..strokeWidth = math.max(2, size.width * 0.01);
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    for (final p in Seat.values) {
      final seat = g.rulesOf(p);
      canvas.save();
      if (p == Seat.b && g._turned) SeatTransform(size).apply(canvas, Seat.b);
      paintPosuvneBoard(
        canvas,
        g._board(size, p),
        g._st.tilesOf(seat),
        g._st.size,
        gapShare: g._g.tileGap,
        hint: g._hint[p],
        dim: g.paused || g._held(p),
        picture: g._pictureArt,
        frame: g._frameArt,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
