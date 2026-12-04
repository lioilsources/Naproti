import 'dart:async';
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
import 'table_view.dart';
import 'tutorial.dart';

/// Rychlík at the table (specs/games/rychlik.md): both seats play at once from their open rows onto the two centre
/// piles. Drag a card onto a pile, or tap it (one fitting pile = played, two = selected, then tap a pile).
/// The table flips the side cards after `stall_ms` of nobody being able to play; in solo the guide acts
/// `ai_react_ms` after the last change.
class RychlikGame extends StatefulWidget {
  const RychlikGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, rim, each team's king in its apron); null draws everything by code (L0).
  final Skin? skin;

  /// Called after every state change (tests and the Gallery).
  final void Function(RychlikState state)? onState;

  @override
  State<RychlikGame> createState() => _RychlikGameState();
}

class _Drag {
  _Drag(this.seat, this.slot, this.start) : at = start;

  final Seat seat;
  final int slot;
  final Offset start;
  Offset at;
  bool moved = false;
}

class _RychlikGameState extends State<RychlikGame> with TickerProviderStateMixin, TableShell<RychlikGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesRychlik get _g => _s.tuning.games.rychlik;

  final _rules = RychlikRules();
  late RychlikState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// Play time in ms (paused time does not count); drives stall, guide and time cap.
  int _ms = 0;
  Duration _last = Duration.zero;
  int? _stallSince;
  int _aiAt = 0;

  final Map<int, _Drag> _drags = {};
  final Map<Seat, int> _selected = {};
  final Map<(Seat, int), int> _shaking = {};
  ({Seat seat, int slot, int pile})? _hint;
  ({Seat phys, String text})? _hintText;
  Timer? _hintTimer;

  /// Play time of the last change of the pile tops: "Fér hra" (postřeh) counts from it.
  int _topsAt = 0;

  /// Plays of the stronger seat waiting for its delay ("Fér hra"), by rules seat.
  final Map<Seat, ({int slot, int pile, int due})> _held = {};

  TutorialRun<RychlikState, RychlikAction>? _tut;
  bool _tutorialSeen = false;

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker(_onFrame)..start();
    _start(first: true);
    _loadSkin();
  }

  RychlikArt _art = RychlikArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  RychlikArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadRychlikArt(skin);
    if (mounted) setState(() => _art = art);
  }

  /// Who plays this seat: its team's king from the world pack, or nothing (the apron's L0 avatar suffices).
  Widget? _who(Seat p) {
    final team = rulesOf(p) == Seat.a ? 0 : 1;
    final img = _art.kings[team];
    return img == null ? null : SeatPortrait(image: img, team: team, size: tableTuning.buttonDp);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init({
      'ranks': _g.ranks,
      'colors': _g.colors,
      'hand': _g.hand,
      'row': _g.row,
      'wrap': _g.wrap,
      'maxStalls': _g.maxStalls,
      'nearWin': _g.nearWin,
      'streak': _g.streak,
      'aiMissPct': _g.aiMissPct,
      'aiSmartFrom': _g.aiSmartFrom,
      'starMargin': _g.starMargin,
    }, roundSeed);
    _ms = 0;
    _stallSince = null;
    _topsAt = 0;
    _aiAt = _react + _delayFor(Seat.b);
    _drags.clear();
    _selected.clear();
    _shaking.clear();
    _held.clear();
    _clearHint();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['rychlik']!, RychlikTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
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
      if (!mounted || _tut != tut) return;
      final a = tut.playDemo();
      _s.sound.play(a.op == RychlikOp.flip ? 'flip' : 'place');
      setState(() => _st = tut.state);
      widget.onState?.call(_st);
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
      _selected.clear();
      _drags.clear();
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

  /// "Fér hra" (postřeh, specs/table.md 4.9): the stronger physical seat sees each new top this much later.
  int _delayFor(Seat physSeat) => _s.tuning.handicap.postreh.delayMs[handicapEdge(physSeat.other)];

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  int get _react => _g.aiReactMs[_s.aiLevel - 1];

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _onFrame(Duration elapsed) {
    final dt = (elapsed - _last).inMilliseconds;
    _last = elapsed;
    if (!playing || _st.over) return;
    _ms += dt;
    if (_tut != null) {
      _frame.value++;
      return;
    }
    if (_ms >= _g.timeCapS * 1000) {
      _apply(const RychlikAction.timeout());
      return;
    }
    if (_rules.stalled(_st)) {
      if (_stallSince == null) setState(() => _stallSince = _ms);
      if (_ms - _stallSince! >= _g.stallMs) {
        _stallSince = null;
        _apply(const RychlikAction.flip());
        if (_st.over) return;
      }
    } else {
      if (_stallSince != null) setState(() => _stallSince = null);
    }
    for (final e in _held.entries.where((e) => _ms >= e.value.due).toList()) {
      _held.remove(e.key);
      _tryPlay(e.key, e.value.slot, e.value.pile);
      if (_st.over) return;
    }
    if (_s.mode == SeatMode.solo && _ms >= _aiAt) {
      final seat = rulesOf(Seat.b);
      final a = _rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!);
      _aiAt = _ms + _react;
      if (a.op == RychlikOp.play) _apply(a);
      if (_st.over) return;
    }
    _frame.value++;
  }

  void _apply(RychlikAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    for (final e in events) {
      switch (e.type) {
        case GameEventType.moved:
          _s.sound.play('place');
        case GameEventType.blocked:
          _s.sound.play('flip');
        default:
      }
    }
    setState(() {
      _st = next;
      if (_hint != null && (a.op != RychlikOp.play || a.pile == _hint!.pile)) _clearHint();
      // A played or refilled place loses its selection; drags of other places keep going.
      if (a.op == RychlikOp.play) {
        if (_selected[a.by!] == a.slot) _selected.remove(a.by!);
        _drags.removeWhere((_, d) => d.seat == a.by && d.slot == a.slot);
      }
    });
    if (a.op == RychlikOp.play || a.op == RychlikOp.flip) {
      _topsAt = _ms;
      _aiAt = _ms + _react + _delayFor(Seat.b);
    }
    widget.onState?.call(_st);
    shellEvents(events);
    if (next.over) afterMove();
  }

  /// Plays [slot] of [seat] on [pile] when it still fits; otherwise the card shakes back (spec "Souběh").
  void _tryPlay(Seat seat, int slot, int pile) {
    final card = _st.rowOf(seat)[slot];
    if (card < 0) return;
    final tut = _tut;
    if (tut != null) {
      if (tut.tryMove(RychlikAction.play(seat, slot, pile))) {
        _s.sound.play('place');
        setState(() {
          _st = tut.state;
          _selected.remove(seat);
        });
        widget.onState?.call(_st);
        Future.delayed(const Duration(milliseconds: 600), () => mounted && _tut == tut ? _tutorialNext() : null);
      } else {
        // A wrong try changes nothing: the card only shakes (8.1).
        _shake(seat, slot);
      }
      return;
    }
    final due = _topsAt + _delayFor(phys(seat));
    if (_ms < due) {
      // Fér hra: the stronger seat's play counts only after its delay, if it still fits then.
      _held[seat] = (slot: slot, pile: pile, due: due);
      return;
    }
    if (_st.config.fits(card, _st.top(pile))) {
      _apply(RychlikAction.play(seat, slot, pile));
    } else {
      _shake(seat, slot);
    }
  }

  void _shake(Seat seat, int slot) => setState(() => _shaking[(seat, slot)] = _ms);

  List<int> _fitting(Seat seat, int slot) {
    final card = _st.rowOf(seat)[slot];
    return [
      for (var p = 0; p < 2; p++)
        if (card >= 0 && _st.config.fits(card, _st.top(p))) p,
    ];
  }

  void _onTable(SeatPointer p, RychlikTable view) {
    if (!playing || _st.over || isGuide(p.seat)) return;
    if (_tut != null && (p.seat != Seat.a || _tut!.done || !_tut!.waitsForPlayer)) return;
    final seat = rulesOf(p.seat);
    final at = flip ? Offset(view.size.width - p.local.dx, view.size.height - p.local.dy) : p.local;
    switch (p.phase) {
      case PointerPhase.down:
        final slot = view.slotAt(seat, at);
        if (slot >= 0 && _st.rowOf(seat)[slot] >= 0) {
          if (_drags.values.any((d) => d.seat == seat && d.slot == slot)) return;
          _drags[p.pointer] = _Drag(seat, slot, at);
          _frame.value++;
          return;
        }
        final pile = view.pileAt(at);
        final sel = _selected.remove(seat);
        if (pile >= 0 && sel != null) {
          _tryPlay(seat, sel, pile);
        } else {
          setState(() {});
        }
      case PointerPhase.move:
        final d = _drags[p.pointer];
        if (d == null) return;
        d.at = at;
        if ((at - d.start).distance > view.cardW * 0.3) d.moved = true;
        _frame.value++;
      case PointerPhase.up:
        final d = _drags.remove(p.pointer);
        if (d == null) return;
        final pile = view.pileAt(at);
        if (d.moved) {
          if (pile >= 0) _tryPlay(d.seat, d.slot, pile);
          setState(() {});
          return;
        }
        _tap(d.seat, d.slot);
      case PointerPhase.cancel:
        _drags.remove(p.pointer);
        _frame.value++;
    }
  }

  /// A tap on a card: one fitting pile plays it, two select it, none shakes it.
  void _tap(Seat seat, int slot) {
    final fit = _fitting(seat, slot);
    if (fit.length == 1) {
      _selected.remove(seat);
      _tryPlay(seat, slot, fit.single);
    } else if (fit.length == 2) {
      setState(() {
        if (_selected[seat] == slot) {
          _selected.remove(seat);
        } else {
          _selected[seat] = slot;
        }
      });
    } else {
      _selected.remove(seat);
      _shake(seat, slot);
    }
  }

  void _clearHint() {
    _hintTimer?.cancel();
    _hint = null;
    _hintText = null;
  }

  void _askHint(Seat phys) {
    if (!playing || _tut != null || !takeHint(phys, phys)) return;
    final seat = rulesOf(phys);
    final ai = seatAiPrng(_s.seed ^ (_st.plays[0] + _st.plays[1]), seat);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, ai);
    final key = a.op == RychlikOp.play ? hintKey(_rules.explain(_st, a)) : MessageKey.rychlikNothing;
    setState(() {
      _clearHint();
      if (a.op == RychlikOp.play) _hint = (seat: seat, slot: a.slot, pile: a.pile);
      _hintText = (phys: phys, text: tr(locale, key));
    });
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(_clearHint) : null);
  }

  Set<int> get _targets => {
    for (final e in _selected.entries) ..._fitting(e.key, e.value),
    for (final d in _drags.values) ..._fitting(d.seat, d.slot),
  };

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final t = tableTuning;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: t.apronMinDp,
            square: false,
            aspect: RychlikTable.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final view = RychlikTable(layout.table.size, places: _g.row);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) =>
                  CustomPaint(size: layout.table.size, painter: RychlikPainter(_scene(view), _frame)),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing
                  ? HalfTouch((local) => local.dy >= layout.table.height / 2 ? Seat.a : Seat.b)
                  : const TurnTouch(null),
              onTable: (p) => _onTable(p, view),
            ),
          );
        },
      ),
    );
  }

  RychlikScene _scene(RychlikTable view) => RychlikScene(
    state: _st,
    view: view,
    flip: flip,
    selected: Map.of(_selected),
    drags: [for (final d in _drags.values) (seat: d.seat, slot: d.slot, at: d.at)],
    shaking: Map.of(_shaking),
    targets: _targets,
    hint: _hint,
    now: _ms,
    bounceMs: _g.bounceMs,
    table: _art.table,
    edge: _art.edge,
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
          buttonDp: tableTuning.buttonDp,
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final on = phase == TablePhase.play;
    String? notice;
    if (_hintText != null && _hintText!.phys == p) {
      notice = _hintText!.text;
    } else if (on && _stallSince != null) {
      notice = tr(locale, MessageKey.rychlikStall);
    } else if (on && _st.plays[0] + _st.plays[1] == 0) {
      notice = tr(locale, MessageKey.rychlikGo);
    } else if (on) {
      notice = tr(locale, MessageKey.rychlikLeft, {'n': _st.left(rulesSeat)});
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.left(rulesSeat)}',
        toMove: playing,
        hand: _who(p),
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: on && !isGuide(p) ? () => _askHint(p) : null,
        onPause: on ? () => setPaused(true) : null,
      ),
    );
  }
}

/// The world art Rychlík uses (specs/pack.md slots); whatever is missing stays drawn by code.
class RychlikArt {
  ui.Image? table, edge;

  /// The teams' kings (0 = seat A's team) in the aprons: who plays.
  final Map<int, ui.Image> kings = {};

  /// How many pack images are in use.
  int get count => [table, edge].whereType<ui.Image>().length + kings.length;
}

/// Loads Rychlík's art from [skin]; images are decoded once here, never per frame.
Future<RychlikArt> loadRychlikArt(Skin skin) async {
  final art = RychlikArt()
    ..table = await skin.image('board.table')
    ..edge = await skin.image('board.edge');
  for (final team in const [0, 1]) {
    final king = await skin.portrait(team, Role.king);
    if (king != null) art.kings[team] = king.still;
  }
  return art;
}
