import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'pond_view.dart';
import 'rules.dart';

/// The rules config from the tuning (spec "Config").
Map<String, Object?> rybkyConfig(TuningGamesRybky g) => {
  'gameTicks': g.gameTicks,
  'width': g.width,
  'height': g.height,
  'bank': g.bank,
  'out': g.out,
  'maxFish': g.maxFish,
  'startPairs': g.startPairs,
  'spawnEvery': g.spawnEvery,
  'sizePct': g.sizePct,
  'points': g.points,
  'fishR': g.fishR,
  'speed': g.speed,
  'maxVy': g.maxVy,
  'reach': g.reach,
  'reelTicks': g.reelTicks,
  'missTicks': g.missTicks,
  'aiMissPct': g.aiMissPct,
  'aiBigPct': g.aiBigPct,
  'starLead': g.starLead,
};

/// Rybičky at the table (specs/games/rybky.md v1): one pond, each seat fishes in its own half by tapping a fish,
/// both at once. In solo the guide casts after its reaction time.
class RybkyGame extends StatefulWidget {
  const RybkyGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(RybkyState state)? onState;
  final Skin? skin;

  @override
  State<RybkyGame> createState() => _RybkyGameState();
}

typedef _Cast = ({Seat phys, Offset at, Fish? fish, int ms});

class _RybkyGameState extends State<RybkyGame> with TickerProviderStateMixin, TableShell<RybkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesRybky get _g => _s.tuning.games.rybky;

  final _rules = RybkyRules();
  late RybkyState _st;
  late final TickLoop _loop;
  final _frame = ValueNotifier<int>(0);
  late Map<Seat, Prng> _ai;
  late Prng _react;
  int? _aiDue;
  int _secondsShown = -1;
  final List<ui.Image?> _images = [null, null, null];
  final List<_Cast> _casts = [];
  PondView? _view;

  @override
  void initState() {
    super.initState();
    initShell();
    _loop = TickLoop(
      this,
      hz: _g.tickHz,
      paused: () => paused,
      running: () => phase == TablePhase.play,
      ticks: _ticks,
      frame: () => _frame.value++,
    );
    _start(first: true);
    _loadSkin();
  }

  /// The world's three fish (`props.fish_s|m|l`, 9.2); code drawing otherwise.
  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    for (var i = 0; i < 3; i++) {
      final img = await skin.image('props.fish_${sizeNames[i]}');
      if (!mounted) return;
      if (img != null) setState(() => _images[i] = img);
    }
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    _st = _rules.init(rybkyConfig(_g), roundSeed);
    _ai = {for (final s in Seat.values) s: seatAiPrng(roundSeed, s)};
    _react = Prng(roundSeed ^ 0x5F15);
    _aiDue = null;
    _secondsShown = -1;
    _casts.clear();
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    _loop.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void afterMove() {
    if (!mounted || finishIfOver(_st.over)) return;
    seesaw.swingTo(null);
  }

  void _apply(RybkyAction a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    var changed = false;
    for (final e in _rules.events(prev, a, _st)) {
      switch (e.type) {
        case GameEventType.scored:
          _s.sound.play('capture');
          changed = true;
        case GameEventType.missed:
          _s.sound.play('place');
        default:
      }
    }
    if (a.op == RybkyOp.cast) _mark(prev, a);
    final secs = (_st.ticksLeft + _g.tickHz - 1) ~/ _g.tickHz;
    if (changed || secs != _secondsShown || _st.over) {
      _secondsShown = secs;
      setState(() {});
    }
    widget.onState?.call(_st);
    if (_st.over) afterMove();
  }

  /// Remembers a cast for the line, the ripple or the reeled fish.
  void _mark(RybkyState prev, RybkyAction a) {
    final v = _view;
    if (v == null) return;
    final left = {for (final f in _st.fish) f.id};
    final caught = prev.fish.where((f) => !left.contains(f.id));
    _casts.add((
      phys: phys(a.by!),
      at: v.toScreen(a.x, a.y),
      fish: caught.isEmpty ? null : caught.first,
      ms: clock.elapsedMilliseconds,
    ));
  }

  void _ticks(int n) {
    for (var k = 0; k < n && !_st.over; k++) {
      if (clock.elapsed.inSeconds >= _g.timeCapS) {
        _apply(const RybkyAction.timeout());
        break;
      }
      _apply(const RybkyAction.tick(1));
      _guide();
    }
  }

  /// Solo: once a fish swims in the guide's half and its line is back, it casts after its reaction time (spec "AI").
  void _guide() {
    if (_s.mode != SeatMode.solo || _st.over) return;
    final seat = rulesOf(Seat.b);
    if (!_rules.canCast(_st, seat) || _rules.targets(_st, seat).isEmpty) {
      _aiDue = null;
      return;
    }
    _aiDue ??= _st.tick + _reactTicks();
    if (_st.tick < _aiDue!) return;
    _aiDue = null;
    _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
  }

  int _reactTicks() {
    final ms = _g.aiReactMs[_s.aiLevel - 1] + _react.nextInt(2 * _g.aiJitterMs + 1) - _g.aiJitterMs;
    return math.max(1, ms * _g.tickHz ~/ 1000);
  }

  void _onTable(SeatPointer p, PondView v) {
    if (p.phase != PointerPhase.down || !playing || _st.over || isGuide(p.seat)) return;
    final seat = rulesOf(p.seat);
    if (!_rules.canCast(_st, seat)) return;
    final at = v.toPond(p.local);
    // The finger started in its own half; keep the hook there (the pond may not fill the table box).
    final c = _st.config;
    final y = seat == Seat.a ? math.max(c.half, at.y) : math.min(c.half - 1, at.y);
    _apply(RybkyAction.cast(seat, at.x, y));
  }

  List<CastMark> _marks() {
    final now = clock.elapsedMilliseconds;
    _casts.removeWhere((c) => now - c.ms > (c.fish == null ? _g.splashMs : _g.catchMs));
    return [
      for (final c in _casts)
        CastMark(
          phys: c.phys,
          at: c.at,
          fish: c.fish,
          t: ((now - c.ms) / (c.fish == null ? _g.splashMs : _g.catchMs)).clamp(0.0, 1.0),
        ),
    ];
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
            aspect: _g.width / _g.height,
            puppets: _s.mode == SeatMode.loutky,
          );
          final view = PondView(layout.table.size, width: _g.width, height: _g.height, flip: flip);
          _view = view;
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) => CustomPaint(
                size: view.size,
                painter: PondPainter(
                  view: view,
                  fish: _st.fish,
                  config: _st.config,
                  images: _images,
                  marks: _marks(),
                  wave: clock.elapsedMilliseconds / 1000,
                ),
              ),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => playing ? HalfTouch(view.halfOf) : const TurnTouch(null),
              onTable: (p) => _onTable(p, view),
            ),
          );
        },
      ),
    );
  }

  Widget _apron(Seat p) {
    final seat = rulesOf(p);
    final fresh = _st.caughtA + _st.caughtB == 0 && !isGuide(p);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: tableTuning.buttonDp,
      data: ApronData(
        seat: p,
        team: seat == Seat.a ? 0 : 1,
        score: '${_st.scoreOf(seat)}',
        toMove: playing,
        guide: isGuide(p),
        notice: phase != TablePhase.play
            ? null
            : fresh
            ? tr(locale, MessageKey.rybkyCatch)
            : tr(locale, MessageKey.rybkyTime, {'s': math.max(0, _secondsShown)}),
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}
