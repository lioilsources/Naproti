import 'dart:async';
import 'dart:math' as math;

import 'package:dice_kit/dice_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'painter.dart';
import 'path.dart';
import 'rules.dart';
import 'tutorial.dart';

part 'stage.dart';

/// Hadi a žebříky at the table (specs/games/zebriky.md): a spiral path on the seesaw, each seat taps its own die.
class ZebrikyGame extends StatefulWidget {
  const ZebrikyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin, this.faces});

  /// The world's art; without it the figures are L0.
  final Skin? skin;
  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(ZebrikyState state)? onState;

  /// The die to start with (4, 6 or 8); null = `games.zebriky.faces`.
  final int? faces;

  @override
  State<ZebrikyGame> createState() => _ZebrikyGameState();
}

/// A figure's way on screen after a roll, in fractions of the table side: points, seconds per segment, hop or slide.
typedef _Walk = ({int seat, List<Offset> pts, List<double> durs, List<bool> hops, double t0});

class _ZebrikyGameState extends State<ZebrikyGame> with TickerProviderStateMixin, TableShell<ZebrikyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesZebriky get _g => _s.tuning.games.zebriky;

  final _rules = ZebrikyRules();
  late ZebrikyState _st;
  late int _faces = widget.faces ?? _g.faces;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _sprites = FigureSprites.l0();
  late final _figurePainter = FigurePainter(_sprites);
  final _dice = DicePainter();
  SpriteSheet? _dieSheet;
  late final _director = Director(prng: Prng(_s.seed ^ 0x51ED), tuning: _s.tuning.figures, teamOf: (f) => f as int);
  late final _cues = StageCues(bubbleS: _s.tuning.figures.bubbleS);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  ZebrikyBoard? _board;
  final List<Timer> _timers = [];

  _Walk? _walk;
  ({Seat seat, int face, double t0})? _roll;
  final Map<Seat, int> _shown = {};
  ({Seat seat, String text})? _hint;
  Timer? _hintTimer;

  /// Games won per physical seat in this match.
  final Map<Seat, int> _wins = {Seat.a: 0, Seat.b: 0};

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

  /// Pawns of both teams from the world pack (9.2); the rest stays L0.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final team in [0, 1]) {
      final sheet = await skin.figure(team, Role.pawn);
      if (sheet != null) _figurePainter.sheets[(team, Role.pawn)] = sheet;
    }
    await _loadDie();
  }

  Future<void> _loadDie() async {
    final sheet = await widget.skin?.die('d$_faces');
    if (mounted) setState(() => _dieSheet = sheet);
  }

  DieType get _dieType => switch (_faces) {
    4 => DieType.d4,
    8 => DieType.d8,
    _ => DieType.d6,
  };

  Map<String, Object?> get _config => {
    'faces': _faces,
    'bounce': _g.bounce,
    'layouts': [_g.layout1, _g.layout2, _g.layout3],
  };

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _cancelTimers();
    _st = _rules.init(_config, roundSeed);
    resetShell(first: first);
    _walk = null;
    _roll = null;
    _hint = null;
    _shown.clear();
    _cues.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['zebriky']!, ZebrikyTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<ZebrikyState, ZebrikyAction>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    _timers.add(
      Timer(const Duration(milliseconds: 900), () {
        if (!mounted || _tut != tut || _busy) return;
        final before = tut.state;
        final a = tut.playDemo();
        _show(before, a, tut.state, then: () {});
      }),
    );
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
      _shown.clear();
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

  /// Before the first roll the die can change: d4 → d6 → d8 (spec "Config").
  void _chooseDie() {
    if (_st.plies != 0 || _busy || _tut != null) return;
    setState(() {
      _faces = switch (_faces) {
        4 => 6,
        6 => 8,
        _ => 4,
      };
      _st = _rules.init(_config, roundSeed);
      _shown.clear();
    });
    widget.onState?.call(_st);
    _loadDie();
  }

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  /// The two figures chat when they stand close (7.3 idle).
  void _idle() {
    if (!playing || _busy) return;
    final near = (_st.pos[0] - _st.pos[1]).abs() <= 2;
    final d = _director.idle(_frame.value, near ? const [(0, 1)] : const []);
    if (d != null) _cues.apply(d, _frame.value);
  }

  @override
  void dispose() {
    disposeShell();
    _cancelTimers();
    _hintTimer?.cancel();
    _ticker.dispose();
    _sprites.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _walk != null || _roll != null;

  @override
  void afterMove() {
    if (!mounted || _tut != null) return;
    if (finishIfOver(_st.over)) {
      final w = resignedWinner ?? (_st.winner == null ? null : phys(_st.winner!));
      if (w != null) _wins[w] = _wins[w]! + 1;
      return;
    }
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const ZebrikyAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(ZebrikyAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.by != null) shellEvents(_rules.events(prev, a, next));
    _show(prev, a, next, then: afterMove);
  }

  /// Shows [a] from [prev] to [next]: the die rolls, the figure walks and jumps, then [then] (the game flow, or the
  /// tutorial).
  void _show(ZebrikyState prev, ZebrikyAction a, ZebrikyState next, {required VoidCallback then}) {
    _st = next;
    widget.onState?.call(_st);
    _hint = null;
    final m = ZebrikyRules.moveOf(prev, _st);
    final board = _board;
    if (a.by == null || m == null || board == null) {
      then();
      return;
    }
    final seat = a.by!;
    final owner = phys(seat);
    final side = board.side;
    final pts = [board.at(m.from, owner) / side];
    final durs = <double>[], hops = <bool>[];
    for (final f in ZebrikyBoard.walkFields(m.from, m.landed, bounced: m.bounced)) {
      pts.add(board.at(f, owner) / side);
      durs.add(_g.stepMs / 1000);
      hops.add(true);
    }
    final walkS = durs.fold(0.0, (x, y) => x + y);
    if (m.end != m.landed) {
      final via = m.end < m.landed ? board.snake(m.landed, m.end).skip(1).toList() : [board.at(m.end, owner)];
      for (final p in via) {
        pts.add(p / side);
        durs.add(_g.jumpMs / 1000 / via.length);
        hops.add(false);
      }
    }
    final now = _frame.value;
    final rollS = _s.tuning.dice.rollMs / 1000;
    final totalS = rollS + durs.fold(0.0, (x, y) => x + y);
    setState(() {
      _roll = (seat: owner, face: m.face, t0: now);
      _walk = (seat: seat.index, pts: pts, durs: durs, hops: hops, t0: now + rollS);
    });
    _shown[owner] = m.face;
    _s.sound.play('roll');
    final events = _rules.events(prev, a, _st);
    Duration ms(double s) => Duration(milliseconds: (s * 1000).round());
    _timers.add(Timer(ms(rollS), () => mounted ? setState(() => _roll = null) : null));
    _timers.add(
      Timer(ms(rollS + walkS), () {
        if (!mounted) return;
        if (m.end != m.landed) _s.sound.play(m.end > m.landed ? 'place' : 'capture');
        final d = _director.react(events, _frame.value, (e) {
          final s = e.seat ?? seat;
          return {
            'actor': [s.index],
            'team_of_actor': [s.index],
            'team_of_victim': [s.other.index],
          };
        });
        _cues.apply(d, _frame.value);
        // The Director's guide line goes under the comment gap (8.3).
        final line = d.guideLine == null ? null : guideLineKey(d.guideLine!);
        if (line != null && _tut == null) guideCommentLine(line);
      }),
    );
    _timers.add(
      Timer(ms(totalS + 0.06), () {
        if (!mounted) return;
        setState(() => _walk = null);
        then();
      }),
    );
  }

  void _onTable(SeatPointer p, TableProjection pr) {
    final board = _board;
    if (p.phase != PointerPhase.down || board == null || _busy || p.seat != _physToMove) return;
    if ((pr.toBoard(p.local) - board.die(p.seat)).distance > board.dieSide) return;
    final tut = _tut;
    if (tut == null) {
      _apply(ZebrikyAction.roll(rulesOf(p.seat)));
      return;
    }
    final before = _st;
    final a = ZebrikyAction.roll(rulesOf(p.seat));
    if (tut.tryMove(a)) {
      _show(
        before,
        a,
        tut.state,
        then: () => _timers.add(Timer(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null)),
      );
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    _hintTimer?.cancel();
    setState(() => _hint = (seat: p, text: tr(locale, MessageKey.zebrikyHint)));
    guideSpeak(MessageKey.zebrikyHint);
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
          final board = _board?.side == side ? _board! : (_board = ZebrikyBoard(side, turns: _g.turns));
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  Size.square(side),
                  board.fieldR * 2,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.75,
                );
          return shellStack(
            layout: layout,
            table: _table(board),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _projection(side)),
            ),
          );
        },
      ),
    );
  }

  TableProjection _projection(double side) =>
      TableProjection(Size.square(side), deg: seesaw.deg, camera: _t.tilt.camera);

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
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : (toMove ? tr(locale, MessageKey.zebrikyRoll) : null);
    final choose = _tut == null && playing && _st.plies == 0 && !_busy && !isGuide(p) && (toMove || _s.mode == SeatMode.solo);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_wins[p]}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: choose
            ? _DieChoice(
                type: _dieType,
                size: _t.buttonDp,
                painter: _dice,
                label: tr(locale, MessageKey.zebrikyDie, {'die': 'd$_faces'}),
                onTap: _chooseDie,
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
