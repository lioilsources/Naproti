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

/// Pexeso at the table (specs/games/pexeso.md): tiles tilt with the seesaw, faces turn to the seat to move,
/// live pictures from the world's skin (L0 drawn by code without one).
class PexesoGame extends StatefulWidget {
  const PexesoGame({super.key, required this.setup, required this.onExit, this.skin, this.size, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final Skin? skin;

  /// (cols, rows); default by device: phone `size_phone`, tablet `size_tablet`.
  final (int, int)? size;

  /// Called after every state change (tests and the Gallery).
  final void Function(PexesoState state)? onState;

  @override
  State<PexesoGame> createState() => _PexesoGameState();
}

class _PexesoGameState extends State<PexesoGame> with TickerProviderStateMixin, TableShell<PexesoGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPexeso get _g => _s.tuning.games.pexeso;
  String get _loc => locale;

  final _rules = PexesoRules();
  late PexesoState _st;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);
  final _tiles = TilePainter();
  late final _budget = ClipBudget(_s.tuning.figures.maxPortraitClips);

  ({int card, String text, Seat seat})? _hint;
  Timer? _hintTimer, _revealTimer;
  bool _revealing = false;
  (int, int)? _size;

  /// Visible face state per tile and when it last changed (flip animation).
  final Map<int, ({bool up, double t0})> _faces = {};

  /// Live picture clip per tile: name and start time.
  final Map<int, ({String clip, double t0})> _clips = {};
  final Map<int, SpriteSheet?> _sheets = {};
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  @override
  void initState() {
    super.initState();
    initShell();
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      _endClips();
    })..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size != null) return;
    final sz = MediaQuery.sizeOf(context).shortestSide >= 600 ? _g.sizeTablet : _g.sizePhone;
    _size = widget.size ?? (sz[0], sz[1]);
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({
      'cols': _size!.$1,
      'rows': _size!.$2,
      'aiMemory': _g.aiMemory,
      'aiRecallPct': _g.aiRecallPct,
    }, roundSeed);
    resetShell(first: first);
    _hint = null;
    _revealing = false;
    _faces.clear();
    _clips.clear();
    _loadSheets();
    widget.onState?.call(_st);
  }

  Future<void> _loadSheets() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    for (final id in _st.cards.toSet()) {
      final p = tilePicture(id);
      if (p is CharacterPicture) _sheets[id] = await skin.portrait(p.team, p.role);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    _revealTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// Face up on the table: taken pairs, the first flip, and a mismatched pair until the reveal ends.
  bool _upNow(int i) => _st.taken[i] != null || (_st.open.contains(i) && (_st.open.length < 2 || _revealing));

  void _syncFaces() {
    final now = _frame.value;
    for (var i = 0; i < _st.cards.length; i++) {
      final up = _upNow(i);
      if (up != (_faces[i]?.up ?? false)) _faces[i] = (up: up, t0: now);
    }
  }

  void _playClip(int card, String clip) {
    _clips.remove(card);
    _budget.release(card);
    if (_budget.request(card)) _clips[card] = (clip: clip, t0: _frame.value);
  }

  void _endClips() {
    final now = _frame.value;
    _clips.removeWhere((card, c) {
      final len = _sheets[_st.cards[card]]?.duration(c.clip) ?? 1.2;
      final done = now - c.t0 > math.max(len, 0.6);
      if (done) _budget.release(card);
      return done;
    });
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PexesoAction.timeout());
      return;
    }
    if (_revealing) return; // the reveal timer comes back here
    final mover = _physToMove!;
    swingAndGuide(mover, () => _revealing ? null : _physToMove, () {
      void flip() {
        if (!mounted || !playing || _physToMove != mover || _revealing) return;
        final seat = rulesOf(mover);
        _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
      }

      // The second flip of the guide follows after a short look at the first.
      _st.secondFlip ? Timer(Duration(milliseconds: _g.flipMs), flip) : flip();
    });
  }

  void _apply(PexesoAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    setState(() {
      _st = next;
      _hint = null;
      _revealing = next.open.length == 2;
      _syncFaces();
      for (final e in events) {
        switch (e.type) {
          case GameEventType.moved:
            _s.sound.play('flip');
            _playClip(e.cells.first, 'wave');
          case GameEventType.matched:
            _s.sound.play('capture');
            for (final c in e.cells) {
              _playClip(c, 'dance');
            }
          case GameEventType.mismatched:
            for (final c in e.cells) {
              _playClip(c, 'sad');
            }
          default:
        }
      }
    });
    widget.onState?.call(_st);
    if (_revealing) {
      _revealTimer?.cancel();
      _revealTimer = Timer(Duration(milliseconds: _g.revealMs), _endReveal);
    }
    afterMove();
  }

  void _endReveal() {
    if (!mounted || !_revealing) return;
    _revealTimer?.cancel();
    setState(() {
      _revealing = false;
      _syncFaces();
    });
    afterMove();
  }

  void _onTable(SeatPointer p, _PexesoView view) {
    if (p.phase != PointerPhase.down) return;
    if (_revealing) {
      _endReveal(); // a tap skips the reveal (spec: Naproti)
      return;
    }
    final i = view.tileAt(p.local);
    if (i < 0 || !_rules.flippable(_st).contains(i)) return;
    _apply(PexesoAction(_st.turn, i));
  }

  void _askHint(Seat p) {
    if (_revealing || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.flips, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (card: a.card, text: tr(_loc, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final (cols, rows) = _size!;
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
            aspect: TileGrid.aspectOf(cols, rows),
            puppets: _s.mode == SeatMode.loutky,
          );
          final grid = TileGrid(layout.table.size, cols: cols, rows: rows);
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  grid.size,
                  grid.tile.width,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: _table(grid),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: !_revealing && seesaw.swinging),
              onTable: (p) => _onTable(p, _view(grid)),
            ),
          );
        },
      ),
    );
  }

  _PexesoView _view(TileGrid grid) => _PexesoView(
    grid,
    flip: flip,
    projection: TableProjection(grid.size, deg: seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(TileGrid grid) => AnimatedBuilder(
    animation: Listenable.merge([seesaw, _frame]),
    builder: (context, _) => CustomPaint(size: grid.size, painter: _TablePainter(this, _view(grid))),
  );

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (toMove && _st.run > 0 && !_st.secondFlip) {
      notice = tr(_loc, MessageKey.pexesoAgain);
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.pairsOf(rulesSeat)}',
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
