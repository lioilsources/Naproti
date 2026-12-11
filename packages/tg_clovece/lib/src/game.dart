import 'dart:async';

import 'package:dice_kit/dice_kit.dart';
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
import 'widgets.dart';

part 'game_table.dart';

/// Člověče, nezlob se at the table (specs/games/clovece.md): the cross on the seesaw, each seat rolls its own d6.
class CloveceGame extends StatefulWidget {
  const CloveceGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.skin,
    this.short = false,
  });

  final Skin? skin;
  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(CloveceState state)? onState;

  /// The short game with 2 figures per seat instead of 4.
  final bool short;

  @override
  State<CloveceGame> createState() => _CloveceGameState();
}

class _CloveceGameState extends State<CloveceGame> with TickerProviderStateMixin, TableShell<CloveceGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesClovece get _g => _s.tuning.games.clovece;

  final _rules = CloveceRules();
  late CloveceState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  final _dice = DicePainter();
  SpriteSheet? _d6;
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x51ED),
    tuning: _s.tuning.figures,
    teamOf: (f) => (f as int) < goalLen ? 0 : 1,
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// The face each rules seat's die shows.
  final Map<Seat, int> _faces = {Seat.a: 6, Seat.b: 6};
  ({Seat seat, double t0})? _rolling;
  ({CloveceState before, Seat seat, int piece, List<int> path, double t0, double dur})? _anim;
  ({CloveceAction action, String text, Seat seat})? _hint;
  ({Seat seat, MessageKey key})? _notice;
  List<int> _last = const [];
  Timer? _hintTimer, _stepTimer;
  Seat? _swungTo;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  /// Pawns and the d6 from the world pack (7.1, 10); the rest stays L0.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.pawn);
      if (sheet != null) _figurePainter.sheets[(team, Role.pawn)] = sheet;
    }
    _d6 = await skin.die('d6');
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'figures': widget.short ? _g.figuresShort : _g.figures,
      'maxSixes': _g.maxSixes,
      'tries': _g.tries,
      'aiErrorPct': _g.aiErrorPct,
      'aiSafetyFrom': _g.aiSafetyFrom,
    }, roundSeed);
    resetShell(first: first);
    _rolling = null;
    _anim = null;
    _hint = null;
    _notice = null;
    _last = const [];
    _swungTo = null;
    _stepTimer?.cancel();
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw, the die already thrown.
      _tut = TutorialRun(tutorials['clovece']!, CloveceTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      _faces[_st.turn] = _st.roll;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<CloveceState, CloveceAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    _stepTimer?.cancel();
    _stepTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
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
      if (!tut.done) {
        _st = tut.state;
        _faces[_st.turn] = _st.roll;
      }
      _last = const [];
      _notice = null;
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

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _stepTimer?.cancel();
    _ticker.dispose();
    _sprites.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void setPaused(bool p) {
    // The shell levels the table on pause; swing back on resume.
    if (p) _swungTo = null;
    super.setPaused(p);
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _rolling != null || _anim != null;

  @override
  void afterMove() {
    // A pause levels the table; resuming calls this again.
    if (!mounted || paused || _tut != null) return;
    if (finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const CloveceAction.timeout());
      return;
    }
    final mover = _physToMove!;
    void guide() {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    }

    if (_swungTo == mover && !seesaw.swinging) {
      // Another roll of the same seat: no swing, the guide only thinks.
      if (!isGuide(mover)) return;
      guideTimer?.cancel();
      guideTimer = Timer(Duration(milliseconds: _s.tuning.ai.thinkMs), () {
        if (mounted && playing && !_busy && _physToMove == mover) guide();
      });
      return;
    }
    _swungTo = mover;
    swingAndGuide(mover, () => _busy ? null : _physToMove, guide);
  }

  void _apply(CloveceAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.op == CloveceOp.timeout) {
      _st = next;
      widget.onState?.call(_st);
      _hint = null;
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _show(prev, a, next, then: afterMove);
  }

  /// Shows [a] from [prev] to [next]: the die rolls or a figure walks, then [then] (the game flow, or the tutorial).
  void _show(CloveceState prev, CloveceAction a, CloveceState next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    final events = _rules.events(prev, a, _st);
    _react(events, a);
    final seat = a.by!;
    if (a.op == CloveceOp.roll) {
      _faces[seat] = _st.roll;
      setState(() {
        _rolling = (seat: seat, t0: _frame.value);
        _notice = null;
      });
      _s.sound.play('roll');
      _stepTimer = Timer(Duration(milliseconds: _s.tuning.dice.rollMs), () {
        if (!mounted) return;
        setState(() {
          _rolling = null;
          if (!_st.moving) {
            _notice = (seat: phys(seat), key: _st.turn == seat ? MessageKey.cloveceAgain : MessageKey.cloveceNoMove);
          }
        });
        then();
      });
      return;
    }
    final from = prev.of(seat)[a.piece], to = _st.of(seat)[a.piece];
    final path = from < 0
        ? [cellOf(seat, a.piece, -1), cellOf(seat, a.piece, 0)]
        : [for (var k = from; k <= to; k++) cellOf(seat, a.piece, k)];
    final dur = _g.stepMs / 1000 * (path.length - 1);
    setState(() {
      _anim = (before: prev, seat: seat, piece: a.piece, path: path, t0: _frame.value, dur: dur);
      _last = [path.first, path.last];
      _notice = null;
    });
    _stepTimer = Timer(Duration(milliseconds: (dur * 1000).round() + 60), () {
      if (!mounted) return;
      _s.sound.play('place');
      setState(() => _anim = null);
      then();
    });
  }

  /// The director's reactions (7.3): a capture is a duel of the two figures.
  void _react(List<GameEvent> events, CloveceAction a) {
    if (a.op != CloveceOp.move) return;
    final seat = a.by!;
    List<Object> team(Seat s) => [for (var i = 0; i < _st.of(s).length; i++) pieceId(s, i)];
    final d = _director.react(events, _frame.value, (e) {
      return {
        'actor': [pieceId(seat, a.piece)],
        'victim': e.type == GameEventType.captured ? e.pieces : const [],
        'team_of_actor': team(seat),
        'team_of_victim': team(seat.other),
      };
    });
    _cues.apply(d, _frame.value);
    for (final sfx in d.sfx) {
      _s.sound.play(sfx);
    }
    // The Director's guide line goes under the comment gap (8.3); the tutorial stays quiet.
    final key = d.guideLine == null ? null : guideLineKey(d.guideLine!);
    if (key != null && _tut == null) guideCommentLine(key);
  }

  /// Cells of the mover's figures that can move now, and where they would land.
  Map<int, int> get _movable {
    if (!_st.moving || _busy) return const {};
    final seat = _st.turn;
    return {
      for (final (i, t) in CloveceRules.moves(_st, seat, _st.roll))
        cellOf(seat, i, _st.of(seat)[i]): cellOf(seat, i, t),
    };
  }

  void _roll(Seat p) {
    if (_tut != null || !playing || _busy || _physToMove != p || isGuide(p) || _st.moving) return;
    _apply(CloveceAction.roll(_st.turn));
  }

  void _onTable(SeatPointer p, CloveceView view) {
    if (p.phase != PointerPhase.down) return;
    final seat = _st.turn;
    if (!_st.moving) {
      if (view.hitsDie(seat, p.local)) _roll(phys(seat));
      return;
    }
    final movable = _movable;
    final targets = {...movable.keys, ...movable.values};
    final cell = view.grid.cellAt(p.local, targets: targets, snapCells: _t.snapCells);
    if (!targets.contains(cell)) return;
    for (final (i, t) in CloveceRules.moves(_st, seat, _st.roll)) {
      if (cellOf(seat, i, _st.of(seat)[i]) == cell || cellOf(seat, i, t) == cell) {
        final a = CloveceAction.move(seat, i);
        final tut = _tut;
        if (tut == null) {
          _apply(a);
        } else if (tut.tryMove(a)) {
          _show(
            _st,
            a,
            tut.state,
            then: () => _stepTimer = Timer(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null),
          );
        } else {
          // A wrong try changes nothing: the figure only shakes its head (8.1).
          _cues.apply(Direction(cues: [Cue(pieceId(seat, i), clip: 'sad')]), _frame.value);
        }
        return;
      }
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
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
                  side / cloveceSide,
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
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _view(side)),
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
          buttonDp: _t.buttonDp,
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final canRoll = toMove && !_busy && !_st.moving && !isGuide(p) && playing;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.home(rulesSeat)}/${_st.of(rulesSeat).length}',
        toMove: toMove,
        notice: _noticeFor(p, toMove),
        guide: isGuide(p),
        hand: canRoll
            ? RollButton(
                key: const ValueKey('clovece-roll'),
                size: _t.buttonDp,
                label: tr(locale, MessageKey.cloveceRoll),
                onTap: () => _roll(p),
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
