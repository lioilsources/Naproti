import 'dart:async';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'board.dart';
import 'rules.dart';
import 'tutorial.dart';

/// Tečky a čtverečky at the table (specs/games/tecky.md): a dot grid on the seesaw, lines in team colours, and a
/// figure of the player hops into every box they close. Size by device: phone `size_phone`, tablet `size_tablet`,
/// junior `size_junior`.
class TeckyGame extends StatefulWidget {
  const TeckyGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.skin,
    this.junior = false,
    this.size,
  });

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(TeckyState state)? onState;

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  /// Junior variant: the smallest grid.
  final bool junior;

  /// Boxes per side override (tests, Gallery).
  final int? size;

  @override
  State<TeckyGame> createState() => _TeckyGameState();
}

class _TeckyGameState extends State<TeckyGame> with TickerProviderStateMixin, TableShell<TeckyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesTecky get _g => _s.tuning.games.tecky;

  static const _hopS = 0.35;

  final _rules = TeckyRules();
  late TeckyState _st;
  int? _size;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x7EC4),
    tuning: _s.tuning.figures,
    teamOf: (f) => switch (_st.boxes[f as int]) {
      'a' => 0,
      'b' => 1,
      _ => null,
    },
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late Map<Seat, Prng> _ai;

  int _picked = -1;
  ({int edge, List<int> boxes, double t0})? _anim;
  ({int edge, String text, Seat seat})? _hint;
  Timer? _hintTimer;

  /// The seat that just closed a box and plays again (rules seat).
  Seat? _again;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      _idle();
    })..start();
    _loadSkin();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size != null) return;
    final tablet = MediaQuery.sizeOf(context).shortestSide >= _g.tabletDp;
    _size = widget.size ?? (widget.junior ? _g.sizeJunior : (tablet ? _g.sizeTablet : _g.sizePhone));
    _start(first: true);
  }

  /// Farm figures from the world pack (7.1); without art they stay L0.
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
    _st = _rules.init({
      'size': _size!,
      'aiErrorPct': _g.aiErrorPct,
      'aiSearchEdges': _g.aiSearchEdges,
      'aiNodes': _g.aiNodes,
      'star3Margin': _g.star3Margin,
    }, roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    resetShell(first: first);
    _picked = -1;
    _anim = null;
    _hint = null;
    _again = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['tecky']!, TeckyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<TeckyState, TeckyAction>? _tut;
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
      _picked = -1;
      _again = null;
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

  /// Neighbouring figures of one team chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final n = _st.size;
    final pairs = <(Object, Object)>[
      for (var b = 0; b < _st.boxes.length; b++)
        if (_st.boxes[b] != '.' && b % n < n - 1 && _st.boxes[b + 1] == _st.boxes[b]) (b, b + 1),
    ];
    final d = _director.idle(_frame.value, pairs);
    if (d == null) return;
    _cues.apply(d, _frame.value);
    for (final c in d.cues) {
      final b = c.figure;
      if (!c.babble || b is! int || _st.boxes[b] == '.') continue;
      final team = _st.boxes[b] == 'a' ? 0 : 1;
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(team, Role.pawn, voices) ?? roleVoice(Role.pawn, voices), b);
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
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const TeckyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  List<int> _boxesOf(Seat seat) => [
    for (var b = 0; b < _st.boxes.length; b++)
      if (_st.boxes[b] == seat.id) b,
  ];

  void _apply(TeckyAction a) {
    final prev = _st;
    final next = _rules.apply(_st, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      _picked = -1;
      _hint = null;
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _show(prev, a, next, then: afterMove);
  }

  /// Shows the line [a] from [prev] to [next]: it grows, figures hop in, then [then] (the game flow, or the tutorial).
  void _show(TeckyState prev, TeckyAction a, TeckyState next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _picked = -1;
    _hint = null;
    final events = _rules.events(prev, a, _st);
    final closed = [
      for (final e in events)
        if (e.type == GameEventType.scored) ...e.cells,
    ];
    setState(() {
      _again = closed.isEmpty || _st.over ? null : a.by;
      _anim = (edge: a.edge, boxes: closed, t0: _frame.value);
    });
    _s.sound.play(closed.isEmpty ? 'place' : 'capture');
    final d = _director.react(events, _frame.value, (e) {
      final seat = e.seat ?? a.by!;
      return {
        'actor': seat == a.by ? closed : const [],
        'team_of_actor': _boxesOf(seat),
        'team_of_victim': _boxesOf(seat.other),
      };
    });
    _cues.apply(d, _frame.value);
    // The Director's guide line goes under the comment gap (8.3).
    final line = d.guideLine == null ? null : guideLineKey(d.guideLine!);
    if (line != null && _tut == null) guideCommentLine(line);
    final ms = _g.lineMs + (closed.isEmpty ? 60 : (_hopS * 1000).round() + 60);
    Future.delayed(Duration(milliseconds: ms), () {
      if (!mounted) return;
      setState(() => _anim = null);
      then();
    });
  }

  void _onTable(SeatPointer p, TeckyView view) {
    if (p.phase != PointerPhase.down) return;
    final e = view.edgeAt(p.local, _st.lines);
    if (e < 0) {
      setState(() => _picked = -1);
      return;
    }
    if (view.box < _t.buttonDp && _picked != e) {
      setState(() => _picked = e); // small boxes: the first tap picks, the second draws (4.1)
      return;
    }
    final tut = _tut;
    if (tut == null) {
      _apply(TeckyAction(_st.turn, e));
      return;
    }
    final before = _st;
    final a = TeckyAction(_st.turn, e);
    if (tut.tryMove(a)) {
      _show(before, a, tut.state, then: () => Future.delayed(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null));
    } else {
      // A wrong try changes nothing (8.1).
      setState(() => _picked = -1);
    }
  }

  void _askHint(Seat p) {
    if (_anim != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(roundSeed ^ _st.plies, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (edge: a.edge, text: tr(locale, reason), seat: p));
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
                  side / (_st.size + 2 * _g.marginBox),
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

  TeckyView _view(double side) => TeckyView(
    side,
    _st.size,
    margin: _g.marginBox,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final anim = _anim;
      final grow = anim == null ? 1.0 : ((_frame.value - anim.t0) * 1000 / _g.lineMs).clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: TeckyBoardPainter(
                view: view,
                thickness: _t.tilt.thickness,
                lines: _st.lines,
                boxes: anim == null || grow >= 1 ? _st.boxes : _boxesBefore(anim.boxes),
                newEdge: anim?.edge ?? -1,
                grow: grow,
                picked: playing ? _picked : -1,
                hint: _hint?.edge ?? -1,
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FiguresLayer(
                figures: _figures(view),
                painter: _figurePainter,
                timeS: _frame.value,
                heightDp: view.box * _g.figureBox,
              ),
            ),
          ),
        ],
      );
    },
  );

  String _boxesBefore(List<int> closed) =>
      [for (var b = 0; b < _st.boxes.length; b++) closed.contains(b) ? '.' : _st.boxes[b]].join();

  List<FigureInstance> _figures(TeckyView view) {
    final now = _frame.value;
    final anim = _anim;
    final mover = _physToMove;
    return boxFigures(
      view,
      _st.boxes,
      arriving: anim?.boxes ?? const [],
      arriveT: anim == null ? 1 : ((now - anim.t0 - _g.lineMs / 1000) / _hopS).clamp(0.0, 1.0),
      facing: (owner) =>
          SeatTransform.angleFor(_s.tiltFigures == TiltFigures.turn && mover != null ? mover : phys(owner)),
      cue: (b) => _cues.at(b, now),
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
    } else if (toMove && _picked >= 0) {
      notice = tr(locale, MessageKey.teckyConfirm);
    } else if (toMove && _again == rulesSeat) {
      notice = tr(locale, MessageKey.teckyAgain);
    } else if (toMove) {
      notice = tr(locale, MessageKey.yourTurn);
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.score(rulesSeat)}',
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
