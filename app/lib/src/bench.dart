import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';
import 'package:tg_dama/tg_dama.dart';

/// Measurement R2 / 4.8 (M0): 40 animated figures with drawAtlas on a board that keeps swinging.
/// Shows fps from the engine's frame timings; run it in a profile build on the reference phone.
class BenchScreen extends StatefulWidget {
  const BenchScreen({super.key, required this.setup});

  final TableSetup setup;

  @override
  State<BenchScreen> createState() => _BenchScreenState();
}

class _BenchScreenState extends State<BenchScreen> with TickerProviderStateMixin {
  static const count = 40;
  late final SeesawController _seesaw;
  late final Ticker _ticker;
  final _sprites = FigureSprites.l0();
  late final _painter = FigurePainter(_sprites);
  final _time = ValueNotifier<double>(0);
  final List<FrameTiming> _timings = [];
  Timer? _swing;
  Seat _side = Seat.a;
  String _fps = '…';

  TuningTable get _t => widget.setup.tuning.table;

  @override
  void initState() {
    super.initState();
    _seesaw = SeesawController(this, maxDeg: _t.tilt.deg, swingMs: _t.tilt.swingMs, bounce: _t.tilt.bounce);
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6)..start();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _swing = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      _side = _side.other;
      _seesaw.swingTo(_side);
    });
  }

  void _onTimings(List<FrameTiming> t) {
    _timings.addAll(t);
    if (_timings.length < 30) return;
    final spanUs =
        _timings.last.timestampInMicroseconds(FramePhase.rasterFinish) -
        _timings.first.timestampInMicroseconds(FramePhase.vsyncStart);
    final fps = spanUs <= 0 ? 0 : (_timings.length - 1) * 1e6 / spanUs;
    final worst = _timings.map((f) => f.totalSpan.inMicroseconds).reduce(math.max) / 1000;
    _timings.clear();
    if (mounted) {
      setState(
        () => _fps =
            '${tr(widget.setup.locale, MessageKey.benchFps, {'fps': fps.toStringAsFixed(1), 'n': count})} · max ${worst.toStringAsFixed(1)} ms',
      );
    }
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _swing?.cancel();
    _ticker.dispose();
    _seesaw.dispose();
    _sprites.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(Tokens.colorUiBackground),
    child: GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: LayoutBuilder(
        builder: (context, c) {
          final side = math.min(c.maxWidth, c.maxHeight - 2 * _t.apronMinDp);
          return Stack(
            children: [
              Positioned(
                left: (c.maxWidth - side) / 2,
                top: (c.maxHeight - side) / 2,
                width: side,
                height: side,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_seesaw, _time]),
                  builder: (context, _) => _frame(side),
                ),
              ),
              Positioned(
                left: Tokens.spaceMd,
                top: MediaQuery.of(context).padding.top + Tokens.spaceMd,
                child: Text(
                  _fps,
                  style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _frame(double side) {
    final pr = TableProjection(Size.square(side), deg: _seesaw.deg, camera: _t.tilt.camera);
    final view = DamaView(side, flip: false, projection: pr);
    final cell = side / 8;
    final t = _time.value;
    final figures = [
      for (var i = 0; i < count; i++)
        () {
          final p = Offset((i % 8 + 0.5) * cell, (i ~/ 8 + (i >= 20 ? 3 : 0) + 0.5) * cell);
          final s = pr.depthScale(p);
          final owner = i < 20 ? Seat.b : Seat.a;
          return FigureInstance(
            team: owner == Seat.a ? 0 : 1,
            role: Role.values[i % 6],
            feet: pr.toScreen(p) + Offset(0, cell * 0.32 * s),
            scale: s,
            facing: widget.setup.tiltFigures == TiltFigures.turn
                ? SeatTransform.angleFor(_side)
                : SeatTransform.angleFor(owner),
            phase: i / count,
            hop: (t * 0.8 + i / 7) % 1 < 0.4 ? ((t * 0.8 + i / 7) % 1) / 0.4 : 0,
          );
        }(),
    ];
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: BoardPainter(
              view: view,
              deg: _seesaw.deg,
              thickness: _t.tilt.thickness,
              highlights: const {},
              selected: const [],
              lastMove: const [],
            ),
          ),
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: PiecesPainter(figures: figures, painter: _painter, timeS: t, heightDp: cell * 0.95),
          ),
        ),
      ],
    );
  }
}
