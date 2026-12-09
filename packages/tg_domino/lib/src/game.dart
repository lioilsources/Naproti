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

import 'hand.dart';
import 'line_layout.dart';
import 'rules.dart';
import 'tile_paint.dart';
import 'tutorial.dart';

part 'table_view.dart';

/// The hand band inside an [apron] rect, in screen coordinates before turning: the owner's edge side of the
/// apron; the apron bar (score, buttons) takes the side next to the table.
Rect dominoHandBox(Rect apron, TuningTable t) {
  final bar = math.min(apron.height, math.max(apron.height * 0.45, t.buttonDp + 2 * Tokens.spaceMd));
  return Rect.fromLTRB(apron.left, apron.top + bar, apron.right, apron.bottom);
}

/// Domino at the table (specs/games/domino.md): the line snakes around the centre, hands peek in the aprons.
class DominoGame extends StatefulWidget {
  const DominoGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.junior = false,
    this.pictures,
    this.skin,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(DominoState state)? onState;

  /// Junior variant: open tiles (4.4 point 3), `target_rounds_junior`, pictures unless [pictures] says otherwise.
  final bool junior;

  /// Seven picture symbols instead of dots; null = junior.
  final bool? pictures;

  /// The world's art (felt, tiles, pictures, who plays); null or missing slots draw L0.
  final Skin? skin;

  @override
  State<DominoGame> createState() => _DominoGameState();
}

class _DominoGameState extends State<DominoGame> with TickerProviderStateMixin, TableShell<DominoGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesDomino get _g => _s.tuning.games.domino;

  final _rules = DominoRules();
  late DominoState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final _painter = DominoPainter(pictures: widget.pictures ?? widget.junior);

  /// A tile that fits both ends waits for a tap on the table.
  int? _pending;
  ({bool right, double t0})? _pop;
  ({DominoAction action, String text, Seat seat})? _hint;
  String? _note;
  Seat? _noteSeat;
  DominoRoundEnd? _roundShow;
  Timer? _hintTimer, _autoTimer, _roundTimer;
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  TutorialRun<DominoState, DominoAction>? _tut;
  bool _tutorialSeen = false;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  ui.Image? _felt;

  /// The live picture of each team's king, shown at its seat's corner of the table as "who plays".
  final Map<int, ui.Image> _kings = {};

  /// The seven characters standing for 0–6 on picture tiles.
  static const _pictureCast = [
    (0, Role.pawn),
    (0, Role.heavy),
    (0, Role.queen),
    (0, Role.king),
    (1, Role.runner),
    (1, Role.sage),
    (1, Role.queen),
  ];

  /// Pack images this game drew from the world (tests).
  @visibleForTesting
  int get skinImages => [_felt, _painter.faceArt, ..._painter.pictureArt].whereType<ui.Image>().length + _kings.length;

  /// Felt, tile body, the seven tile pictures and the two kings' pictures, decoded once.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final felt = await skin.image('board.table');
    final face = await skin.image('props.domino');
    final pictures = <ui.Image?>[];
    for (final (team, role) in _pictureCast) {
      pictures.add(_painter.pictures ? (await skin.portrait(team, role))?.still : null);
    }
    final kings = <int, ui.Image>{};
    for (final team in [0, 1]) {
      final p = await skin.portrait(team, Role.king);
      if (p != null) kings[team] = p.still;
    }
    if (!mounted) return;
    setState(() {
      _felt = felt;
      _painter.faceArt = face;
      _painter.pictureArt.setAll(0, pictures);
      _kings.addAll(kings);
    });
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'hand': _g.hand,
      'target': widget.junior ? _g.targetRoundsJunior : _g.targetRounds,
      'open': widget.junior,
      'aiErrorPct': _g.aiErrorPct,
    }, roundSeed);
    resetShell(first: first);
    _pending = null;
    _pop = null;
    _hint = null;
    _note = null;
    _roundShow = null;
    _autoTimer?.cancel();
    _roundTimer?.cancel();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['domino']!, DominoTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Plays the guide's demo of the current step, if any; a step that waits for a draw or a pass does it by itself
  /// after `auto_ms`, as in the game.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.hasDemo) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!mounted || _tut != tut) return;
        final a = tut.playDemo();
        _show(a, tut.state);
        _tutorialAuto();
      });
      return;
    }
    _tutorialAuto();
  }

  void _tutorialAuto() {
    final tut = _tut;
    if (tut == null || !tut.waitsForPlayer) return;
    final legal = _rules.legalActions(_st, _st.turn);
    if (legal.length != 1 || legal.single.op == DominoOp.play) return;
    final index = tut.index;
    _autoTimer?.cancel();
    _autoTimer = Timer(Duration(milliseconds: _g.autoMs), () {
      if (mounted && _tut == tut && tut.index == index) _act(legal.single);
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
      _pending = null;
      _note = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    _autoTimer?.cancel();
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// A move by the player: the rules in the game, the tutorial's check during the lesson (a wrong try changes
  /// nothing, 8.1).
  void _act(DominoAction a) {
    final tut = _tut;
    if (tut == null) {
      _apply(a);
      return;
    }
    if (!tut.tryMove(a)) {
      setState(() => _pending = null);
      return;
    }
    _show(a, tut.state);
    Future.delayed(const Duration(milliseconds: 900), () => mounted && _tut == tut ? _tutorialNext() : null);
  }

  /// Puts [next] on the table after [a]: the placed tile pops, the sound plays.
  void _show(DominoAction a, DominoState next) {
    final prev = _st;
    _st = next;
    widget.onState?.call(_st);
    setState(() {
      _pending = null;
      _hint = null;
      _note = null;
      if (a.op == DominoOp.play && a.by != null) _pop = (right: a.right || prev.line.isEmpty, t0: _frame.value);
    });
    if (a.by != null) _s.sound.play(a.op == DominoOp.play ? 'place' : 'flip');
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _autoTimer?.cancel();
    _roundTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _roundShow != null && !_st.over;

  /// What physical seat [p] may see (only `view`, spec "Stav").
  Map<String, Object?> _view(Seat? p) => _rules.view(_st, p == null ? null : rulesOf(p));
  List<int> _hand(Seat p) => ((_view(p)['hands'] as Map)[rulesOf(p).id] as List).cast<int>();

  @override
  void afterMove() {
    if (!mounted || _busy || _tut != null) return;
    if (finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const DominoAction.timeout());
      return;
    }
    final mover = _physToMove!;
    final seat = rulesOf(mover);
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
    final legal = _rules.legalActions(_st, seat);
    _autoTimer?.cancel();
    if (!isGuide(mover) && legal.length == 1 && legal.single.op != DominoOp.play) {
      // Nothing fits: the player draws or stands by itself (spec "Naproti").
      final plays = _st.plays, hand = _st.hands[seat]!.length;
      _autoTimer = Timer(Duration(milliseconds: _g.autoMs), () {
        if (!mounted || !playing || _busy || _st.plays != plays || _st.hands[seat]!.length != hand) return;
        _apply(legal.single);
      });
    }
  }

  void _apply(DominoAction a) {
    final prev = _st;
    final next = _rules.apply(_st, a);
    _autoTimer?.cancel();
    _show(a, next);
    shellEvents(_rules.events(prev, a, next));
    if (a.by == null) {
      afterMove();
      return;
    }
    if (_st.round != prev.round || _st.over) {
      // The finished line and both hands stay face up for a moment (spec "Naproti").
      setState(() => _roundShow = _st.lastRound);
      if (!_st.over) {
        _roundTimer = Timer(Duration(milliseconds: _g.roundPauseMs), () {
          if (!mounted) return;
          setState(() => _roundShow = null);
          afterMove();
        });
        return;
      }
    }
    afterMove();
  }

  /// Physical seat [p] chose hand tile [i] (tap in the open hand, or played from the peek).
  void _tapTile(Seat p, int i) {
    if (!playing || _busy || _physToMove != p || isGuide(p) || seesaw.swinging) return;
    if (_tut != null && (p != Seat.a || !_tut!.waitsForPlayer)) return;
    final hand = _hand(p);
    if (i < 0 || i >= hand.length) return;
    final id = hand[i];
    final acts = [
      for (final a in _rules.legalActions(_st, rulesOf(p)))
        if (a.op == DominoOp.play && a.tile == id) a,
    ];
    if (acts.isEmpty) {
      setState(() {
        _note = tr(locale, MessageKey.dominoNoFit);
        _noteSeat = p;
        _pending = null;
      });
      return;
    }
    if (acts.length == 1) {
      _act(acts.single);
      return;
    }
    setState(() {
      _pending = id;
      _note = tr(locale, MessageKey.dominoEnd);
      _noteSeat = p;
    });
  }

  void _onTable(SeatPointer p, Size size) {
    final id = _pending;
    if (p.phase != PointerPhase.down || id == null) return;
    final board = _projection(size).toBoard(p.local);
    final at = flip ? Offset(size.width - board.dx, size.height - board.dy) : board;
    final lay = LineLayout(size.width, _g.lineCols, _st.line, _st.origin);
    final right = (at - lay.rightEnd).distance <= (at - lay.leftEnd).distance;
    _act(DominoAction.play(_st.turn, id, right));
  }

  void _askHint(Seat p) {
    if (_busy || _tut != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.plays, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (action: a, text: tr(locale, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  TableProjection _projection(Size size) => TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera);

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
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.width / (_g.lineCols + 1),
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame]),
              builder: (context, _) => CustomPaint(size: size, painter: _TablePainter(this, size)),
            ),
            apron: (p) => _apron(p, p == Seat.a ? layout.apronA : layout.apronB),
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || _pending == null || seesaw.swinging),
              onTable: (p) => _onTable(p, size),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p, Rect rect) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      // Upright for the learner at the bottom, as in every tutorial.
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          buttonDp: _t.buttonDp,
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p && !_busy;
    final legal = toMove ? _rules.legalActions(_st, rulesSeat) : const <DominoAction>[];
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (_note != null && _noteSeat == p && toMove) {
      notice = _note;
    } else if (legal.length == 1 && legal.single.op != DominoOp.play) {
      notice = tr(locale, legal.single.op == DominoOp.draw ? MessageKey.dominoDraw : MessageKey.dominoPass);
    } else if (toMove) {
      notice = tr(locale, MessageKey.yourTurn);
    }
    final box = dominoHandBox(rect, _t);
    final turned = _s.mode == SeatMode.naproti && p == Seat.b;
    final body = Column(
      children: [
        SizedBox(
          height: rect.height - box.height,
          child: Apron(
            turned: false,
            buttonDp: _t.buttonDp,
            data: ApronData(
              seat: p,
              team: rulesSeat == Seat.a ? 0 : 1,
              score: '${_st.wins[rulesSeat]}',
              toMove: toMove,
              notice: notice,
              guide: isGuide(p),
              hintsLeft: hintBadge(p),
              onHint: toMove ? () => _askHint(p) : null,
              onPause: phase == TablePhase.play ? () => setPaused(true) : null,
            ),
          ),
        ),
        Expanded(
          child: ColoredBox(color: const Color(Tokens.colorUiApron), child: _handOf(p)),
        ),
      ],
    );
    return turned ? RotatedBox(quarterTurns: 2, child: body) : body;
  }

  /// "Fér hra" (8.4 cards): hand indices of the tiles the helped seat [p] can play now; empty below `highlight_from`.
  Set<int> _glow(Seat p, List<int> hand) {
    final e = handicapEdge(p);
    final h = _s.tuning.handicap.cards;
    if (e <= 0 || e < h.highlightFrom) return const {};
    final tiles = {
      for (final a in _rules.legalActions(_st, rulesOf(p)))
        if (a.op == DominoOp.play) a.tile,
    };
    return {
      for (var i = 0; i < hand.length; i++)
        if (tiles.contains(hand[i])) i,
    };
  }

  Widget _handOf(Seat p) {
    final shown = _roundShow;
    if (shown != null) return OpenHand(seat: p, tiles: shown.hands[rulesOf(p)]!, painter: _painter);
    final hand = _hand(p);
    final hinted = _hint != null && _hint!.seat == p && _hint!.action.op == DominoOp.play ? _hint!.action.tile : null;
    final mark = _pending ?? hinted;
    final selected = mark == null ? -1 : hand.indexOf(mark);
    final mine = _physToMove == p && !isGuide(p);
    final glow = mine && playing && !_busy ? _glow(p, hand) : const <int>{};
    final glowAlpha = _s.tuning.handicap.cards.highlightAlpha[handicapEdge(p)];
    if (_st.config.open) {
      return OpenHand(
        seat: p,
        tiles: hand,
        painter: _painter,
        selected: selected < 0 ? null : selected,
        onTap: mine && playing ? (i) => _tapTile(p, i) : null,
        glow: glow,
        glowAlpha: glowAlpha,
      );
    }
    final peek = _s.tuning.table.peek;
    return PeekHand(
      seat: p,
      mode: _s.mode,
      tuning: peek,
      count: hand.length,
      selected: selected < 0 ? const {} : {selected},
      paintFace: (c, r, i) =>
          paintHandTile(_painter, c, r, hand[i], cardAspect: peek.cardAspect, glow: glow.contains(i) ? glowAlpha : 0),
      paintBack: (c, r, i) => paintHandTile(_painter, c, r, -1, cardAspect: peek.cardAspect),
      onPlay: (i) => _tapTile(p, i),
      enabled: playing && !_busy,
    );
  }
}
