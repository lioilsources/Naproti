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

import 'pack_paint.dart';
import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

part 'pile.dart';

/// Sirky at the table (specs/games/sirky.md v2): the pile lies in the middle, the mover picks 1–3 matches
/// on the table and confirms in their own apron; won rounds are tallied along each edge.
class SirkyGame extends StatefulWidget {
  const SirkyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, rim, matches, the teams' kings on the won rounds); null draws everything by code.
  final Skin? skin;

  /// Called with each new state (tests and the Gallery inspect it).
  final void Function(SirkyV2State state)? onState;

  @override
  State<SirkyGame> createState() => _SirkyGameState();
}

class _SirkyGameState extends State<SirkyGame> with TickerProviderStateMixin, TableShell<SirkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesSirky get _sirky => _s.tuning.games.sirky;
  String get _loc => locale;

  final _rules = SirkyTable();
  late SirkyV2State _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Matches laid out this round ([_laid]) and the slots still on the table.
  int _laid = 0;
  List<int> _slots = const [];
  final Set<int> _selected = {};
  ({List<int> slots, Seat toward, double t0})? _anim;
  bool _roundPause = false;
  ({List<int> slots, String text, Seat seat})? _hint;
  Timer? _hintTimer, _moveTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
    _loadSkin();
  }

  SirkyArt _art = SirkyArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  SirkyArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadSirkyArt(skin);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.start(SirkyConfig.fromTuning(_sirky), roundSeed);
    resetShell(first: first);
    _moveTimer?.cancel();
    _anim = null;
    _roundPause = false;
    _hint = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['sirky']!, SirkyTutorial(_rules), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    _layOut();
    widget.onState?.call(_st);
  }

  TutorialRun<SirkyV2State, SirkyV2Action>? _tut;
  bool _tutorialSeen = false;

  /// Plays the guide's demo of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    _moveTimer?.cancel();
    _moveTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _tut != tut || _busy) return;
      final before = tut.state;
      final a = tut.playDemo();
      _show(before, a, tut.state, _slots.sublist(_slots.length - a.take), then: () {});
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
      _roundPause = false;
      _layOut();
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      _tut = null;
      tutorialActive = false;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  void _layOut() {
    _laid = _st.left;
    _slots = [for (var i = 0; i < _laid; i++) i];
    _selected.clear();
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _moveTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);
  bool get _busy => _anim != null || _roundPause;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _sirky.timeCapS) {
      _apply(const SirkyV2Action.timeout(), const []);
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _busy ? null : _physToMove, () {
      final a = _rules.aiAction(_st, rulesOf(mover), _s.aiLevel, _ai[rulesOf(mover)]!);
      _apply(a, _slots.sublist(_slots.length - a.take));
    });
  }

  /// Applies [a]; [taken] are the slots that leave the table.
  void _apply(SirkyV2Action a, List<int> taken) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    if (a.by == null) {
      _st = next;
      widget.onState?.call(_st);
      _hintTimer?.cancel();
      afterMove();
      return;
    }
    shellEvents(_rules.events(prev, a, next));
    _show(prev, a, next, taken, then: afterMove);
  }

  /// Shows [a] from [prev] to [next]: the [taken] matches slide to the taker, a finished round pauses, then [then]
  /// (the game flow, or the tutorial).
  void _show(SirkyV2State prev, SirkyV2Action a, SirkyV2State next, List<int> taken, {required VoidCallback then}) {
    final mover = phys(a.by!);
    _st = next;
    widget.onState?.call(_st);
    _hintTimer?.cancel();
    _s.sound.play('place');
    setState(() {
      _hint = null;
      _selected.clear();
      _slots = [
        for (final i in _slots)
          if (!taken.contains(i)) i,
      ];
      _anim = (slots: taken, toward: mover, t0: _frame.value);
    });
    final ended = _rules.roundEnded(prev, _st);
    _moveTimer = Timer(Duration(milliseconds: _sirky.takeMs), () {
      if (!mounted) return;
      setState(() {
        _anim = null;
        _roundPause = ended && !_st.over;
      });
      if (!_roundPause) {
        then();
        return;
      }
      _s.sound.play('flip');
      _moveTimer = Timer(Duration(milliseconds: _sirky.roundPauseMs), () {
        if (!mounted) return;
        setState(() {
          _roundPause = false;
          _layOut();
        });
        then();
      });
    });
  }

  void _onTable(SeatPointer p, _Pile pile) {
    if (p.phase != PointerPhase.down) return;
    final i = pile.hit(p.local, _slots);
    if (i == null) return;
    setState(() {
      _hint = null;
      if (!_selected.remove(i) && _selected.length < _rules.maxTake(_st)) _selected.add(i);
    });
  }

  void _confirm(Seat p) {
    if (_physToMove != p || _busy || !playing || _selected.isEmpty) return;
    final taken = _selected.toList()..sort();
    final a = SirkyV2Action(_st.turn, taken.length);
    final tut = _tut;
    if (tut == null) {
      _apply(a, taken);
      return;
    }
    final before = _st;
    if (tut.tryMove(a)) {
      _show(
        before,
        a,
        tut.state,
        taken,
        then: () => _moveTimer = Timer(const Duration(milliseconds: 600), () => mounted ? _tutorialNext() : null),
      );
    } else {
      // A wrong try changes nothing (8.1): the picked matches drop back.
      setState(_selected.clear);
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(
      _st,
      seat,
      _s.tuning.ai.hintLevel,
      seatAiPrng(_s.seed ^ (_st.round * 64 + _st.left), seat),
    );
    final key = hintKey(_rules.explain(_st, a));
    final slots = _slots.sublist(_slots.length - a.take);
    _hintTimer?.cancel();
    setState(() {
      _hint = (slots: slots, text: tr(_loc, key), seat: p);
      _selected
        ..clear()
        ..addAll(slots);
    });
    guideSpeak(key);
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
            square: false,
            aspect: _sirky.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          final flat = _Pile(size, n: _laid, maxStart: _sirky.maxStart, projection: _flat(size));
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  math.min(flat.cellW, flat.cellH),
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: _table(size),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => _tut != null
                  ? TurnTouch(_tut!.waitsForPlayer && !_busy ? Seat.a : null)
                  : touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _pileOf(size)),
            ),
          );
        },
      ),
    );
  }

  TableProjection _flat(Size size) => TableProjection(size, deg: 0, camera: _t.tilt.camera);

  _Pile _pileOf(Size size) => _Pile(
    size,
    n: _laid,
    maxStart: _sirky.maxStart,
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(Size size) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(size: size, painter: _PilePainter(this, _pileOf(size))),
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
          onNext: !_busy && !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final max = _rules.maxTake(_st);
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (toMove) {
      notice = tr(_loc, MessageKey.sirkyPick, {'n': max});
    } else if (phase == TablePhase.play && _st.round == 1 && _st.left == _rules.config.start) {
      notice = tr(_loc, MessageKey.sirkyLast);
    }
    final canTake = toMove && !_busy && _selected.isNotEmpty && !isGuide(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.rounds(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: toMove && !isGuide(p)
            ? Align(
                child: Semantics(
                  button: true,
                  label: tr(_loc, MessageKey.sirkyTake, {'n': _selected.length}),
                  child: GlyphButton(
                    glyph: Glyph.yes,
                    size: _t.buttonDp,
                    strong: true,
                    onTap: canTake ? () => _confirm(p) : null,
                  ),
                ),
              )
            : null,
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The world art Sirky uses (specs/pack.md slots); whatever is missing stays drawn by code.
class SirkyArt {
  ui.Image? table, edge;

  /// One match standing upright, head up (`props.match`).
  ui.Image? match;

  /// The teams' kings (0 = seat A's team) on the tallies of won rounds.
  final Map<int, ui.Image> kings = {};

  /// How many pack images are in use.
  int get count => [table, edge, match].whereType<ui.Image>().length + kings.length;
}

/// Loads Sirky's art from [skin]; images are decoded once here, never per frame.
Future<SirkyArt> loadSirkyArt(Skin skin) async {
  final art = SirkyArt()
    ..table = await skin.image('board.table')
    ..edge = await skin.image('board.edge')
    ..match = await skin.image('props.match');
  for (final team in const [0, 1]) {
    final king = await skin.portrait(team, Role.king);
    if (king != null) art.kings[team] = king.still;
  }
  return art;
}
