import 'dart:math' as math;
import 'dart:ui';

import 'package:shared_gen/shared_gen.dart';

import 'rules.dart';
import 'symbols.dart';

/// Where the symbols of a round card sit (spec "Naproti"): slot 0 in the centre and the rest on a ring turned by
/// [phase] degrees; with three symbols or fewer all sit on the ring. Offsets and radii are in card radii.
List<({Offset at, double r})> cardSlots(int k, int phase) {
  final centre = k > 3;
  final ringN = centre ? k - 1 : k;
  final ring = centre ? 0.62 : 0.5;
  final base = math.min(centre ? 0.28 : 0.4, ring * math.sin(math.pi / ringN) * 0.85 / 1.08);
  final turn = phase * math.pi / 180;
  return [
    if (centre) (at: Offset.zero, r: base),
    for (var i = 0; i < ringN; i++) (at: Offset.fromDirection(turn + i * 2 * math.pi / ringN, ring), r: base),
  ];
}

/// The symbol of [look] under [p] on a card of radius [radius] at [centre]: the nearest slot inside the card.
int? symbolAt(PostrehLook look, Offset centre, double radius, Offset p) {
  if ((p - centre).distance > radius) return null;
  final slots = cardSlots(look.symbols.length, look.phase);
  var best = 0;
  var bestD = double.infinity;
  for (var i = 0; i < slots.length; i++) {
    final d = (p - (centre + slots[i].at * radius)).distance;
    if (d < bestD) {
      bestD = d;
      best = i;
    }
  }
  return look.symbols[best];
}

final _paint = Paint()..isAntiAlias = true;

/// A round card: face with the symbols of [look], or the back when [look] is null. [mark] rings one symbol in
/// [markColor]; [dim] veils the card (a stopped seat).
void paintCard(
  Canvas canvas,
  Offset centre,
  double radius, {
  PostrehLook? look,
  int? mark,
  Color markColor = const Color(Tokens.colorPostrehMatch),
  bool dim = false,
}) {
  canvas.drawCircle(centre + Offset(0, radius * 0.04), radius, _paint..color = const Color(Tokens.colorFigureShadow));
  if (look == null) {
    canvas.drawCircle(centre, radius, _paint..color = const Color(Tokens.colorCardBackEdge));
    canvas.drawCircle(centre, radius * 0.93, _paint..color = const Color(Tokens.colorCardBack));
    final ring = Paint()
      ..color = const Color(Tokens.colorCardBackPattern)
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.06;
    for (final k in const [0.25, 0.5, 0.75]) {
      canvas.drawCircle(centre, radius * k, ring);
    }
    return;
  }
  canvas.drawCircle(centre, radius, _paint..color = const Color(Tokens.colorPostrehEdge));
  canvas.drawCircle(centre, radius * 0.95, _paint..color = const Color(Tokens.colorPostrehFace));
  final slots = cardSlots(look.symbols.length, look.phase);
  for (var i = 0; i < slots.length; i++) {
    final at = centre + slots[i].at * radius;
    final r = slots[i].r * radius * look.scale[i] / 100;
    if (look.symbols[i] == mark) {
      canvas.drawCircle(at, r * 1.25, _paint..color = markColor);
    }
    paintSymbol(canvas, look.symbols[i], at, r, look.rot[i].toDouble());
  }
  if (dim) canvas.drawCircle(centre, radius, _paint..color = const Color(Tokens.colorPostrehFrozen));
}

/// A pile of [n] card edges under a card (the cards still to come).
void paintPile(Canvas canvas, Offset centre, double radius, int n) {
  final shown = math.min(n, 6);
  for (var i = shown; i >= 1; i--) {
    final o = centre + Offset(0, radius * 0.025 * i);
    canvas.drawCircle(o, radius, _paint..color = const Color(Tokens.colorCardBackEdge));
    canvas.drawCircle(o, radius * 0.97, _paint..color = const Color(Tokens.colorCardBack));
  }
}
