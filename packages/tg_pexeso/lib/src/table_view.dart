part of 'game.dart';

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
    final mover = g._physToMove ?? (g.flip ? Seat.b : Seat.a);
    // Only face to face do the faces turn (4.5: solo and loutky stay upright for seat A).
    final viewer = g._s.mode == SeatMode.naproti ? mover : Seat.a;
    final faceAngle = SeatTransform.angleFor(viewer) - (view.flip ? math.pi : 0);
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
      final glow = g._glow(i);
      if (glow > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(local.inflate(r.width * 0.04), Radius.circular(r.width * 0.14)),
          Paint()
            ..color = const Color(Tokens.colorBoardHighlight).withValues(alpha: glow)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r.width * 0.06,
        );
      }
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
