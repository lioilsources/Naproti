import 'dart:async';
import 'dart:math' as math;

import 'package:card_kit/card_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

part 'table_view.dart';

/// Plácačka at the table (specs/games/placacka.md): cards are flipped in turn onto the shared pile, both seats slap
/// their half of it at once. The table stays level (S game); touch goes by halves (4.3).
class PlacackaGame extends StatefulWidget {
  const PlacackaGame({super.key, required this.setup, required this.onExit, this.skin, this.pictures, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;

  /// Different pictures in the deck; default `games.placacka.pictures` (junior `pictures_junior`).
  final int? pictures;

  /// Called after every state change (tests and the Gallery).
  final void Function(PlacackaState state)? onState;

  @override
  State<PlacackaGame> createState() => _PlacackaGameState();
}

class _PlacackaGameState extends State<PlacackaGame> with TickerProviderStateMixin, TableShell<PlacackaGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesPlacacka get _g => _s.tuning.games.placacka;
  String get _loc => locale;

  final _rules = PlacackaRules();
  late PlacackaState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _tiles = TilePainter();
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};
  final Map<int, SpriteSheet?> _sheets = {};

  /// One timer for whatever happens next without a touch: the guide's slap or flip, an auto flip, an empty seat out.
  Timer? _next;

  /// Rebuilds the aprons when a notice runs out.
  Timer? _noticeTimer;

  /// The last flip (card flies from its stack) and the last take (pile slides to the taker), in frame seconds.
  ({Seat by, double t0})? _fly;
  ({Seat by, List<int> cards, List<Seat> pileBy, double t0})? _take;

  /// A short apron notice per physical seat until a frame time.
  final Map<Seat, ({MessageKey key, double until})> _notice = {};

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      if (playing && !_st.over && clock.elapsed.inSeconds >= _g.timeCapS) _apply(const PlacackaAction.timeout());
    })..start();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'pictures': widget.pictures ?? _g.pictures,
      'copies': _g.copies,
      'aiFalsePct': _g.aiFalsePct,
    }, roundSeed);
    resetShell(first: first);
    _next?.cancel();
    _fly = null;
    _take = null;
    _notice.clear();
    _loadSheets();
    widget.onState?.call(_st);
  }

  Future<void> _loadSheets() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (var p = 0; p < _st.config.pictures; p++) {
      final pic = tilePicture(placackaTileIds[p]);
      if (pic is CharacterPicture) _sheets[p] = await skin.portrait(pic.team, pic.role);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    disposeShell();
    _next?.cancel();
    _noticeTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Rules seat played by the guide (solo), else null.
  Seat? get _guide => _s.mode == SeatMode.solo ? rulesOf(Seat.b) : null;

  @override
  void afterMove() {
    _next?.cancel();
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
    if (!playing) return;
    final guide = _guide;
    final turn = _st.turn;
    final empty = _st.stackOf(turn).isEmpty;
    if (guide != null && (_st.match || turn == guide)) {
      final ms = _st.match ? _g.aiReactMs[_s.aiLevel - 1] : (empty ? _g.outMs : _g.aiFlipMs);
      _later(ms, () => _apply(_rules.aiAction(_st, guide, _s.aiLevel, _ai[guide]!)));
    } else if (turn != guide && empty) {
      _later(_g.outMs, () => _apply(PlacackaAction.flip(turn)));
    } else if (turn != guide && _g.autoFlipMs > 0) {
      _later(_g.autoFlipMs, () => _apply(PlacackaAction.flip(turn)));
    }
  }

  void _later(int ms, VoidCallback act) {
    final at = _st;
    _next = Timer(Duration(milliseconds: ms), () {
      if (mounted && playing && identical(_st, at)) act();
    });
  }

  /// Applies [a] when it is still legal (a late second slap on a taken pile is dropped, spec Akce).
  void _apply(PlacackaAction a) {
    if (_st.over || (a.by != null && !_rules.legalActions(_st, a.by!).contains(a))) return;
    final prev = _st;
    final next = _rules.apply(prev, a);
    final now = _frame.value;
    setState(() {
      _st = next;
      for (final e in _rules.events(prev, a, next)) {
        final p = e.seat == null ? null : phys(e.seat!);
        switch (e.type) {
          case GameEventType.moved:
            _s.sound.play('flip');
            _fly = (by: e.seat!, t0: now);
          case GameEventType.matched:
            _s.sound.play('capture');
            _take = (by: e.seat!, cards: prev.pile, pileBy: prev.pileBy, t0: now);
            _notice[p!] = (key: MessageKey.placackaTake, until: now + _g.noticeMs / 1000);
          case GameEventType.mismatched:
            _s.sound.play('place');
            _notice[p!] = (key: MessageKey.placackaFalse, until: now + _g.noticeMs / 1000);
          default:
        }
      }
    });
    widget.onState?.call(_st);
    if (_notice.isNotEmpty) {
      _noticeTimer?.cancel();
      _noticeTimer = Timer(Duration(milliseconds: _g.noticeMs + 50), () => mounted ? setState(() {}) : null);
    }
    afterMove();
  }

  void _onTable(SeatPointer p, _PlacackaView view) {
    if (p.phase != PointerPhase.down || !playing || _st.over || isGuide(p.seat)) return;
    final seat = rulesOf(p.seat);
    final r = view.toRules(p.local);
    if (view.stackZone(seat).contains(r)) {
      if (_st.turn == seat) _apply(PlacackaAction.flip(seat));
    } else if (view.slapZone.contains(r)) {
      _apply(PlacackaAction.slap(seat));
    }
  }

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
            aspect: _PlacackaView.aspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          final view = _PlacackaView(size, flip: flip);
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(size: size, painter: _TablePainter(this, view)),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () =>
                  playing ? HalfTouch((local) => local.dy >= size.height / 2 ? Seat.a : Seat.b) : const TurnTouch(null),
              onTable: (p) => _onTable(p, view),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final myTurn = playing && !_st.over && _st.turn == rulesSeat;
    final n = _notice[p];
    String? notice;
    if (n != null && n.until > _frame.value) {
      notice = tr(_loc, n.key);
    } else if (myTurn && _st.stackOf(rulesSeat).isEmpty) {
      notice = tr(_loc, MessageKey.placackaOut);
    } else if (myTurn) {
      notice = tr(_loc, MessageKey.placackaFlip);
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.stackOf(rulesSeat).length}',
        toMove: myTurn,
        notice: notice,
        guide: isGuide(p),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
