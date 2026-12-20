import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'glyphs.dart';

/// Pause, result and draw come twice, one copy in each half (specs/table.md 4.2).
/// [builder] gets the seat whose half it fills; B's half is turned 180° unless [puppets].
class TwoSided extends StatelessWidget {
  const TwoSided({super.key, required this.builder, this.puppets = false});

  final Widget Function(BuildContext context, Seat seat) builder;
  final bool puppets;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(Tokens.colorUiScrim),
    child: Column(
      children: [
        Expanded(
          child: puppets ? const SizedBox.shrink() : RotatedBox(quarterTurns: 2, child: builder(context, Seat.b)),
        ),
        Expanded(child: builder(context, Seat.a)),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.buttons, this.top});

  final String title;
  final List<Widget> buttons;
  final Widget? top;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?top,
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(Tokens.colorUiText),
            fontSize: Tokens.fontXl,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: Tokens.spaceLg),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final b in buttons) Padding(padding: const EdgeInsets.all(Tokens.spaceSm), child: b)],
        ),
      ],
    ),
  );
}

/// Pause in both halves: resume, the rules, or give up.
class PauseOverlay extends StatelessWidget {
  const PauseOverlay({
    super.key,
    required this.locale,
    required this.buttonDp,
    required this.onResume,
    required this.onGiveUp,
    this.onRules,
    this.puppets = false,
  });

  final String locale;
  final double buttonDp;
  final VoidCallback onResume;
  final void Function(Seat seat) onGiveUp;

  /// Opens the rule cards for the seat that asked; null hides the button.
  final void Function(Seat seat)? onRules;
  final bool puppets;

  @override
  Widget build(BuildContext context) => TwoSided(
    puppets: puppets,
    builder: (context, seat) => _Panel(
      title: tr(locale, MessageKey.pauseTitle),
      buttons: [
        GlyphButton(glyph: Glyph.play, size: buttonDp * 1.3, onTap: onResume, strong: true),
        if (onRules != null)
          GlyphButton(
            key: ValueKey('pause-rules-${seat.name}'),
            glyph: Glyph.help,
            size: buttonDp * 1.3,
            onTap: () => onRules!(seat),
          ),
        GlyphButton(glyph: Glyph.flag, size: buttonDp * 1.3, onTap: () => onGiveUp(seat)),
      ],
    ),
  );
}

/// The result in both halves; each seat reads its own outcome. Rematch or another game (4.7).
class ResultOverlay extends StatelessWidget {
  const ResultOverlay({
    super.key,
    required this.locale,
    required this.buttonDp,
    required this.winner,
    required this.onRematch,
    required this.onOther,
    this.stars,
    this.puppets = false,
  });

  final String locale;
  final double buttonDp;

  /// Null = draw.
  final Seat? winner;
  final VoidCallback onRematch, onOther;

  /// Solo only: stars of seat A.
  final int? stars;
  final bool puppets;

  @override
  Widget build(BuildContext context) => TwoSided(
    puppets: puppets,
    builder: (context, seat) {
      final key = winner == null
          ? MessageKey.resultDraw
          : winner == seat
          ? MessageKey.resultWin
          : MessageKey.resultLose;
      return _Panel(
        top: stars != null && seat == Seat.a ? _Stars(stars!, size: buttonDp) : null,
        title: tr(locale, key),
        buttons: [
          GlyphButton(glyph: Glyph.replay, size: buttonDp * 1.3, onTap: onRematch, strong: true),
          GlyphButton(glyph: Glyph.shelf, size: buttonDp * 1.3, onTap: onOther),
        ],
      );
    },
  );
}

class _Stars extends StatelessWidget {
  const _Stars(this.n, {required this.size});
  final int n;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _StarPainter(i < n)),
        ),
    ],
  );
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.on);
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.45;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = Color(on ? Tokens.colorUiAccent : Tokens.colorUiDisabled));
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.on != on;
}

/// Who starts (4.7): an arrow spins in the middle of the table and stops at [start].
class DrawOverlay extends StatefulWidget {
  const DrawOverlay({super.key, required this.start, required this.ms, required this.onDone, required this.locale});

  final Seat start;
  final int ms;
  final VoidCallback onDone;
  final String locale;

  @override
  State<DrawOverlay> createState() => _DrawOverlayState();
}

class _DrawOverlayState extends State<DrawOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(
          vsync: this,
          duration: Duration(milliseconds: widget.ms),
        )
        ..forward().whenComplete(
          () => Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) widget.onDone();
          }),
        );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Three full turns plus the last half turn decide; pointing down = seat A.
    final end = 6 * math.pi + (widget.start == Seat.a ? math.pi : 0);
    return TwoSided(
      builder: (context, seat) => Center(
        child: Text(
          tr(widget.locale, MessageKey.drawTitle),
          style: const TextStyle(
            color: Color(Tokens.colorUiText),
            fontSize: Tokens.fontLg,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ).withCenter(
      AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_c.value);
          return Transform.rotate(
            angle: end * t,
            child: const SizedBox.square(dimension: 120, child: CustomPaint(painter: _ArrowPainter())),
          );
        },
      ),
    );
  }
}

extension on Widget {
  Widget withCenter(Widget center) => Stack(
    children: [
      Positioned.fill(child: this),
      Center(child: center),
    ],
  );
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * .5, 0)
      ..lineTo(w * .8, h * .35)
      ..lineTo(w * .6, h * .35)
      ..lineTo(w * .6, h)
      ..lineTo(w * .4, h)
      ..lineTo(w * .4, h * .35)
      ..lineTo(w * .2, h * .35)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(Tokens.colorUiAccent));
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}
