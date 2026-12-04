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

import 'card.dart';
import 'pack_paint.dart';
import 'rules.dart';
import 'tutorial.dart';

/// The rules config from the tuning (spec "Config"); [junior] picks order 3.
Map<String, Object?> postrehConfig(TuningGamesPostreh g, {required bool junior}) => {
  'order': junior ? g.orderJunior : g.order,
  'freezeTicks': g.freezeTicks,
  'showTicks': g.showTicks,
  'aiErrorPct': g.aiErrorPct,
  'starPct': g.starPct,
  'streak': g.streak,
};

/// Postřeh at the table (specs/games/postreh.md): the middle card on the table, each seat's own card in its apron.
/// Both seats tap at once on their own card; in solo the guide taps after its reaction time.
class PostrehGame extends StatefulWidget {
  const PostrehGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.onState,
    this.junior = false,
    this.skin,
  });

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (the table, each team's king in its apron); null draws everything by code (L0).
  final Skin? skin;
  final void Function(PostrehState state)? onState;

  /// Junior variant: order 3, four symbols per card.
  final bool junior;

  @override
  State<PostrehGame> createState() => _PostrehGameState();
}

class _PostrehGameState extends State<PostrehGame> with TickerProviderStateMixin, TableShell<PostrehGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPostreh get _g => _s.tuning.games.postreh;

  final _rules = PostrehRules();
  late PostrehState _st;
  late final TickLoop _loop;
  late Map<Seat, Prng> _ai;
  late Prng _react;
  int? _aiDue;

  /// A lit hint per physical seat: the middle card it was for and the symbol.
  final Map<Seat, ({int middle, int symbol})> _hint = {};
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play && _tut == null,
      ticks: _ticks,
      frame: () {},
    );
    _start(first: true);
    _loadSkin();
  }

  PostrehArt _art = PostrehArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  PostrehArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadPostrehArt(skin);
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
    _st = _rules.init(postrehConfig(_g, junior: widget.junior), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _react = Prng(roundSeed ^ 0x2E51);
    _aiDue = null;
    _shownAt = 0;
    _hint.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): small cards over the real rules, seat A at the bottom, no draw, no clock.
      _tut = TutorialRun(tutorials['postreh']!, PostrehTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PostrehState, PostrehAction>? _tut;
  bool _tutorialSeen = false;

  /// A demo is about to play, or the player's tap is done: taps wait for the next step.
  bool _tutBusy = false;

  /// Plays the guide's demo tap of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    _tutBusy = true;
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      _tutBusy = false;
      final a = tut.playDemo();
      _showTutorial(a);
    });
  }

  void _showTutorial(PostrehAction a) {
    final next = _tut!.state;
    _s.sound.play(next.scoreOf(a.by!) > _st.scoreOf(a.by!) ? 'capture' : 'flip');
    setState(() => _st = next);
    widget.onState?.call(_st);
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    _tutBusy = false;
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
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

  void _tutorialTap(PostrehAction a) {
    final tut = _tut!;
    if (!tut.waitsForPlayer || _tutBusy) return;
    if (tut.tryMove(a)) {
      _tutBusy = true;
      _showTutorial(a);
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted && _tut == tut) _tutorialNext();
      });
    } else {
      _s.sound.play('flip'); // a wrong try changes nothing (8.1)
    }
  }

  /// Tick at which the current middle card turned face up.
  int _shownAt = 0;

  /// Fér hra (8.4, `handicap.postreh`): the stronger physical seat [p] (the other seat is helped by `e`) sees each new
  /// middle card `delay_ms[e]` later: its own card stays face down and does not take taps until then. UI only; the
  /// rules and the vectors do not change.
  bool _held(Seat p) {
    if (_tut != null || _st.pause > 0 || _st.middle < 0) return false;
    final e = handicapEdge(p.other);
    if (e <= 0) return false;
    final ms = _s.tuning.handicap.postreh.delayMs[e];
    return _st.tick < _shownAt + (ms * _g.tickHz + 999) ~/ 1000;
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _hintTimer?.cancel();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(PostrehAction a) {
    final prev = _st;
    final heldBefore = [for (final p in Seat.values) _held(p)];
    _st = _rules.apply(prev, a);
    if ((prev.pause > 0 || prev.middle != _st.middle) && _st.pause == 0) _shownAt = _st.tick;
    final heldNow = [for (final p in Seat.values) _held(p)];
    final events = _rules.events(prev, a, _st);
    shellEvents(events);
    for (final e in events) {
      if (e.type == GameEventType.matched) _s.sound.play('capture');
      if (e.type == GameEventType.mismatched) _s.sound.play('flip');
    }
    if (a.op != PostrehOp.tick ||
        heldBefore[0] != heldNow[0] ||
        heldBefore[1] != heldNow[1] ||
        prev.pause != _st.pause ||
        prev.isFrozen(Seat.a) != _st.isFrozen(Seat.a) ||
        prev.isFrozen(Seat.b) != _st.isFrozen(Seat.b)) {
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const PostrehAction.timeout());
        break;
      }
      _apply(const PostrehAction.tick(1));
      _guide();
    }
  }

  /// Solo: the guide taps once its reaction time since the card turned up (or since its stop) has passed.
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    if (!_rules.canTap(_st, seat) || _held(Seat.b)) {
      _aiDue = null;
      return;
    }
    _aiDue ??= _st.tick + _reactTicks();
    if (_st.tick < _aiDue!) return;
    _aiDue = null;
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  int _reactTicks() {
    final base = (widget.junior ? _g.aiReactJuniorMs : _g.aiReactMs)[_s.aiLevel - 1];
    final ms = base + _react.nextInt(2 * _g.aiJitterMs + 1) - _g.aiJitterMs;
    return math.max(1, ms * _g.tickHz ~/ 1000);
  }

  bool _canTouch(Seat phys) {
    if (_tut != null) return playing && phys == Seat.a && _tut!.waitsForPlayer && !_tutBusy;
    return playing && !isGuide(phys) && _rules.canTap(_st, rulesOf(phys)) && !_held(phys);
  }

  PostrehLook _look(int card) => postrehLook(
    _st.look,
    card,
    _rules.symbolsOf(_st, card),
    minPct: _g.symbolScalePct[0],
    maxPct: _g.symbolScalePct[1],
  );

  void _tapOwn(Seat phys, Offset local, Size zone) {
    if (!_canTouch(phys)) return;
    final seat = rulesOf(phys);
    final c = _cardGeometry(zone);
    final sym = symbolAt(_look(_st.cardOf(seat)), c.centre, c.radius, local);
    if (sym == null) return;
    if (_tut != null) return _tutorialTap(PostrehAction.tap(seat, sym));
    _apply(PostrehAction.tap(seat, sym));
  }

  void _askHint(Seat phys) {
    if (_tut != null || !_canTouch(phys) || !spendHint(phys)) return;
    final action = PostrehAction.tap(rulesOf(phys), _rules.answer(_st, rulesOf(phys)));
    guideSpeak(hintKey(_rules.explain(_st, action)));
    setState(() => _hint[phys] = (middle: _st.middle, symbol: action.symbol));
    _hintTimer?.cancel();
    _hintTimer = Timer(Duration(milliseconds: _g.hintMs), () {
      if (mounted) setState(_hint.clear);
    });
  }

  static ({Offset centre, double radius}) _cardGeometry(Size zone) =>
      (centre: zone.center(Offset.zero), radius: math.min(zone.width, zone.height) * 0.46);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final t = tableTuning;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final usable = c.biggest.height - 2 * math.max(mq.padding.top, mq.padding.bottom);
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: t.apronMinDp + usable * _g.cardShare,
            puppets: _s.mode == SeatMode.loutky,
          );
          return shellStack(
            layout: layout,
            table: CustomPaint(size: layout.table.size, painter: _MiddlePainter(this, _art.table)),
            apron: _apron,
            router: SeatPointerRouter(layout: layout, touch: () => const TurnTouch(null), onTable: (_) {}),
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
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final seat = rulesOf(p);
    final frozen = playing && _st.isFrozen(seat);
    final start = _st.scoreA + _st.scoreB == 0 && !isGuide(p);
    final row = Apron(
      turned: false,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(seat)}',
        toMove: playing && !frozen,
        hand: _who(p),
        guide: isGuide(p),
        notice: frozen
            ? tr(locale, MessageKey.postrehWait)
            : start
            ? tr(locale, MessageKey.postrehFind)
            : null,
        hintsLeft: hintBadge(p),
        onHint: _canTouch(p) ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
    var hint = _hint[p];
    final won = _st.pause > 0 && _st.lastSeat == seat;
    // A tutorial step with `highlight: legal` lights the shared symbol like a hint.
    if (tut != null && tut.waitsForPlayer && !_tutBusy && tut.step.highlight == 'legal' && p == Seat.a) {
      hint = (middle: _st.middle, symbol: _rules.answer(_st, seat));
    }
    final held = _held(p);
    final card = LayoutBuilder(
      builder: (context, c) {
        final zone = c.biggest;
        return SeatPointerRouter(
          layout: TableLayout(apronA: Rect.zero, apronB: Rect.zero, table: Offset.zero & zone, size: zone),
          touch: () => _canTouch(p) ? TurnTouch(p) : const TurnTouch(null),
          onTable: (e) {
            if (e.phase == PointerPhase.down) _tapOwn(p, e.local, zone);
          },
          child: CustomPaint(
            size: zone,
            painter: _OwnPainter(
              look: held ? null : _look(_st.cardOf(seat)),
              geometry: _cardGeometry(zone),
              mark: won ? _st.lastSymbol : (hint != null && hint.middle == _st.middle ? hint.symbol : null),
              markColor: Color(won ? Tokens.colorPostrehMatch : Tokens.colorPostrehHint),
              dim: frozen,
            ),
          ),
        );
      },
    );
    final body = Column(
      children: [
        Expanded(
          child: ColoredBox(color: const Color(Tokens.colorUiApron), child: card),
        ),
        SizedBox(height: tableTuning.apronMinDp, child: row),
      ],
    );
    return _s.mode == SeatMode.naproti && p == Seat.b ? RotatedBox(quarterTurns: 2, child: body) : body;
  }
}

/// The middle card over the pile of cards still to come; face down while the won card shows.
class _MiddlePainter extends CustomPainter {
  _MiddlePainter(this.g, this.table);

  final _PostrehGameState g;

  /// The world's table surface (`board.table`), or null for the plain background.
  final ui.Image? table;

  @override
  void paint(Canvas canvas, Size size) {
    final s = g._st;
    final cloth = table;
    if (cloth != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.shortestSide * 0.04)),
        texturePaint(cloth, size.width * 0.5),
      );
    }
    final radius = math.min(size.width, size.height) * 0.42;
    final centre = size.center(Offset.zero) - Offset(0, radius * 0.06);
    paintPile(canvas, centre, radius, s.deck.length);
    if (s.middle < 0) return;
    paintCard(canvas, centre, radius, look: s.pause > 0 ? null : g._look(s.middle));
  }

  @override
  bool shouldRepaint(_MiddlePainter old) => true;
}

class _OwnPainter extends CustomPainter {
  _OwnPainter({required this.look, required this.geometry, this.mark, required this.markColor, required this.dim});

  /// Null: the card lies face down.
  final PostrehLook? look;
  final ({Offset centre, double radius}) geometry;
  final int? mark;
  final Color markColor;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) =>
      paintCard(canvas, geometry.centre, geometry.radius, look: look, mark: mark, markColor: markColor, dim: dim);

  @override
  bool shouldRepaint(_OwnPainter old) => true;
}

/// The world art Postřeh uses (specs/pack.md slots); whatever is missing stays drawn by code.
class PostrehArt {
  ui.Image? table;

  /// The teams' kings (0 = seat A's team) in the aprons: who plays.
  final Map<int, ui.Image> kings = {};

  /// How many pack images are in use.
  int get count => (table == null ? 0 : 1) + kings.length;
}

/// Loads Postřeh's art from [skin]; images are decoded once here, never per frame.
Future<PostrehArt> loadPostrehArt(Skin skin) async {
  final art = PostrehArt()..table = await skin.image('board.table');
  for (final team in const [0, 1]) {
    final king = await skin.portrait(team, Role.king);
    if (king != null) art.kings[team] = king.still;
  }
  return art;
}
