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

import 'disc_painter.dart';
import 'pack_paint.dart';
import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

/// Reversi at the table (specs/games/reversi.md): 8×8 board on the seesaw, discs with a team face on each
/// side that turn over when captured, legal cells marked, hints, undo, the guide in solo.
class ReversiGame extends StatefulWidget {
  const ReversiGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (board cloth and rim, the teams' faces on the discs); null draws everything by code (L0).
  final Skin? skin;

  /// Called with every new state (tests and the Gallery inspect it).
  final void Function(ReversiV2State state)? onState;

  @override
  State<ReversiGame> createState() => _ReversiGameState();
}

class _ReversiGameState extends State<ReversiGame> with TickerProviderStateMixin, TableShell<ReversiGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesReversi get _g => _s.tuning.games.reversi;

  final _rules = ReversiTable();
  late ReversiV2State _st;
  late Map<Seat, Prng> _ai;
  final List<ReversiV2State> _history = [];
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x51ED),
    tuning: _s.tuning.figures,
    teamOf: (f) => DiscsPainter.teamOf(_st.board[f as int]),
  );

  DiscFlip? _anim;
  int _last = -1;
  ({int cell, String text, Seat seat})? _hint;
  Seat? _undoAsk, _passing; // physical seats: waiting for the other's yes; shown "no move"
  Timer? _hintTimer, _passTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  ReversiArt _art = ReversiArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  ReversiArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadReversiArt(skin);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.start(ReversiConfig.fromTuning(_g), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _history.clear();
    resetShell(first: first); // the draw decides who starts (4.7); a rematch lets the other seat start
    _anim = null;
    _last = -1;
    _hint = null;
    _undoAsk = null;
    _passing = null;
    _passTimer?.cancel();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      final tut = _tut = TutorialRun(tutorials['reversi']!, ReversiTutorial(_rules), _st);
      tutorialActive = true;
      _st = tut.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<ReversiV2State, ReversiV2Action>? _tut;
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
      _history.clear();
      _last = -1;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _tutorialMoved = false;
      _start(first: true);
    });
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _passTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  List<ReversiV2Action> get _legal => _rules.toMove(_st) == null ? const [] : _rules.legalActions(_st, _st.turn);

  Set<int> get _targets => {
    for (final a in _legal)
      if (!a.isPass) a.cell,
  };

  @override
  void afterMove() {
    _passTimer?.cancel();
    if (!mounted) return;
    if (_tut != null) {
      // The player did what the step asked: praise, then the next step.
      if (_tutorialMoved) {
        _tutorialMoved = false;
        Future.delayed(const Duration(milliseconds: 600), _tutorialNext);
      }
      return;
    }
    if (finishIfOver(_rules.result(_st) != null)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const ReversiV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
    if (!isGuide(mover) && _targets.isEmpty) {
      // No legal cell: the UI passes for the player after a short notice (spec "UI").
      final st = _st;
      setState(() => _passing = mover);
      _passTimer = Timer(Duration(milliseconds: _g.passMs), () {
        if (mounted && playing && identical(_st, st)) _apply(ReversiV2Action(st.turn, -1));
      });
    }
  }

  void _apply(ReversiV2Action a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    _history.add(prev);
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    _passing = null;
    if (a.by == null || a.isPass) {
      setState(() {});
      afterMove();
      return;
    }
    final flips = ReversiTable.flipped(prev.board, next.board, a.by!);
    final anim = (before: prev.board, cell: a.cell, flips: flips, t0: _frame.value);
    setState(() {
      _last = a.cell;
      _anim = anim;
    });
    _s.sound.play('place');
    final d = _director.react(events, _frame.value, (e) {
      final seat = e.seat ?? a.by!;
      return {
        'actor': [a.cell],
        'victim': flips,
        'team_of_actor': _discsOf(seat),
        'team_of_victim': _discsOf(seat.other),
      };
    });
    for (final sfx in d.sfx) {
      _s.sound.play(sfx);
    }
    // The Director's line goes under the same limit as the game's events (8.3).
    final key = d.guideLine == null ? null : guideLineKey(d.guideLine!);
    if (key != null) guideCommentLine(key);
    final span = flipSpan(anim, _g.flipMs / 1000, _g.flipStaggerMs / 1000);
    Future.delayed(Duration(milliseconds: _g.flipMs ~/ 2), () {
      if (mounted) _s.sound.play('flip');
    });
    Future.delayed(Duration(milliseconds: (span * 1000).round() + 80), () {
      if (!mounted || _anim != anim) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  List<int> _discsOf(Seat seat) => [
    for (var i = 0; i < 64; i++)
      if (_st.board[i] == seat.id) i,
  ];

  void _onTable(SeatPointer p, GridBoardView view) {
    if (p.phase != PointerPhase.down) return;
    final targets = _targets;
    final sq = view.cellAt(p.local, targets: targets, snapCells: _t.snapCells);
    if (!targets.contains(sq)) return;
    final a = ReversiV2Action(_st.turn, sq);
    final tut = _tut;
    if (tut != null) {
      // A wrong try changes nothing (8.1).
      if (!tut.tryMove(a)) return;
      _tutorialMoved = true;
    }
    _apply(a);
  }

  void _askHint(Seat p) {
    if (_anim != null || _targets.isEmpty || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(roundSeed ^ _st.plies, seat));
    final reason = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (cell: a.cell, text: tr(locale, reason), seat: p));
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
    _passTimer?.cancel();
    final seat = rulesOf(p);
    setState(() {
      while (_history.isNotEmpty) {
        _st = _history.removeLast();
        if (_st.turn == seat && _rules.legalActions(_st, seat).any((a) => !a.isPass)) break;
      }
      _undoAsk = null;
      _passing = null;
      _last = -1;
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
                  side / 8,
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
    8,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final mover = _physToMove;
      final mine = playing && _anim == null && mover != null && !isGuide(mover);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _art.board
                  ? _ClothBoardPainter(
                      art: _art,
                      view: view,
                      thickness: _t.tilt.thickness,
                      highlights: mine ? _targets : const {},
                      selected: [if (_hint != null) _hint!.cell],
                      lastMove: [if (_last >= 0) _last],
                    )
                  : CheckerBoardPainter(
                      view: view,
                      thickness: _t.tilt.thickness,
                      highlights: mine ? _targets : const {},
                      selected: [if (_hint != null) _hint!.cell],
                      lastMove: [if (_last >= 0) _last],
                    ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: DiscsPainter(
                view: view,
                board: _st.board,
                anim: _anim,
                now: _frame.value,
                flipS: _g.flipMs / 1000,
                staggerS: _g.flipStaggerMs / 1000,
                facing: (team) => _s.tiltFigures == TiltFigures.turn && mover != null
                    ? SeatTransform.angleFor(mover)
                    : SeatTransform.angleFor(phys(team == 0 ? Seat.a : Seat.b)),
                faces: _art.faces,
              ),
            ),
          ),
        ],
      );
    },
  );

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
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_passing == p) {
      notice = tr(locale, MessageKey.reversiPass);
    } else if (toMove) {
      notice = tr(locale, MessageKey.yourTurn);
    }
    final asked = _undoAsk != null && _undoAsk != p;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.discsOf(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove && _targets.isNotEmpty ? () => _askHint(p) : null,
        onUndo: phase == TablePhase.play && _tut == null && _history.isNotEmpty && _undoAsk == null ? () => _undo(p) : null,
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

/// The world art Reversi uses (specs/pack.md slots); whatever is missing stays drawn by code.
class ReversiArt {
  ui.Image? light, dark, edge;

  /// Disc faces per team (0 = seat A's team): its pawn's portrait.
  final Map<int, ui.Image> faces = {};

  /// The board has its cloth (light and dark cells).
  bool get board => light != null && dark != null;

  /// How many pack images are in use.
  int get count => [light, dark, edge].whereType<ui.Image>().length + faces.length;
}

/// Loads Reversi's art from [skin]; images are decoded once here, never per frame.
Future<ReversiArt> loadReversiArt(Skin skin) async {
  final art = ReversiArt()
    ..light = await skin.image('board.light')
    ..dark = await skin.image('board.dark')
    ..edge = await skin.image('board.edge');
  for (final team in const [0, 1]) {
    final face = await skin.portrait(team, Role.pawn);
    if (face != null) art.faces[team] = face.still;
  }
  return art;
}

/// The checker board with the world's cloth: the code board (stand, edge shade) underneath, then the rim and
/// the light and dark cells from the pack, then the same marks as [CheckerBoardPainter].
class _ClothBoardPainter extends CustomPainter {
  _ClothBoardPainter({
    required this.art,
    required this.view,
    required this.thickness,
    required this.highlights,
    required this.selected,
    required this.lastMove,
  });

  final ReversiArt art;
  final GridBoardView view;
  final double thickness;
  final Set<int> highlights;
  final List<int> selected, lastMove;

  @override
  void paint(Canvas canvas, Size size) {
    CheckerBoardPainter(view: view, thickness: thickness).paint(canvas, size);
    final s = view.side, c = view.cell;
    canvas.save();
    canvas.transform(view.projection.matrix);
    if (view.flip) {
      canvas.translate(s, s);
      canvas.rotate(math.pi);
    }
    final edge = art.edge;
    if (edge != null) {
      final rim = Rect.fromLTWH(view.x0 - c * 0.15, -c * 0.15, view.cols * c + c * 0.3, s + c * 0.3);
      canvas.drawRect(rim, texturePaint(edge, c * 2));
    }
    final light = texturePaint(art.light!, c * 2), dark = texturePaint(art.dark!, c * 2);
    for (var i = 0; i < view.n * view.cols; i++) {
      final cell = Rect.fromCenter(center: view.center(i), width: c, height: c);
      canvas.drawRect(cell, (view.row(i) + view.col(i)).isOdd ? dark : light);
    }
    void mark(Iterable<int> cells, int color, {bool ring = false}) {
      final p = Paint()..color = Color(color);
      if (ring) {
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = c * 0.1;
      }
      for (final q in cells) {
        final k = ring ? 0.86 : 1.0;
        canvas.drawRect(Rect.fromCenter(center: view.center(q), width: c * k, height: c * k), p);
      }
    }

    mark(lastMove, Tokens.colorBoardLastMove);
    mark(selected, Tokens.colorBoardSelected, ring: true);
    for (final q in highlights) {
      canvas.drawCircle(view.center(q), c * 0.2, Paint()..color = const Color(Tokens.colorBoardHighlight));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ClothBoardPainter old) => true;
}
