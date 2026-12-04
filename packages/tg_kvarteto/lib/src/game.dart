import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'cards.dart';
import 'knowledge.dart';
import 'pack_paint.dart';
import 'rules.dart';
import 'tutorial.dart';

part 'table_view.dart';

/// Kvarteto at the table (specs/games/kvarteto.md): hands face down at the table edges (peephole, 4.4), the ask
/// picker on the table in the mover's half, turned to the mover.
class KvartetoGame extends StatefulWidget {
  const KvartetoGame({
    super.key,
    required this.setup,
    required this.onExit,
    this.junior = false,
    this.onState,
    this.skin,
  });

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, one character per quartet family); null draws everything by code (L0).
  final Skin? skin;

  /// Junior variant: fewer quartets and cards (`quartets_junior`, `hand_junior`).
  final bool junior;

  /// Called after every state change (tests and the Gallery).
  final void Function(KvartetoState state)? onState;

  @override
  State<KvartetoGame> createState() => _KvartetoGameState();
}

class _KvartetoGameState extends State<KvartetoGame> with TickerProviderStateMixin, TableShell<KvartetoGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesKvarteto get _g => _s.tuning.games.kvarteto;

  final _rules = KvartetoRules();
  late KvartetoState _st;
  final _tiles = TilePainter();
  final _cards = KvartetoCardPainter();
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  ({int card, String text, Seat seat})? _hint;

  /// The last ask shown in the middle: card, success and the asking rules seat.
  ({int card, bool got, Seat by})? _ask;
  Timer? _hintTimer, _askTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
    _loadSkin();
  }

  KvartetoArt _art = KvartetoArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  KvartetoArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadKvartetoArt(skin);
    _cards.pictures.addAll(art.families);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'quartets': widget.junior ? _g.quartetsJunior : _g.quartets,
      'hand': widget.junior ? _g.handJunior : _g.hand,
      'aiErrorPct': _g.aiErrorPct,
      'aiMemory': _g.aiMemory,
      'star3Margin': _g.star3Margin,
    }, roundSeed);
    resetShell(first: first);
    _hint = null;
    _ask = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): three quartets over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['kvarteto']!, KvartetoTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<KvartetoState, KvartetoAction>? _tut;
  bool _tutorialSeen = false;

  /// A demo is about to play, or the player's ask is done: input waits for the next step.
  bool _tutBusy = false;

  /// Plays the guide's demo ask of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    _tutBusy = true;
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      _tutBusy = false;
      _showAsk(tut.playDemo(), tut.state);
    });
  }

  /// Shows an ask of the tutorial: the card and yes or no in the middle.
  void _showAsk(KvartetoAction a, KvartetoState next) {
    _s.sound.play(next.asks.last.got ? 'capture' : 'flip');
    setState(() {
      _st = next;
      _ask = (card: a.card, got: next.asks.last.got, by: a.by!);
    });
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
      _ask = null;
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

  /// The player's ask: in the tutorial it must be the step's ask (a wrong try changes nothing), else the game's.
  void _act(KvartetoAction a) {
    final tut = _tut;
    if (tut == null) return _apply(a);
    if (!tut.waitsForPlayer || _tutBusy || !tut.tryMove(a)) return;
    _tutBusy = true;
    _showAsk(a, tut.state);
    Future.delayed(Duration(milliseconds: _g.askMs), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  /// Glow of picker card [card] (0 = none): the asks a tutorial step expects, or Fér hra (8.4, `handicap.cards`):
  /// for the helped seat to move, the cards the public ask record says the other seat holds.
  double _glow(int card) {
    final tut = _tut;
    if (tut != null) {
      if (!tut.waitsForPlayer || _tutBusy || tut.step.highlight != 'legal') return 0;
      final a = KvartetoAction(_st.turn, card);
      return tut.adapter.legal(_st).contains(a) && tut.adapter.matches(tut.step.expect, a, _st) ? 1 : 0;
    }
    final mover = _physToMove;
    if (mover == null || isGuide(mover)) return 0;
    final h = _s.tuning.handicap.cards;
    final e = handicapEdge(mover);
    if (e <= 0 || e < h.highlightFrom) return 0;
    final seat = rulesOf(mover);
    final has = KvartetoKnowledge.fromView(_view(seat), seat, _st.config.aiMemory.last).has;
    return has.contains(card) && _rules.canAsk(_st, seat, card) ? h.highlightAlpha[e] : 0;
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _askTimer?.cancel();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const KvartetoAction.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(KvartetoAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    setState(() {
      _st = next;
      _hint = null;
      if (a.by != null) _ask = (card: a.card, got: next.asks.last.got, by: a.by!);
      for (final e in events) {
        switch (e.type) {
          case GameEventType.moved:
            _s.sound.play('flip');
          case GameEventType.captured || GameEventType.scored:
            _s.sound.play('capture');
          default:
        }
      }
    });
    _askTimer?.cancel();
    _askTimer = Timer(Duration(milliseconds: _g.askMs), () => mounted ? setState(() => _ask = null) : null);
    widget.onState?.call(_st);
    afterMove();
  }

  /// The physical seat the table faces: the mover face to face, else seat A (4.5).
  Seat get _viewer => _s.mode == SeatMode.naproti ? (_physToMove ?? (flip ? Seat.b : Seat.a)) : Seat.a;

  /// Quartets in the picker: those the human mover holds (from its own view only).
  List<int> _groups() {
    final mover = _physToMove;
    if (!playing || mover == null || isGuide(mover)) return const [];
    final hand = (_view(rulesOf(mover))['hands'] as Map)[rulesOf(mover).id] as List;
    return {for (final c in hand.cast<int>()) quartetOf(c)}.toList()..sort();
  }

  Map<String, Object?> _view(Seat rulesSeat) => _rules.view(_st, rulesSeat);

  void _onTable(SeatPointer p, KvartetoLayout layout, TableProjection projection) {
    if (p.phase != PointerPhase.down) return;
    var b = projection.toBoard(p.local);
    if (_viewer == Seat.b) b = Offset(layout.size.width - b.dx, layout.size.height - b.dy);
    final card = layout.pickerAt(b);
    // A card the mover holds does nothing: the picker must not tell the other seat (Naproti).
    if (card == null || !_rules.canAsk(_st, _st.turn, card)) return;
    _act(KvartetoAction(_st.turn, card));
  }

  void _askHint(Seat p) {
    if (_tut != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.asks.length, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (card: a.card, text: tr(locale, reason), seat: p));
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
          final base = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: _t.apronMinDp,
            square: false,
            aspect: kvartetoTableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final stripH = base.table.height * _g.handShare;
          final center = Rect.fromLTRB(
            base.table.left,
            base.table.top + stripH,
            base.table.right,
            base.table.bottom - stripH,
          );
          final inner = TableLayout(apronA: base.apronA, apronB: base.apronB, table: center, size: base.size);
          final layout = KvartetoLayout(center.size, _groups());
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  center.size,
                  layout.card.width,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          TableProjection projection() => TableProjection(center.size, deg: seesaw.deg, camera: _t.tilt.camera);
          return shellStack(
            layout: base,
            table: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: stripH,
                  bottom: stripH,
                  child: AnimatedBuilder(
                    animation: seesaw,
                    builder: (context, _) => CustomPaint(
                      size: center.size,
                      painter: _TablePainter(this, layout, projection(), _viewer == Seat.b, rulesOf(_viewer)),
                    ),
                  ),
                ),
                Positioned(left: 0, right: 0, top: 0, height: stripH, child: _hand(Seat.b)),
                Positioned(left: 0, right: 0, bottom: 0, height: stripH, child: _hand(Seat.a)),
              ],
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: inner,
              touch: () => touchFor(_physToMove, busy: seesaw.swinging),
              onTable: (p) => _onTable(p, layout, projection()),
            ),
          );
        },
      ),
    );
  }

  /// The hand of physical seat [p] at its table edge, face down; faces only from `view(state, owner)`.
  Widget _hand(Seat p) {
    final seat = rulesOf(p);
    final hand = ((_view(seat)['hands'] as Map)[seat.id] as List).cast<int>();
    return PeekHand(
      key: ValueKey('kvarteto-hand-${p.id}'),
      seat: p,
      mode: _s.mode,
      tuning: _t.peek,
      count: hand.length,
      turned: peekTurned(p, _s.mode),
      enabled: playing,
      paintFace: (canvas, rect, i) => _cards.face(canvas, rect, hand[i]),
      paintBack: (canvas, rect, i) => _tiles.back(canvas, rect),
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
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final notice = _hint?.seat == p
        ? _hint!.text
        : _ask?.by == rulesSeat
        ? tr(locale, _ask!.got ? MessageKey.kvartetoGot : MessageKey.kvartetoMiss)
        : toMove
        ? tr(locale, isGuide(p) ? MessageKey.yourTurn : MessageKey.kvartetoAsk)
        : null;
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.laidOf(rulesSeat).length}',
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

/// The world art Kvarteto uses (specs/pack.md slots); whatever is missing stays drawn by code.
class KvartetoArt {
  ui.Image? table;

  /// Family pictures by quartet ([kvartetoCharacter]'s portrait).
  final Map<int, ui.Image> families = {};

  /// How many pack images are in use.
  int get count => (table == null ? 0 : 1) + families.length;
}

/// Loads Kvarteto's art from [skin] for all eight quartet colours; decoded once here, never per frame.
Future<KvartetoArt> loadKvartetoArt(Skin skin) async {
  final art = KvartetoArt()..table = await skin.image('board.table');
  for (var q = 0; q < kvartetoColors.length; q++) {
    final (team, role) = kvartetoCharacter(q);
    final sheet = await skin.portrait(team, role);
    if (sheet != null) art.families[q] = sheet.still;
  }
  return art;
}
