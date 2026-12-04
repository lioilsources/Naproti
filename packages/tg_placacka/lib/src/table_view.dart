part of 'game.dart';

/// Picture index of the rules → shared tile picture of card_kit (spec Sloty): team A's six roles, critter, racer,
/// ball, fish.
const placackaTileIds = [0, 1, 2, 3, 4, 5, 12, 13, 14, 17];

/// Background per picture index, so a pair shows even without a live picture (spec Sloty).
const _pictureColors = [
  Tokens.colorPlacackaPic0,
  Tokens.colorPlacackaPic1,
  Tokens.colorPlacackaPic2,
  Tokens.colorPlacackaPic3,
  Tokens.colorPlacackaPic4,
  Tokens.colorPlacackaPic5,
  Tokens.colorPlacackaPic6,
  Tokens.colorPlacackaPic7,
  Tokens.colorPlacackaPic8,
  Tokens.colorPlacackaPic9,
];

/// Table geometry in rules coordinates (seat A at the bottom), physically turned 180° when [flip].
class _PlacackaView {
  _PlacackaView(this.size, {required this.flip}) {
    final ch = math.min(size.height * 0.22, size.width * 0.34 * 11 / 8);
    card = Size(ch * 8 / 11, ch);
  }

  /// Width over height of the table.
  static const aspect = 0.68;

  final Size size;
  final bool flip;
  late final Size card;

  Offset get center => size.center(Offset.zero);
  Rect get pile => Rect.fromCenter(center: center, width: card.width, height: card.height);

  /// The pile with a generous margin; the half a finger starts in decides the seat (HalfTouch).
  Rect get slapZone => pile.inflate(card.width * 0.55);

  /// Each seat's face-down stack lies at its own edge, on its right (centrally symmetric).
  Offset stackCenter(Seat s) {
    final c = Offset(size.width * 0.74, size.height - card.height * 0.5 - size.height * 0.06);
    return s == Seat.a ? c : Offset(size.width - c.dx, size.height - c.dy);
  }

  Rect stack(Seat s) => Rect.fromCenter(center: stackCenter(s), width: card.width, height: card.height);
  Rect stackZone(Seat s) => stack(s).inflate(card.width * 0.25);

  Offset toRules(Offset local) => flip ? Offset(size.width - local.dx, size.height - local.dy) : local;
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.view);

  final _PlacackaGameState g;
  final _PlacackaView view;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    final now = g._frame.value;
    if (view.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final felt = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.05));
    canvas.drawRRect(felt, Paint()..color = const Color(Tokens.colorPlacackaFelt));
    canvas.drawRRect(
      felt.deflate(3),
      Paint()
        ..color = const Color(Tokens.colorPlacackaFeltEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    // The two halves of the pile: each seat slaps its own (rules A bottom, B top).
    final zone = view.slapZone;
    final r = Radius.circular(view.card.width * 0.3);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(zone.left, view.center.dy, zone.right, zone.bottom),
        bottomLeft: r,
        bottomRight: r,
      ),
      Paint()..color = const Color(Tokens.colorPlacackaSlapA),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(Rect.fromLTRB(zone.left, zone.top, zone.right, view.center.dy), topLeft: r, topRight: r),
      Paint()..color = const Color(Tokens.colorPlacackaSlapB),
    );
    for (final s in Seat.values) {
      _stack(canvas, s, st.stackOf(s).length, st.turn == s && g.playing && !st.over);
    }
    _pile(canvas, st, now);
    _taken(canvas, now);
  }

  void _stack(Canvas canvas, Seat s, int n, bool turn) {
    final rect = view.stack(s);
    if (turn) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.inflate(view.card.width * 0.08), Radius.circular(view.card.width * 0.18)),
        Paint()
          ..color = const Color(Tokens.colorUiAccent)
          ..style = PaintingStyle.stroke
          ..strokeWidth = view.card.width * 0.05,
      );
    }
    final layers = math.min(4, (n + 5) ~/ 6);
    for (var k = layers - 1; k >= 0; k--) {
      g._tiles.back(canvas, rect.shift(Offset(k * 2.0, -k * 2.0)));
    }
  }

  /// Rotation of a pile card: towards the seat that flipped it (4.2, only face to face) with a small slant.
  double _angle(Seat by, int i) {
    final viewer = g._s.mode == SeatMode.naproti ? g.phys(by) : Seat.a;
    return SeatTransform.angleFor(viewer) - (view.flip ? math.pi : 0) + ((i * 37) % 11 - 5) * 0.035;
  }

  void _pile(Canvas canvas, PlacackaState st, double now) {
    final from = math.max(0, st.pile.length - 5);
    for (var i = from; i < st.pile.length; i++) {
      var at = view.center;
      var angle = _angle(st.pileBy[i], i);
      final fly = g._fly;
      if (i == st.pile.length - 1 && fly != null) {
        final t = ((now - fly.t0) / (g._g.flipMs / 1000)).clamp(0.0, 1.0);
        at = Offset.lerp(view.stackCenter(fly.by), view.center, Curves.easeOut.transform(t))!;
        angle *= t;
      }
      _face(canvas, at, angle, st.pile[i], i, now);
    }
  }

  void _taken(Canvas canvas, double now) {
    final take = g._take;
    if (take == null) return;
    final t = (now - take.t0) / (g._g.takeMs / 1000);
    if (t >= 1) return;
    final at = Offset.lerp(view.center, view.stackCenter(take.by), Curves.easeIn.transform(t.clamp(0.0, 1.0)))!;
    final from = math.max(0, take.cards.length - 3);
    for (var i = from; i < take.cards.length; i++) {
      _face(canvas, at, _angle(take.pileBy[i], i), take.cards[i], i, now);
    }
  }

  void _face(Canvas canvas, Offset at, double angle, int picture, int i, double now) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    final local = Rect.fromCenter(center: Offset.zero, width: view.card.width, height: view.card.height);
    final sheet = g._sheets[picture];
    g._tiles.face(
      canvas,
      local,
      tilePicture(placackaTileIds[picture]),
      sheet: sheet,
      frame: sheet == null ? -1 : sheet.frameAt('blink', now + i * 0.37),
      background: Color(_pictureColors[picture]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
