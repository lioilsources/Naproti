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

enum _Phase { draw, play, result }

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

class _PexesoGameState extends State<PexesoGame> with TickerProviderStateMixin {
  TableSetup get _s => widget.setup;
  TuningTable get _t => _s.tuning.table;
  TuningGamesPexeso get _g => _s.tuning.games.pexeso;
  String get _loc => _s.locale;

  final _rules = PexesoRules();
  late PexesoState _st;
  late final SeesawController _seesaw;
  late final Ticker _ticker;
  late final AppLifecycleListener _life;
  final _frame = ValueNotifier<double>(0);
  final _clock = Stopwatch();
  final _tiles = TilePainter();
  late final _budget = ClipBudget(_s.tuning.figures.maxPortraitClips);

  _Phase _phase = _Phase.draw;
  bool _paused = false;
  late bool _flip;
  int _round = 0;
  Seat? _resignedWinner;
  final Map<Seat, int> _hints = {};
  ({int card, String text, Seat seat})? _hint;
  Timer? _aiTimer, _hintTimer, _revealTimer;
  bool _revealing = false;
  (int, int)? _size;

  /// Visible face state per tile and when it last changed (flip animation).
  final Map<int, ({bool up, double t0})> _faces = {};

  /// Live picture clip per tile: name and start time.
  final Map<int, ({String clip, double t0})> _clips = {};
  final Map<int, SpriteSheet?> _sheets = {};

  @override
  void initState() {
    super.initState();
    _seesaw = SeesawController(this, maxDeg: 0, swingMs: _t.tilt.swingMs, bounce: _t.tilt.bounce);
    _ticker = createTicker((d) {
      _frame.value = d.inMicroseconds / 1e6;
      _endClips();
    })..start();
    _life = AppLifecycleListener(onHide: () => _setPaused(true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size != null) return;
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    final sz = shortest >= 600 ? _g.sizeTablet : _g.sizePhone;
    _size = widget.size ?? (sz[0], sz[1]);
    _newGame(first: true);
  }

  void _newGame({bool first = false}) {
    final seed = _s.seed + _round;
    _st = _rules.init({
      'cols': _size!.$1,
      'rows': _size!.$2,
      'aiMemory': _g.aiMemory,
      'aiRecallPct': _g.aiRecallPct,
    }, seed);
    _flip = first ? Prng(seed).nextInt(2) == 1 : !_flip;
    _phase = _Phase.draw;
    _resignedWinner = null;
    _hint = null;
    _revealing = false;
    _faces.clear();
    _clips.clear();
    for (final s in Seat.values) {
      _hints[s] = _t.hintsPerGame;
    }
    _clock
      ..reset()
      ..stop();
    _seesaw.swingTo(null, animate: false);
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
    _aiTimer?.cancel();
    _hintTimer?.cancel();
    _revealTimer?.cancel();
    _ticker.dispose();
    _life.dispose();
    _seesaw.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat _phys(Seat rulesSeat) => _flip ? rulesSeat.other : rulesSeat;
  Seat _rulesOf(Seat phys) => _flip ? phys.other : phys;
  bool _isGuide(Seat phys) => _s.mode == SeatMode.solo && phys == Seat.b;
  Seat? get _physToMove => _rules.toMove(_st) == null ? null : _phys(_st.turn);

  /// Face up on the table: taken pairs, the first flip, and a mismatched pair until the reveal ends.
  bool _upNow(int i) => _st.taken[i] != null || (_st.open.contains(i) && (_st.open.length < 2 || _revealing));

  void _syncFaces() {
    final now = _frame.value;
    for (var i = 0; i < _st.cards.length; i++) {
      final up = _upNow(i);
      final was = _faces[i]?.up ?? false;
      if (up != was) _faces[i] = (up: up, t0: now);
    }
  }

  void _playClip(int card, String clip) {
    if (!_budget.request(card)) return;
    _clips[card] = (clip: clip, t0: _frame.value);
  }

  void _endClips() {
    final now = _frame.value;
    _clips.removeWhere((card, c) {
      final sheet = _sheets[_st.cards[card]];
      final len = sheet?.duration(c.clip) ?? 1.2;
      final done = now - c.t0 > math.max(len, 0.6);
      if (done) _budget.release(card);
      return done;
    });
  }

  void _setPaused(bool p) {
    if (_phase != _Phase.play || _paused == p) return;
    setState(() => _paused = p);
    if (p) {
      _clock.stop();
      _aiTimer?.cancel();
      _seesaw.swingTo(null);
    } else {
      _clock.start();
      _afterMove();
    }
  }

  void _startPlay() {
    setState(() => _phase = _Phase.play);
    _clock.start();
    _afterMove();
  }

  void _afterMove() {
    if (!mounted) return;
    if (_st.over || _resignedWinner != null) {
      _clock.stop();
      _seesaw.swingTo(null);
      setState(() => _phase = _Phase.result);
      return;
    }
    if (_clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PexesoAction.timeout());
      return;
    }
    if (_revealing) return; // the reveal timer comes back here
    final mover = _physToMove!;
    _seesaw.swingTo(_s.noSwing ? null : mover).then((_) {
      if (!mounted || _paused || _phase != _Phase.play || !_isGuide(mover)) return;
      final wait = _st.secondFlip ? _g.flipMs + _s.tuning.ai.thinkMs ~/ 2 : _s.tuning.ai.thinkMs;
      _aiTimer = Timer(Duration(milliseconds: wait), () {
        if (!mounted || _paused || _physToMove != mover || _revealing) return;
        final seat = _rulesOf(mover);
        _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
      });
    });
  }

  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  void _apply(PexesoAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    setState(() {
      _st = next;
      _hint = null;
      _revealing = next.open.length == 2;
      _syncFaces();
      for (final e in events) {
        switch (e.type) {
          case GameEventType.moved:
            _playClip(e.cells.first, 'wave');
          case GameEventType.matched:
            for (final c in e.cells) {
              _clips.remove(c);
              _budget.release(c);
              _playClip(c, 'dance');
            }
          case GameEventType.mismatched:
            for (final c in e.cells) {
              _clips.remove(c);
              _budget.release(c);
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
    _afterMove();
  }

  void _endReveal() {
    if (!mounted || !_revealing) return;
    _revealTimer?.cancel();
    setState(() {
      _revealing = false;
      _syncFaces();
    });
    _afterMove();
  }

  TableTouch _touch() {
    final mover = _physToMove;
    if (_phase != _Phase.play || _paused || mover == null || _isGuide(mover)) return const TurnTouch(null);
    if (!_revealing && _seesaw.swinging) return const TurnTouch(null);
    return TurnTouch(mover);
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

  void _askHint(Seat phys) {
    if (_physToMove != phys || (_hints[phys] ?? 0) <= 0 || _revealing) return;
    final seat = _rulesOf(phys);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.flips, seat));
    _hintTimer?.cancel();
    setState(() {
      _hints[phys] = _hints[phys]! - 1;
      _hint = (card: a.card, text: tr(_loc, _hintKey(_rules.explain(_st, a))), seat: phys);
    });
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
          final size = layout.table.size;
          final grid = TileGrid(size, cols: cols, rows: rows);
          _seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  grid.tile.width,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return Stack(
            children: [
              Positioned.fromRect(rect: layout.table, child: _table(grid)),
              Positioned.fromRect(rect: layout.apronB, child: _apron(Seat.b)),
              Positioned.fromRect(rect: layout.apronA, child: _apron(Seat.a)),
              Positioned.fill(
                child: SeatPointerRouter(layout: layout, touch: _touch, onTable: (p) => _onTable(p, _view(grid))),
              ),
              if (_phase == _Phase.draw)
                Positioned.fill(
                  child: DrawOverlay(start: _phys(Seat.a), ms: _t.draw.arrowMs, onDone: _startPlay, locale: _loc),
                ),
              if (_paused)
                Positioned.fill(
                  child: PauseOverlay(
                    locale: _loc,
                    buttonDp: _t.buttonDp,
                    puppets: _s.mode != SeatMode.naproti,
                    onResume: () => _setPaused(false),
                    onGiveUp: (seat) {
                      setState(() {
                        _paused = false;
                        _resignedWinner = seat.other;
                      });
                      _afterMove();
                    },
                  ),
                ),
              if (_phase == _Phase.result) Positioned.fill(child: _resultOverlay()),
            ],
          );
        },
      ),
    );
  }

  _PexesoView _view(TileGrid grid) => _PexesoView(
    grid,
    flip: _flip,
    projection: TableProjection(grid.size, deg: _seesaw.deg, camera: _t.tilt.camera),
  );

  Widget _table(TileGrid grid) => AnimatedBuilder(
    animation: Listenable.merge([_seesaw, _frame]),
    builder: (context, _) => CustomPaint(size: grid.size, painter: _TablePainter(this, _view(grid))),
  );

  Widget _apron(Seat phys) {
    final rulesSeat = _rulesOf(phys);
    final toMove = _phase == _Phase.play && _physToMove == phys;
    String? notice;
    if (_hint != null && _hint!.seat == phys) {
      notice = _hint!.text;
    } else if (toMove && _st.run > 0 && !_st.secondFlip) {
      notice = tr(_loc, MessageKey.pexesoAgain);
    } else if (toMove) {
      notice = tr(_loc, MessageKey.yourTurn);
    }
    return Apron(
      turned: _s.mode == SeatMode.naproti && phys == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: phys,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.pairsOf(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: _isGuide(phys),
        hintsLeft: _hints[phys],
        onHint: toMove ? () => _askHint(phys) : null,
        onPause: _phase == _Phase.play ? () => _setPaused(true) : null,
      ),
    );
  }

  Widget _resultOverlay() {
    final r = _rules.result(_st);
    final winner = _resignedWinner ?? (r?.winner == null ? null : _phys(r!.winner!));
    return ResultOverlay(
      locale: _loc,
      buttonDp: _t.buttonDp,
      winner: winner,
      puppets: _s.mode != SeatMode.naproti,
      stars: _s.mode == SeatMode.solo && !_flip && _resignedWinner == null ? r?.stars : null,
      onRematch: () => setState(() {
        _round++;
        _newGame();
      }),
      onOther: widget.onExit,
    );
  }
}

/// Grid in rules coordinates, physical flip and seesaw projection (specs/table.md 4.2, 4.8).
class _PexesoView {
  _PexesoView(this.grid, {required this.flip, required this.projection});

  final TileGrid grid;
  final bool flip;
  final TableProjection projection;

  Size get size => grid.size;

  Offset physical(Offset rules) => flip ? Offset(size.width - rules.dx, size.height - rules.dy) : rules;

  int tileAt(Offset local) => grid.indexAt(physical(projection.toBoard(local)));
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.view);

  final _PexesoGameState g;
  final _PexesoView view;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    final now = g._frame.value;
    final flipS = g._g.flipMs / 1000;
    // Faces look at the seat to move (4.2); between turns they keep the last one.
    final mover = g._physToMove ?? (g._flip ? Seat.b : Seat.a);
    final faceAngle = SeatTransform.angleFor(mover) - (view.flip ? math.pi : 0);
    canvas.save();
    canvas.transform(view.projection.matrix);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    if (view.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    for (var i = 0; i < st.cards.length; i++) {
      final r = view.grid.rect(i);
      final f = g._faces[i];
      final flipT = f == null ? 1.0 : ((now - f.t0) / flipS).clamp(0.0, 1.0);
      final up = f?.up ?? false;
      final shown = flipAt(up ? flipT : 1 - flipT);
      var alpha = 1.0;
      if (st.taken[i] != null && f != null) alpha = (1 - (now - f.t0 - 1.0) / 0.5).clamp(0.0, 1.0);
      if (alpha <= 0) continue;
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(faceAngle);
      canvas.scale(shown.scaleX, 1);
      final local = Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height);
      if (alpha < 1) canvas.saveLayer(local.inflate(4), Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      if (shown.face) {
        final id = st.cards[i];
        final sheet = g._sheets[id];
        final clip = g._clips[i];
        final frame = sheet == null
            ? -1
            : clip != null
            ? sheet.frameAt(clip.clip, now - clip.t0)
            : sheet.frameAt('blink', now + i * 0.37);
        final sway = clip == null ? 0.0 : math.sin((now - clip.t0) * 9) * (clip.clip == 'sad' ? 0.4 : 1);
        g._tiles.face(canvas, local, tilePicture(id), sheet: sheet, frame: frame, sway: sway);
      } else {
        g._tiles.back(canvas, local);
      }
      if (alpha < 1) canvas.restore();
      if (g._hint?.card == i) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(local.inflate(r.width * 0.06), Radius.circular(r.width * 0.15)),
          Paint()
            ..color = const Color(Tokens.colorBoardSelected)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r.width * 0.07,
        );
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}

MessageKey _hintKey(HintReason r) => switch (r) {
  HintReason.score => MessageKey.hintScore,
  _ => MessageKey.hintGeneric,
};
