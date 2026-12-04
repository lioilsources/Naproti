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

import 'cards.dart';
import 'pack_paint.dart';
import 'rules.dart';
import 'table_rules.dart';
import 'tutorial.dart';

part 'table_view.dart';

/// Prší at the table (specs/games/prsi.md v2): each hand lies face down in a strip at its owner's edge and is
/// peeked at by holding it (PeekHand, 4.4); the draw pile, the discard pile and the suit in force lie in the middle.
class PrsiGame extends StatefulWidget {
  const PrsiGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, rim, characters on the figure cards); null draws everything by code (L0).
  final Skin? skin;

  /// Called after every state change (tests and the Gallery).
  final void Function(PrsiV2State state)? onState;

  @override
  State<PrsiGame> createState() => _PrsiGameState();
}

class _PrsiGameState extends State<PrsiGame> with TickerProviderStateMixin, TableShell<PrsiGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPrsi get _g => _s.tuning.games.prsi;
  String get _loc => locale;

  final _rules = PrsiTable();
  late PrsiV2State _st;
  final _cards = PrsiCardPainter();
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  /// A hint for physical [seat]: the card to play (null = draw or stand).
  ({int? card, String text, Seat seat})? _hint;

  /// A svršek waiting for its suit, played by physical [seat].
  ({int card, Seat seat})? _queen;

  /// A short notice per physical seat (an illegal card).
  final Map<Seat, MessageKey> _flash = {};
  Timer? _hintTimer, _flashTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
    _loadSkin();
  }

  PrsiArt _art = PrsiArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  PrsiArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadPrsiArt(skin);
    _cards.pictures.addAll(art.pictures);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.start(PrsiConfig.fromTuning(_g), roundSeed);
    resetShell(first: first);
    _hint = null;
    _queen = null;
    _flash.clear();
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): fixed hands over the real (vendored) rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['prsi']!, PrsiTutorial(_rules), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PrsiV2State, PrsiV2Action>? _tut;
  bool _tutorialSeen = false;

  /// A demo is about to play, or the player's move is done: input waits for the next step.
  bool _tutBusy = false;

  /// Plays the guide's demo move of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    _tutBusy = true;
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      _tutBusy = false;
      _s.sound.play('place');
      tut.playDemo();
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
    _tutBusy = false;
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
      _queen = null;
      _flash.clear();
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

  /// The player's move: in the tutorial it must be the step's move (a wrong try changes nothing), else the game's.
  void _act(PrsiV2Action a) {
    final tut = _tut;
    if (tut == null) return _apply(a);
    if (!tut.tryMove(a)) {
      setState(() => _queen = null);
      return;
    }
    _tutBusy = true;
    _s.sound.play(a.isPlay ? 'place' : 'flip');
    setState(() {
      _st = tut.state;
      _queen = null;
    });
    widget.onState?.call(_st);
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  /// Cards of physical seat [p] that glow, with their strength: the moves a tutorial step expects, or Fér hra (8.4,
  /// `handicap.cards`): the playable cards of the helped seat on its turn (seen only while it peeks).
  ({Set<int> cards, bool pile, double alpha}) _glow(Seat p) {
    const none = (cards: <int>{}, pile: false, alpha: 0.0);
    final tut = _tut;
    if (tut != null) {
      if (p != Seat.a || !tut.waitsForPlayer || _tutBusy || tut.step.highlight != 'legal') return none;
      final ok = tut.adapter.legal(_st).where((a) => tut.adapter.matches(tut.step.expect, a, _st));
      return (cards: {for (final a in ok) if (a.isPlay) a.card}, pile: ok.any((a) => !a.isPlay), alpha: 1.0);
    }
    if (!playing || _physToMove != p || isGuide(p)) return none;
    final h = _s.tuning.handicap.cards;
    final e = handicapEdge(p);
    if (e <= 0 || e < h.highlightFrom) return none;
    final legal = _rules.legalActions(_st, _st.turn);
    return (cards: {for (final a in legal) if (a.isPlay) a.card}, pile: false, alpha: h.highlightAlpha[e]);
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _flashTimer?.cancel();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// What physical seat [p] may know (contract v2, hidden information): its own hand, sorted for the owner.
  List<int> _handOf(Seat p) => sortedHand((_rules.view(_st, rulesOf(p))['hand'] as List).cast<int>());

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PrsiV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(mover, () => _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(PrsiV2Action a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    for (final e in events) {
      switch (e.type) {
        case GameEventType.moved:
          _s.sound.play('place');
        case GameEventType.missed:
          _s.sound.play('flip');
        case GameEventType.scored:
          _s.sound.play('capture');
        default:
      }
    }
    setState(() {
      _st = next;
      _hint = null;
      _queen = null;
      _flash.clear();
    });
    widget.onState?.call(_st);
    afterMove();
  }

  bool _canAct(Seat p) {
    if (_tut != null) return playing && p == Seat.a && _tut!.waitsForPlayer && !_tutBusy && _physToMove == p;
    return playing && _physToMove == p && !isGuide(p);
  }

  /// PeekHand played card [index] of physical seat [p]: the rules decide; a svršek first asks for the suit.
  void _onPlay(Seat p, int index) {
    if (!_canAct(p)) return;
    final hand = _handOf(p);
    if (index < 0 || index >= hand.length) return;
    final card = hand[index];
    final legal = _rules.legalActions(_st, _st.turn).where((a) => a.isPlay && a.card == card).toList();
    if (legal.isEmpty) {
      _flashTimer?.cancel();
      setState(() => _flash[p] = MessageKey.prsiNo);
      _flashTimer = Timer(Duration(milliseconds: _g.hintMs), () => mounted ? setState(_flash.clear) : null);
      return;
    }
    if (rankOf(card) == prsiQueen) {
      setState(() => _queen = (card: card, seat: p));
      return;
    }
    _act(legal.first);
  }

  void _pickSuit(Seat p, int suit) {
    final q = _queen;
    if (q == null || q.seat != p || !_canAct(p)) return;
    _act(PrsiV2Action.play(_st.turn, q.card, suit));
  }

  /// A tap on the draw pile: draw (also the seven penalty), or stand on an ace.
  void _onTable(SeatPointer p, _PrsiView view) {
    if (p.phase != PointerPhase.down || _queen != null || !_canAct(p.seat)) return;
    if (!view.layout.drawPile.inflate(view.layout.card.width * 0.15).contains(view.board(p.local))) return;
    final other = _rules.legalActions(_st, _st.turn).where((a) => !a.isPlay);
    if (other.isNotEmpty) _act(other.first);
  }

  void _askHint(Seat p) {
    if (_tut != null || _queen != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(
      _st,
      seat,
      _s.tuning.ai.hintLevel,
      seatAiPrng(_s.seed ^ (_st.round * 64 + _st.pile.length), seat),
    );
    final reason = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (card: a.isPlay ? a.card : null, text: tr(_loc, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(Duration(milliseconds: _g.hintMs), () => mounted ? setState(() => _hint = null) : null);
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
            aspect: _g.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          final cards = PrsiLayout(
            size,
            handShare: _g.handShare,
            pileShare: _g.pileShare,
            cardAspect: _t.peek.cardAspect,
          );
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  cards.card.width,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: _table(cards),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: seesaw.swinging),
              onTable: (p) => _onTable(p, _view(cards)),
            ),
          );
        },
      ),
    );
  }

  _PrsiView _view(PrsiLayout cards) =>
      _PrsiView(cards, TableProjection(cards.size, deg: seesaw.deg, camera: _t.tilt.camera));

  Widget _table(PrsiLayout cards) => Stack(
    children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: seesaw,
          builder: (context, _) => CustomPaint(size: cards.size, painter: _TablePainter(this, _view(cards))),
        ),
      ),
      Positioned.fromRect(rect: cards.strip(top: true), child: _hand(Seat.b)),
      Positioned.fromRect(rect: cards.strip(top: false), child: _hand(Seat.a)),
    ],
  );

  /// The face-down hand of physical seat [p] (4.4); faces come only from `view` for its owner.
  Widget _hand(Seat p) {
    final hand = _handOf(p);
    final hinted = _hint != null && _hint!.seat == p ? _hint!.card : null;
    final peekable = canPeek(p, _s.mode);
    final glow = _glow(p);
    return PeekHand(
      key: ValueKey('prsi-hand-${p.id}'),
      seat: p,
      mode: _s.mode,
      tuning: _t.peek,
      count: hand.length,
      paintFace: (c, r, i) {
        if (!peekable) return _cards.back(c, r);
        _cards.face(c, r, hand[i]);
        if (glow.cards.contains(hand[i])) {
          c.drawRRect(
            RRect.fromRectAndRadius(r.deflate(r.width * 0.03), Radius.circular(r.width * 0.1)),
            Paint()
              ..color = const Color(Tokens.colorBoardHighlight).withValues(alpha: glow.alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.width * 0.07,
          );
        }
      },
      paintBack: (c, r, i) => _cards.back(c, r),
      selected: {
        if (hinted != null) hand.indexOf(hinted),
        if (_queen != null && _queen!.seat == p) hand.indexOf(_queen!.card),
      },
      onPlay: (i) => _onPlay(p, i),
      turned: peekTurned(p, _s.mode),
      enabled: phase == TablePhase.play && !paused,
    );
  }

  MessageKey? _noticeKey(Seat p, bool toMove) {
    if (_flash[p] != null) return _flash[p];
    if (!toMove) return null;
    if (_queen?.seat == p) return MessageKey.prsiSuit;
    if (_st.sevens > 0) return MessageKey.prsiDrawN;
    if (_st.ace) return MessageKey.prsiAce;
    return MessageKey.prsiPeek;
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
    final key = _noticeKey(p, toMove);
    final notice = _hint != null && _hint!.seat == p
        ? _hint!.text
        : key == null
        ? null
        : tr(_loc, key, {'n': 2 * _st.sevens});
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      overlay: _queen?.seat == p && toMove
          ? _SuitPicker(
              buttonDp: _t.buttonDp,
              cards: _cards,
              onPick: (suit) => _pickSuit(p, suit),
              onCancel: () => setState(() => _queen = null),
            )
          : null,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: tr(_loc, MessageKey.prsiWins, {'n': _st.wins(rulesSeat), 'of': _g.roundsToWin}),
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

/// The suit picker after a svršek, in the mover's apron: four suit symbols, no text (5.3), and a way back.
class _SuitPicker extends StatelessWidget {
  const _SuitPicker({required this.buttonDp, required this.cards, required this.onPick, required this.onCancel});

  final double buttonDp;
  final PrsiCardPainter cards;
  final ValueChanged<int> onPick;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(Tokens.colorUiScrim),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var suit = 0; suit < 4; suit++) ...[
          GestureDetector(
            key: ValueKey('prsi-suit-$suit'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onPick(suit),
            child: SizedBox.square(
              dimension: buttonDp,
              child: CustomPaint(painter: _SuitButtonPainter(cards, suit)),
            ),
          ),
          const SizedBox(width: Tokens.spaceSm),
        ],
        GlyphButton(glyph: Glyph.no, size: buttonDp, onTap: onCancel),
      ],
    ),
  );
}

class _SuitButtonPainter extends CustomPainter {
  _SuitButtonPainter(this.cards, this.suit);

  final PrsiCardPainter cards;
  final int suit;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, size.shortestSide / 2, Paint()..color = const Color(Tokens.colorCardFrame));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    cards.pip(canvas, size.shortestSide * 0.6, suit);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SuitButtonPainter old) => old.suit != suit;
}

/// The world art Prší uses (specs/pack.md slots); whatever is missing stays drawn by code.
class PrsiArt {
  ui.Image? table, edge;

  /// Figure card pictures by (team, rank), see [PrsiCardPainter.pictures].
  final Map<(int, int), ui.Image> pictures = {};

  /// How many pack images are in use.
  int get count => [table, edge].whereType<ui.Image>().length + pictures.length;
}

/// Loads Prší's art from [skin]; images are decoded once here, never per frame.
Future<PrsiArt> loadPrsiArt(Skin skin) async {
  final art = PrsiArt()
    ..table = await skin.image('board.table')
    ..edge = await skin.image('board.edge');
  for (final team in const [0, 1]) {
    for (final (rank, role) in const [(4, Role.pawn), (prsiQueen, Role.queen), (6, Role.king)]) {
      final sheet = await skin.portrait(team, role);
      if (sheet != null) art.pictures[(team, rank)] = sheet.still;
    }
  }
  return art;
}
