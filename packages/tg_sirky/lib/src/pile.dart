part of 'game.dart';

/// Where the matches lie, in flat table coordinates (before the tilt). The pile is laid out centrally
/// symmetric, so both seats see it the same; heads alternate up and down. The tallies of won rounds lie
/// along each physical edge.
class _Pile {
  _Pile(this.size, {required this.n, required this.maxStart, required this.projection});

  final Size size;

  /// Matches laid out at the start of this round.
  final int n;
  final int maxStart;
  final TableProjection projection;

  int get cols => math.max(1, math.sqrt(maxStart).ceil());
  int get rowsMax => (maxStart + cols - 1) ~/ cols;
  int get rows => math.max(1, (n + cols - 1) ~/ cols);
  double get tallyH => size.height * 0.12;
  Rect get area => Rect.fromLTRB(size.width * 0.06, tallyH, size.width * 0.94, size.height - tallyH);
  double get cellW => area.width / cols;
  double get cellH => area.height / rowsMax;
  double get matchLen => math.min(cellH * 0.82, cellW * 1.6);
  double get matchW => matchLen * 0.11;

  int _inRow(int r) => r == rows - 1 ? n - r * cols : cols;

  Offset slot(int i) {
    final r = i ~/ cols, c = i % cols;
    return area.center + Offset((c - (_inRow(r) - 1) / 2) * cellW, (r - (rows - 1) / 2) * cellH);
  }

  bool headUp(int i) => (i ~/ cols + i % cols).isEven;

  /// The slot under a table-local (screen) point among [present], or null.
  int? hit(Offset local, Iterable<int> present) {
    final p = projection.toBoard(local);
    for (final i in present) {
      final r = Rect.fromCenter(center: slot(i), width: cellW, height: cellH);
      if (r.contains(p)) return i;
    }
    return null;
  }
}

class _PilePainter extends CustomPainter {
  _PilePainter(this.g, this.pile);

  final _SirkyGameState g;
  final _Pile pile;

  @override
  void paint(Canvas canvas, Size size) {
    final now = g._frame.value;
    canvas.save();
    canvas.transform(pile.projection.matrix);
    final art = g._art;
    final table = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.04));
    canvas.drawRRect(
      table,
      art.table != null
          ? texturePaint(art.table!, size.width * 0.5)
          : (Paint()..color = const Color(Tokens.colorBoardLight)),
    );
    final rim = art.edge != null
        ? texturePaint(art.edge!, size.width * 0.25)
        : (Paint()..color = const Color(Tokens.colorBoardEdge));
    canvas.drawRRect(
      table,
      rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * (art.edge != null ? 0.03 : 0.012),
    );
    for (final phys in Seat.values) {
      _tally(canvas, size, phys);
    }
    final glow = <int>{...g._selected, ...?g._hint?.slots};
    for (final i in g._slots) {
      _match(canvas, pile.slot(i), pile.headUp(i), selected: glow.contains(i));
    }
    final anim = g._anim;
    if (anim != null) {
      final t = ((now - anim.t0) * 1000 / g._sirky.takeMs).clamp(0.0, 1.0);
      final edgeY = anim.toward == Seat.a ? size.height + pile.matchLen : -pile.matchLen;
      for (final i in anim.slots) {
        final from = pile.slot(i);
        final at = Offset(from.dx, from.dy + (edgeY - from.dy) * t * t);
        _match(canvas, at, pile.headUp(i), alpha: 1 - t);
      }
    }
    canvas.restore();
  }

  void _match(Canvas canvas, Offset c, bool up, {bool selected = false, double alpha = 1}) {
    final len = pile.matchLen, w = pile.matchW;
    if (selected) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: w * 4.5, height: len * 1.15), Radius.circular(w * 2)),
        Paint()..color = const Color(Tokens.colorBoardSelected),
      );
    }
    final img = g._art.match;
    if (img != null) {
      // The pack's match stands head up; the code layout turns every other one over.
      final h = len, w2 = h * img.width / img.height;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      if (!up) canvas.rotate(math.pi);
      paintCover(
        canvas,
        img,
        Rect.fromCenter(center: Offset.zero, width: w2, height: h),
        opacity: alpha,
        keepTop: true,
      );
      canvas.restore();
      return;
    }
    final a = (alpha.clamp(0.0, 1.0) * 255).round();
    final stick = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: w, height: len), Radius.circular(w / 2));
    canvas.drawRRect(
      stick.shift(Offset(w * 0.4, w * 0.4)),
      Paint()..color = const Color(Tokens.colorFigureShadow).withAlpha((a * 0.33).round()),
    );
    canvas.drawRRect(stick, Paint()..color = const Color(Tokens.colorCardProp).withAlpha(a));
    canvas.drawRRect(
      stick,
      Paint()
        ..color = const Color(Tokens.colorBoardEdge).withAlpha(a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.18,
    );
    final head = Offset(c.dx, c.dy + (up ? -1 : 1) * (len / 2 - w * 0.9));
    canvas.drawOval(
      Rect.fromCenter(center: head, width: w * 1.8, height: w * 2.6),
      Paint()..color = const Color(Tokens.colorCardBall).withAlpha(a),
    );
  }

  /// One slot per round to win along the physical edge of [phys], filled for rounds won.
  void _tally(Canvas canvas, Size size, Seat phys) {
    final rulesSeat = g.rulesOf(phys);
    final need = g._rules.config.roundsToWin;
    final won = g._st.rounds(rulesSeat);
    final y = phys == Seat.a ? size.height - pile.tallyH / 2 : pile.tallyH / 2;
    final r = math.min(pile.tallyH * 0.28, size.width / (need * 3.2));
    final color = Color(rulesSeat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB);
    final edge = Color(rulesSeat == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark);
    for (var k = 0; k < need; k++) {
      // From the seat's own left: seat B reads its row turned by 180°.
      final i = phys == Seat.a ? k : need - 1 - k;
      final c = Offset(size.width / 2 + (i - (need - 1) / 2) * r * 2.8, y);
      final king = g._art.kings[rulesSeat == Seat.a ? 0 : 1];
      if (k < won && king != null) {
        canvas.drawCircle(c, r, Paint()..color = color);
        canvas.save();
        // The portrait looks at its own seat.
        canvas.translate(c.dx, c.dy);
        if (phys == Seat.b) canvas.rotate(math.pi);
        paintRound(canvas, king, Offset.zero, r * 0.9);
        canvas.restore();
      } else if (k < won) {
        canvas.drawCircle(c, r, Paint()..color = color);
      }
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.22,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PilePainter old) => true;
}
