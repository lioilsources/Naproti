part of 'game.dart';

/// The table in physical coordinates under the seesaw projection (specs/table.md 4.8).
class _PrsiView {
  _PrsiView(this.layout, this.projection);

  final PrsiLayout layout;
  final TableProjection projection;

  Offset board(Offset local) => projection.toBoard(local);
}

/// Felt, the draw pile (with the seven penalty or the ace stop), the discard pile and the suit in force.
/// Drawn only from the public `view(state, null)`: no hand and no order of the draw pile.
class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.view);

  final _PrsiGameState g;
  final _PrsiView view;

  static final Map<String, TextPainter> _text = {};

  @override
  void paint(Canvas canvas, Size size) {
    final v = g._rules.view(g._st, null);
    final l = view.layout;
    final pile = (v['pile'] as List).cast<int>();
    final deck = v['deck'] as int;
    final sevens = v['sevens'] as int;
    final ace = v['ace'] as bool;
    final suit = v['suit'] as int;
    // Faces on the table look at the seat to move, but only face to face (4.2, 4.5).
    final mover = g._physToMove ?? Seat.a;
    final viewer = g._s.mode == SeatMode.naproti ? mover : Seat.a;
    final turn = viewer == Seat.b ? math.pi : 0.0;

    canvas.save();
    canvas.transform(view.projection.matrix);
    final art = g._art;
    final felt = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03));
    canvas.drawRRect(
      felt,
      art.table != null
          ? texturePaint(art.table!, size.width * 0.5)
          : (Paint()..color = const Color(Tokens.colorPrsiFelt)),
    );
    final rim = art.edge != null
        ? texturePaint(art.edge!, size.width * 0.25)
        : (Paint()..color = const Color(Tokens.colorPrsiFeltEdge));
    canvas.drawRRect(
      felt,
      rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * (art.edge != null ? 0.03 : 0.012),
    );

    // Draw pile: a few backs give it height.
    final dp = l.drawPile;
    final edge = Paint()
      ..color = const Color(Tokens.colorCardFrameEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = dp.width * 0.03;
    if (deck == 0) {
      canvas.drawRRect(RRect.fromRectAndRadius(dp, Radius.circular(dp.width * 0.1)), edge);
    }
    for (var i = 0; i < math.min(deck, 4); i++) {
      g._cards.back(canvas, dp.shift(Offset(-i * dp.width * 0.03, -i * dp.width * 0.03)));
    }
    if (sevens > 0) _badge(canvas, dp.center, dp.width * 0.3, '+${2 * sevens}', turn);
    if (ace) _stop(canvas, dp.center, dp.width * 0.3);
    final hint = g._hint;
    if ((hint != null && hint.card == null) || g._glow(Seat.a).pile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(dp.inflate(dp.width * 0.08), Radius.circular(dp.width * 0.16)),
        Paint()
          ..color = const Color(Tokens.colorBoardSelected)
          ..style = PaintingStyle.stroke
          ..strokeWidth = dp.width * 0.06,
      );
    }

    // Discard pile: the top card, the one before it peeking out askew.
    final r = l.discard;
    for (var k = math.min(pile.length, 2); k >= 1; k--) {
      final card = pile[pile.length - k];
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(turn + (k == 2 ? -0.12 : 0));
      g._cards.face(canvas, Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), card);
      canvas.restore();
    }

    // The suit in force; ringed when a svršek chose another suit than the top card's.
    final sc = l.suitCenter, sr = l.suitRadius;
    canvas.drawCircle(sc, sr, Paint()..color = const Color(Tokens.colorCardFrame));
    if (pile.isNotEmpty && suitOf(pile.last) != suit) {
      canvas.drawCircle(
        sc,
        sr,
        Paint()
          ..color = const Color(Tokens.colorBoardSelected)
          ..style = PaintingStyle.stroke
          ..strokeWidth = sr * 0.16,
      );
    }
    canvas.save();
    canvas.translate(sc.dx, sc.dy);
    canvas.rotate(turn);
    g._cards.pip(canvas, sr * 1.2, suit);
    canvas.restore();
    canvas.restore();
  }

  /// The seven penalty: how many cards the mover draws, readable from both edges.
  void _badge(Canvas canvas, Offset c, double radius, String label, double turn) {
    canvas.drawCircle(c, radius, Paint()..color = const Color(Tokens.colorPrsiPenalty));
    final key = '$label|${radius.toStringAsFixed(1)}';
    final t = _text.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: const Color(Tokens.colorCardFrame), fontSize: radius, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(turn);
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    canvas.restore();
  }

  /// The ace: a stop sign on the draw pile (tap it to stand).
  void _stop(Canvas canvas, Offset c, double radius) {
    canvas.drawCircle(c, radius, Paint()..color = const Color(Tokens.colorPrsiPenalty));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: radius * 1.3, height: radius * 0.36),
        Radius.circular(radius * 0.1),
      ),
      Paint()..color = const Color(Tokens.colorCardFrame),
    );
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
