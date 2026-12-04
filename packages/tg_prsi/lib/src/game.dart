import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'cards.dart';
import 'rules.dart';
import 'table_rules.dart';

part 'table_view.dart';

/// Prší at the table (specs/games/prsi.md v2): each hand lies face down in a strip at its owner's edge and is
/// peeked at by holding it (PeekHand, 4.4); the draw pile, the discard pile and the suit in force lie in the middle.
class PrsiGame extends StatefulWidget {
  const PrsiGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;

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
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.start(PrsiConfig.fromTuning(_g), roundSeed);
    resetShell(first: first);
    _hint = null;
    _queen = null;
    _flash.clear();
    widget.onState?.call(_st);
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
    if (!mounted || finishIfOver(_st.over)) return;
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
    for (final e in _rules.events(prev, a, next)) {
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

  bool _canAct(Seat p) => playing && _physToMove == p && !isGuide(p);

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
    _apply(legal.first);
  }

  void _pickSuit(Seat p, int suit) {
    final q = _queen;
    if (q == null || q.seat != p || !_canAct(p)) return;
    _apply(PrsiV2Action.play(_st.turn, q.card, suit));
  }

  /// A tap on the draw pile: draw (also the seven penalty), or stand on an ace.
  void _onTable(SeatPointer p, _PrsiView view) {
    if (p.phase != PointerPhase.down || _queen != null || !_canAct(p.seat)) return;
    if (!view.layout.drawPile.inflate(view.layout.card.width * 0.15).contains(view.board(p.local))) return;
    final other = _rules.legalActions(_st, _st.turn).where((a) => !a.isPlay);
    if (other.isNotEmpty) _apply(other.first);
  }

  void _askHint(Seat p) {
    if (_queen != null || !takeHint(p, _physToMove)) return;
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
    return PeekHand(
      key: ValueKey('prsi-hand-${p.id}'),
      seat: p,
      mode: _s.mode,
      tuning: _t.peek,
      count: hand.length,
      paintFace: (c, r, i) => peekable ? _cards.face(c, r, hand[i]) : _cards.back(c, r),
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
