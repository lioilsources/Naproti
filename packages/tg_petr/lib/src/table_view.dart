part of 'game.dart';

/// The middle of the table: the hand being drawn from, face down, and the last pair each seat discarded.
class _MiddlePainter extends CustomPainter {
  _MiddlePainter(this.g, this.lay, this.projection);

  final _PetrGameState g;
  final PetrLayout lay;
  final TableProjection projection;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    canvas.save();
    canvas.transform(projection.matrix);
    final cloth = g._art.table;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      cloth != null ? texturePaint(cloth, size.width * 0.5) : (Paint()..color = const Color(Tokens.colorBoardLight)),
    );
    if (!st.over) {
      final n = st.hand(st.holder).length;
      final reversed = g._turned(g.phys(st.holder));
      for (var k = 0; k < n; k++) {
        final i = reversed ? n - 1 - k : k;
        final r = lay.fan(i, n, reversed: reversed);
        g._tiles.back(canvas, r);
        if (g._glowDraws.contains(i)) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r.inflate(r.width * 0.04), Radius.circular(r.width * 0.14)),
            Paint()
              ..color = const Color(Tokens.colorBoardHighlight)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.width * 0.06,
          );
        }
        if (g._hint?.card == i) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r.inflate(r.width * 0.06), Radius.circular(r.width * 0.15)),
            Paint()
              ..color = const Color(Tokens.colorBoardSelected)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.width * 0.07,
          );
        }
      }
    }
    for (final p in Seat.values) {
      final d = st.discards(g.rulesOf(p));
      if (d.isEmpty) continue;
      final r = lay.lastPair(p);
      canvas.save();
      if (g._turned(p)) {
        canvas.translate(r.center.dx, r.center.dy);
        canvas.rotate(math.pi);
        canvas.translate(-r.center.dx, -r.center.dy);
      }
      final cw = r.height * lay.cardAspect;
      paintPetrCard(g._tiles, canvas, Rect.fromLTWH(r.left, r.top, cw, r.height), d.last, art: g._art);
      paintPetrCard(g._tiles, canvas, Rect.fromLTWH(r.right - cw, r.top, cw, r.height), d.last, art: g._art);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MiddlePainter old) => true;
}

/// A round button with two crossing arrows: shuffle my hand. [onTap] null = disabled.
class _ShuffleButton extends StatelessWidget {
  const _ShuffleButton({required this.size, this.onTap});

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.22),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(Tokens.colorUiButton)),
      child: CustomPaint(painter: _ShufflePainter(Color(onTap != null ? Tokens.colorUiText : Tokens.colorUiDisabled))),
    ),
  );
}

class _ShufflePainter extends CustomPainter {
  const _ShufflePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    Offset p(double x, double y) => Offset(x * s, y * s);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.1
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(.1 * s, .28 * s)
        ..cubicTo(.45 * s, .28 * s, .45 * s, .72 * s, .78 * s, .72 * s),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(.1 * s, .72 * s)
        ..cubicTo(.45 * s, .72 * s, .45 * s, .28 * s, .78 * s, .28 * s),
      stroke,
    );
    canvas.drawPath(Path()..addPolygon([p(.76, .12), p(.96, .28), p(.76, .44)], true), fill);
    canvas.drawPath(Path()..addPolygon([p(.76, .56), p(.96, .72), p(.76, .88)], true), fill);
  }

  @override
  bool shouldRepaint(_ShufflePainter old) => old.color != color;
}
