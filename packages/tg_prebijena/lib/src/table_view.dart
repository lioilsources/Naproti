part of 'game.dart';

/// Places on the level table in rules coordinates (seat A at the bottom); seat B's places are point-reflected
/// (specs/games/prebijena.md, Naproti). The physical flip turns the whole table by 180°.
class _Geo {
  _Geo(this.size) {
    cardH = math.min(size.height * 0.2, size.width * 0.24 * 11 / 8);
    cardW = cardH * 8 / 11;
  }

  final Size size;
  late final double cardW, cardH;

  Offset _reflect(Offset p) => Offset(size.width - p.dx, size.height - p.dy);
  Offset _of(Seat s, Offset forA) => s == Seat.a ? forA : _reflect(forA);

  Offset pile(Seat s) => _of(s, Offset(size.width * 0.3, size.height * 0.86));

  /// Card [j] of [n] in the seat's battle row; a war goes to the right of its player.
  Offset slot(Seat s, int j, int n) {
    final x0 = size.width * 0.3;
    final room = size.width * 0.94 - x0 - cardW / 2;
    final step = n <= 1 ? 0.0 : math.min(cardW * 0.34, room / (n - 1));
    return _of(s, Offset(x0 + j * step, size.height * 0.62));
  }

  Offset figure(Seat s) => _of(s, Offset(size.width * 0.76, size.height * 0.86 + cardH * 0.45));

  /// Rules point → physical table point.
  Offset physical(Offset p, bool flip) => flip ? _reflect(p) : p;
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.geo);

  final _PrebijenaGameState g;
  final _Geo geo;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    final now = g._frame.value;
    final flipS = g._g.flipMs / 1000, revealS = g._g.revealMs / 1000, collectS = g._g.collectMs / 1000;
    final art = g._art;
    final felt = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.04));
    canvas.drawRRect(
      felt,
      art.table != null
          ? texturePaint(art.table!, size.width * 0.5)
          : (Paint()..color = const Color(Tokens.colorPrebijenaFelt)),
    );
    final rim = art.edge != null
        ? texturePaint(art.edge!, size.width * 0.25)
        : (Paint()..color = const Color(Tokens.colorPrebijenaFeltEdge));
    canvas.drawRRect(
      felt,
      rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * (art.edge != null ? 0.03 : 0.015),
    );
    canvas.save();
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    for (final s in Seat.values) {
      _pile(canvas, geo.pile(s), st.piles[s]!.length);
    }
    if (g._glowA) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: geo.pile(Seat.a), width: geo.cardW, height: geo.cardH).inflate(geo.cardW * 0.08),
          Radius.circular(geo.cardW * 0.14),
        ),
        Paint()
          ..color = const Color(Tokens.colorBoardHighlight)
          ..style = PaintingStyle.stroke
          ..strokeWidth = geo.cardW * 0.06,
      );
    }
    final shown = g._shown;
    final battle = shown?.battle ?? st.table;
    for (final s in [Seat.b, Seat.a]) {
      final cards = <(int, bool)>[
        for (final f in battle[s]!)
          for (var i = 0; i < f.length; i++) (f[i], i == f.length - 1),
      ];
      final slide = g._slide[s];
      for (var j = 0; j < cards.length; j++) {
        final (card, open) = cards[j];
        final t = slide != null && j >= slide.from ? ((now - slide.t0) / flipS).clamp(0.0, 1.0) : 1.0;
        var at = Offset.lerp(geo.pile(s), geo.slot(s, j, cards.length), Curves.easeOut.transform(t))!;
        if (shown != null) {
          final ct = ((now - shown.t0 - flipS - revealS) / collectS).clamp(0.0, 1.0);
          at = Offset.lerp(at, geo.pile(shown.winner), Curves.easeIn.transform(ct))!;
        }
        final turn = open ? flipAt(t) : (scaleX: 1.0, face: false);
        _card(canvas, at, card, turn.face, turn.scaleX);
      }
    }
    canvas.restore();
    final figures = <FigureInstance>[
      for (final s in Seat.values)
        () {
          final cue = g._cues.at(s, now);
          return FigureInstance(
            team: s == Seat.a ? 0 : 1,
            role: Role.king,
            feet: geo.physical(geo.figure(s), g.flip),
            facing: SeatTransform.angleFor(g.phys(s)),
            phase: s == Seat.a ? 0 : 0.5,
            clip: cue.clip,
            clipT: cue.clipT,
            bubble: cue.bubble,
            bubbleT: cue.bubbleT,
          );
        }(),
    ];
    g._figures.paint(canvas, figures, timeS: now, heightDp: geo.cardH * 0.75);
  }

  void _pile(Canvas canvas, Offset c, int count) {
    final r = Rect.fromCenter(center: c, width: geo.cardW, height: geo.cardH);
    if (count == 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(geo.cardW * 0.1)),
        Paint()
          ..color = const Color(Tokens.colorPrebijenaFeltEdge)
          ..style = PaintingStyle.stroke
          ..strokeWidth = geo.cardW * 0.04,
      );
      return;
    }
    final layers = math.min(count, 4);
    for (var k = layers - 1; k >= 0; k--) {
      g._backs.back(canvas, r.shift(Offset(-k * geo.cardW * 0.03, -k * geo.cardW * 0.03)));
    }
  }

  void _card(Canvas canvas, Offset c, int card, bool face, double scaleX) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scaleX, 1);
    final r = Rect.fromCenter(center: Offset.zero, width: geo.cardW, height: geo.cardH);
    if (face) {
      g._faces.face(canvas, r, value: g._st.valueOf(card), suit: g._st.suitOf(card));
    } else {
      g._backs.back(canvas, r);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
