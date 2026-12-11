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

part 'figures.dart';

/// Mlýn at the table (specs/games/mlyn.md): two seats, seesaw, figures, hints, undo, solo guide.
class MlynGame extends StatefulWidget {
  const MlynGame({super.key, required this.setup, required this.onExit, this.onSession, this.skin});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;

  /// Called with each new game session (tests and the Gallery inspect it).
  final void Function(MlynSession session)? onSession;

  @override
  State<MlynGame> createState() => _MlynGameState();
}

class _MlynGameState extends State<MlynGame> with TickerProviderStateMixin, TableShell<MlynGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _game.result;
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  String get _loc => locale;

  late MlynSession _game;
  late final Ticker _ticker;
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x3A11),
    tuning: _s.tuning.figures,
    teamOf: (f) => _teamOn(_game.shownBoard, f as int) ?? _teamOn(_anim?.before, f),
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  final _frame = ValueNotifier<double>(0);
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  ({List<int> points, String text, Seat seat})? _hint;
  Timer? _hintTimer;

  // Move animation: board before, the action, whether the stone already stood on its target, start time.
  ({String before, MlynV2Action action, bool shown, double t0})? _anim;
  static const _segS = 0.3;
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
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.pawn);
      if (sheet != null) _figurePainter.sheets[(team, Role.pawn)] = sheet;
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first); // the draw decides who starts (4.7); a rematch lets the other seat start
    _game = MlynSession(
      config: MlynConfig.fromTuning(_s.tuning.games.mlyn),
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
      final tut = _tut = TutorialRun(tutorials['mlyn']!, MlynTutorial(_game.rules), _game.state);
      tutorialActive = true;
      _game.resetTo(tut.state);
      _game.accept = (a) {
        final ok = tut.tryMove(a);
        if (ok) {
          _tutorialMoved = true;
        } else {
          // A wrong try changes nothing (8.1).
          setState(() => _cues.apply(Direction(cues: [Cue(a.places ? a.to : a.from, clip: 'sad')]), _frame.value));
        }
        return ok;
      };
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onSession?.call(_game);
  }

  TutorialRun<MlynV2State, MlynV2Action>? _tut;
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

  /// Fér hra (specs/table.md 4.9, mlyn.md "Průvodce"): pieces the rules seat [rulesSeat] starts without because
  /// the other physical seat is helped by 2 or more.
  int _fewer(Seat rulesSeat) {
    final helped = phys(rulesSeat).other;
    return _s.tuning.handicap.board.fewerPieces[handicapEdge(helped)];
  }

  static int? _teamOn(String? board, int p) => switch (board?[p]) {
    'a' => 0,
    'b' => 1,
    _ => null,
  };

  List<int> _stonesOf(String board, Seat seat) => [
    for (var i = 0; i < 24; i++)
      if (board[i] == seat.id) i,
  ];

  /// Who plays which role of an event (7.3): the stone that moved, the taken one, both teams.
  RoleCast _cast(GameEvent e, MlynV2Action a) {
    final board = _game.state.board;
    final seat = e.seat ?? Seat.a;
    return {
      'actor': a.by == null ? const <int>[] : [a.to],
      'victim': e.type == GameEventType.captured ? e.cells : const [],
      'team_of_actor': _stonesOf(board, seat),
      'team_of_victim': _stonesOf(board, seat.other),
    };
  }

  /// Two neighbouring figures of a team chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null) return;
    final board = _game.state.board;
    final pairs = <(Object, Object)>[];
    for (var i = 0; i < 24; i++) {
      final ti = _teamOn(board, i);
      if (ti == null) continue;
      for (final j in adjacency[i]) {
        if (j > i && _teamOn(board, j) == ti) pairs.add((i, j));
      }
    }
    final d = _director.idle(_frame.value, pairs);
    if (d != null) {
      _cues.apply(d, _frame.value);
      _babble(d);
    }
  }

  /// Figures cued to babble speak in their voice (7.4).
  void _babble(Direction d) {
    final board = _game.state.board;
    for (final c in d.cues) {
      final p = c.figure;
      if (!c.babble || p is! int) continue;
      final team = _teamOn(board, p);
      if (team == null) continue;
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(team, Role.pawn, voices) ?? roleVoice(Role.pawn, voices), p);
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
    if (clock.elapsed.inSeconds >= _s.tuning.games.mlyn.timeCapS) {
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
    final shown = _game.removing;
    final events = move();
    final a = _game.lastMove;
    if (events == null || a == null) {
      setState(() {});
      return;
    }
    _hint = null;
    setState(() => _anim = (before: before, action: a, shown: shown, t0: _frame.value));
    if (!a.places) _cues.move(a.from, a.to);
    final d = _director.react(events, _frame.value, (e) => _cast(e, a));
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
    final ms = ((a.remove >= 0 ? 2 : 1) * _segS * 1000).round() + 120;
    Future.delayed(Duration(milliseconds: ms), () {
      if (!mounted) return;
      setState(() => _anim = null);
      afterMove();
    });
  }

  void _onTable(SeatPointer p, MlynView view) {
    if (p.phase != PointerPhase.up && p.phase != PointerPhase.down) return;
    final g = _game;
    final pt = view.pointAt(p.local, targets: g.targets, snapCells: _t.snapCells);
    if (pt < 0) return;
    final completes = g.removing || g.placing || g.from >= 0;
    if (p.phase == PointerPhase.down && completes && g.targets.contains(pt)) return; // finish on lift
    if (p.phase == PointerPhase.up && (!completes || pt == g.from || !g.targets.contains(pt))) return;
    _play(() => g.tap(pt));
  }

  void _askHint(Seat phys) {
    if (_game.removing || !takeHint(phys, _physToMove)) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    final a = h.action;
    _hintTimer?.cancel();
    setState(
      () => _hint = (
        points: [if (!a.places) a.from, a.to, if (a.remove >= 0) a.remove],
        text: tr(_loc, hintKey(h.reason)),
        seat: phys,
      ),
    );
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
            side / 7,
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
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy && !_tutorialMoved ? Seat.a : null)
                  : touchFor(_physToMove, busy: _anim != null || seesaw.swinging),
              onTable: (p) => _onTable(p, _view(side)),
            ),
          );
        },
      ),
    );
  }

  MlynView _view(double side) => MlynView(
    side,
    flip: flip,
    projection: TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(double side) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) {
      final view = _view(side);
      final g = _game;
      final live = phase == TablePhase.play && _anim == null && !isGuide(_physToMove ?? Seat.a);
      final last = g.lastMove;
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: BoardPainter(
                view: view,
                deg: seesaw.deg,
                thickness: _t.tilt.thickness,
                highlights: live && !g.removing && (g.placing || g.from >= 0) ? g.targets : const {},
                takeable: live && g.removing ? g.targets : const {},
                selected: _hint?.points ?? [if (g.from >= 0) g.from, if (g.removing) g.to],
                lastMove: last == null || last.by == null ? const [] : [if (!last.places) last.from, last.to],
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

  bool get _busy => _anim != null;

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
    final st = _game.state;
    String? notice;
    if (_hint != null && _hint!.seat == phys) {
      notice = _hint!.text;
    } else if (toMove && _game.removing) {
      notice = tr(_loc, MessageKey.mlynTake);
    } else if (toMove && _game.placing) {
      notice = tr(_loc, MessageKey.mlynPlace);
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
        score: '${stonesOn(st.board, rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(phys),
        hand: st.hand(rulesSeat) > 0 ? HandStones(count: st.hand(rulesSeat), seat: rulesSeat, size: _t.buttonDp) : null,
        hintsLeft: hintBadge(phys),
        onHint: toMove && !_game.removing ? () => _askHint(phys) : null,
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
