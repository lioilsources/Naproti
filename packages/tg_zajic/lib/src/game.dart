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

import 'board.dart';
import 'rules.dart';
import 'session.dart';
import 'tutorial.dart';

part 'stage.dart';

const _moveS = 0.32;

/// Hounds are `pawn` of team A, the hare `runner` of team B (spec "Sloty").
const _hound = (team: 0, role: Role.pawn), _hare = (team: 1, role: Role.runner);

/// Zajíc a psi at the table (specs/games/zajic.md): the 11-point board on the seesaw, hounds and hare as figures,
/// hints, undo, the guide in solo, two games with swapped roles.
class ZajicGame extends StatefulWidget {
  const ZajicGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  /// The world's art; without it the figures are L0.
  final Skin? skin;

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(ZajicState state)? onState;

  @override
  State<ZajicGame> createState() => _ZajicGameState();
}

class _ZajicGameState extends State<ZajicGame> with TickerProviderStateMixin, TableShell<ZajicGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _tut != null ? null : _game.result;
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;

  late ZajicSession _game;
  TutorialRun<ZajicState, ZajicAction>? _tut;
  bool _tutorialSeen = false;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  late final _director = Director(
    prng: Prng(_s.seed ^ 0x2A1C),
    tuning: _s.tuning.figures,
    teamOf: (f) => switch (_st.board[f as int]) {
      'p' => 0,
      'z' => 1,
      _ => null,
    },
  );
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);

  int _selected = -1;
  ({int from, int to})? _last;
  ({String board, int from, int to, double t0})? _anim;
  ({ZajicAction action, String text, Seat seat})? _hint;
  Seat? _undoAsk; // physical seat waiting for the other's confirmation
  Timer? _hintTimer;
  double _swingT0 = -10;

  /// Games won per physical seat in this match (two games with swapped roles, spec "Naproti").
  final Map<Seat, int> _wins = {Seat.a: 0, Seat.b: 0};

  ZajicState get _st => _tut?.state ?? _game.state;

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
    for (final f in [_hound, _hare]) {
      final sheet = await skin.figure(f.team, f.role);
      if (sheet != null) _figurePainter.sheets[(f.team, f.role)] = sheet;
    }
    if (mounted) setState(() {});
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    final g = _s.tuning.games.zajic;
    final config = ZajicConfig(
      aiDepth: g.aiDepth,
      aiErrorPct: g.aiErrorPct,
      aiNodes: g.aiNodes,
      stallLimit: g.stallLimit,
      fastPlies: g.fastPlies,
    );
    _game = ZajicSession(config: config, seed: roundSeed);
    resetShell(first: first); // the draw decides the roles; a rematch swaps them
    _selected = -1;
    _last = null;
    _anim = null;
    _hint = null;
    _undoAsk = null;
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['zajic']!, ZajicTutorial(_game.rules, config), _game.state);
      tutorialActive = true;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _anim != null) return;
      final before = tut.state.board;
      final a = tut.playDemo();
      _animate(before, a, then: () {});
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) return _endTutorial();
    setState(() {
      tut.next();
      _selected = -1;
      _last = null;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() => setState(() {
    tutorialEnded(completed: _tut?.done ?? false);
    _tut = null;
    _tutorialSeen = true;
    _start(first: true);
  });

  List<int> _piecesOf(Seat seat) => [
    for (var i = 0; i < zajicPoints; i++)
      if (_st.board[i] == (seat == Seat.a ? 'p' : 'z')) i,
  ];

  /// Two neighbouring hounds chat after a quiet spell (7.3 idle).
  void _idle() {
    if (!playing || _anim != null || _tut != null) return;
    final hounds = _piecesOf(Seat.a);
    final pairs = <(Object, Object)>[
      for (final i in hounds)
        for (final j in zajicAdjacency[i])
          if (j > i && hounds.contains(j)) (i, j),
    ];
    final d = _director.idle(_frame.value, pairs);
    if (d == null) return;
    _cues.apply(d, _frame.value);
    _babble(d);
  }

  /// Figures cued to babble speak in their voice (7.4).
  void _babble(Direction d) {
    for (final c in d.cues) {
      final p = c.figure;
      if (!c.babble || p is! int || _st.board[p] == '.') continue;
      final f = _st.board[p] == 'p' ? _hound : _hare;
      final voices = _s.tuning.sound.voices;
      figureBabble(widget.skin?.voiceOf(f.team, f.role, voices) ?? roleVoice(f.role, voices), p);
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
    if (!mounted || _tut != null) return;
    if (finishIfOver(_game.result != null)) {
      final w = resignedWinner ?? (_st.winner == null ? null : phys(_st.winner!));
      if (w != null) _wins[w] = _wins[w]! + 1;
      return;
    }
    if (clock.elapsed.inSeconds >= _s.tuning.games.zajic.timeCapS) {
      setState(_game.timeout);
      afterMove();
      return;
    }
    final mover = _physToMove!;
    _swingT0 = _frame.value;
    swingAndGuide(mover, () => _anim == null ? _physToMove : null, () {
      _play(_game.aiMove(rulesOf(mover), _s.aiLevel));
    });
  }

  void _play(ZajicAction a) {
    final before = _st.board;
    final events = _game.play(a);
    shellEvents(events);
    widget.onState?.call(_st);
    _hint = null;
    _cues.move(a.from, a.to);
    _s.sound.play('place');
    final d = _director.react(events, _frame.value, (e) {
      final seat = e.seat ?? a.by!;
      return {
        'actor': seat == a.by ? [a.to] : const [],
        'team_of_actor': _piecesOf(seat),
        'team_of_victim': _piecesOf(seat.other),
      };
    });
    _cues.apply(d, _frame.value);
    _babble(d);
    _animate(before, a, then: afterMove);
  }

  /// Moves a piece on screen from [before] without the game flow, then calls [then].
  void _animate(String before, ZajicAction a, {required VoidCallback then}) {
    setState(() {
      _selected = -1;
      _last = (from: a.from, to: a.to);
      _anim = (board: before, from: a.from, to: a.to, t0: _frame.value);
    });
    widget.onState?.call(_st);
    Future.delayed(Duration(milliseconds: (_moveS * 1000).round() + 60), () {
      if (!mounted) return;
      setState(() => _anim = null);
      then();
    });
  }

  List<ZajicAction> get _legal => _tut != null ? _tut!.adapter.legal(_st) : _game.legal;

  Set<int> get _targets => _selected < 0
      ? const {}
      : {
          for (final a in _legal)
            if (a.from == _selected) a.to,
        };

  void _onTable(SeatPointer p, ZajicView view) {
    if (p.phase != PointerPhase.down) return;
    final pt = view.pointAt(p.local, targets: _targets, snapCells: _t.snapCells);
    if (pt < 0) return;
    if (_targets.contains(pt)) {
      final a = ZajicAction(_st.turn, _selected, pt);
      final tut = _tut;
      if (tut == null) return _play(a);
      _selected = -1;
      final before = _st.board;
      if (tut.tryMove(a)) {
        _cues.apply(
          Direction(
            cues: [Cue(a.from, clip: 'cheer', bubble: 'star')],
          ),
          _frame.value,
        );
        _animate(before, a, then: () => Future.delayed(const Duration(milliseconds: 600), _tutorialNext));
      } else {
        // A wrong try changes nothing: the piece only shakes its head (8.1).
        setState(() => _cues.apply(Direction(cues: [Cue(a.from, clip: 'sad')]), _frame.value));
      }
      return;
    }
    final own = _legal.any((a) => a.from == pt);
    setState(() => _selected = own && pt != _selected ? pt : -1);
  }

  void _askHint(Seat p) {
    if (_anim != null || !takeHint(p, _physToMove)) return;
    final h = _game.hint(_s.tuning.ai.hintLevel);
    final reason = hintKey(h.reason);
    _hintTimer?.cancel();
    setState(() => _hint = (action: h.action, text: tr(locale, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  void _undo(Seat p, {bool confirmed = false}) {
    if (!_game.canUndo || _anim != null) return;
    if (undoNeedsConfirm(p) && !confirmed) {
      setState(() => _undoAsk = p);
      return;
    }
    guideTimer?.cancel();
    setState(() {
      _game.undoFor(rulesOf(p));
      _undoAsk = null;
      _selected = -1;
      _last = null;
      _hint = null;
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
                  side / zajicLattice,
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

  void _keepMove() => setState(() => _undoAsk = null);
}
