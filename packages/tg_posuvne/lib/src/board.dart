import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

/// Where the puzzles sit on the table (specs/games/posuvne.md "Naproti"): physical seat A in the bottom half,
/// B in the top half. A [turned] B (mode naproti) is drawn as the bottom board under `SeatTransform`, so it faces
/// its owner; otherwise B's board simply sits in the top half.
Rect posuvneBoardRect(Size table, Seat phys, {required bool turned, required double share}) {
  final halfH = table.height / 2;
  final side = math.min(table.width, halfH) * share;
  final bottom = phys == Seat.a || turned;
  final cy = bottom ? halfH + halfH / 2 : halfH / 2;
  return Rect.fromCenter(center: Offset(table.width / 2, cy), width: side, height: side);
}

/// The physical seat whose half holds [local].
Seat posuvneHalfOf(Size table, Offset local) => local.dy >= table.height / 2 ? Seat.a : Seat.b;

/// A table-local point as seen on the board of [phys] (undoes the 180° turn of B).
Offset posuvneToBoard(Size table, Seat phys, Offset local, {required bool turned}) =>
    phys == Seat.b && turned ? SeatTransform(table).map(local, Seat.b) : local;

/// The cell under [p] on an n × n board in [board], or null outside.
int? posuvneCellAt(Rect board, int n, Offset p) {
  if (!board.contains(p)) return null;
  final cell = board.width / n;
  final c = ((p.dx - board.left) / cell).floor().clamp(0, n - 1);
  final r = ((p.dy - board.top) / cell).floor().clamp(0, n - 1);
  return r * n + c;
}

/// Centre of cell [index] in [board] (tests and hints).
Offset posuvneCellCentre(Rect board, int n, int index) {
  final cell = board.width / n;
  return board.topLeft + Offset((index % n + 0.5) * cell, (index ~/ n + 0.5) * cell);
}

/// The common picture of the puzzle, drawn by code into [r] (a world image slot comes later, spec "Sloty").
void paintPosuvnePicture(Canvas canvas, Rect r) {
  Paint p(int c) => Paint()..color = Color(c);
  final w = r.width, h = r.height;
  Offset at(double x, double y) => r.topLeft + Offset(x * w, y * h);
  canvas.drawRect(r, p(Tokens.colorPosuvneSky));
  canvas.drawCircle(at(0.80, 0.18), w * 0.11, p(Tokens.colorPosuvneSun));
  for (final (x, y, k) in [(0.22, 0.16, 1.0), (0.50, 0.26, 0.8)]) {
    for (final (dx, dy, rr) in [(-0.06, 0.0, 0.055), (0.0, -0.025, 0.07), (0.07, 0.0, 0.05)]) {
      canvas.drawCircle(at(x + dx * k, y + dy * k), w * rr * k, p(Tokens.colorPosuvneCloud));
    }
  }
  canvas.drawOval(
    Rect.fromCenter(center: at(0.15, 0.78), width: w * 1.3, height: h * 0.6),
    p(Tokens.colorPosuvneHillFar),
  );
  canvas.drawOval(Rect.fromCenter(center: at(0.85, 0.92), width: w * 1.4, height: h * 0.7), p(Tokens.colorPosuvneHill));
  // House on the left hill.
  final house = Rect.fromLTWH(r.left + w * 0.14, r.top + h * 0.48, w * 0.30, h * 0.22);
  canvas.drawRect(house, p(Tokens.colorPosuvneHouse));
  canvas.drawPath(
    Path()
      ..moveTo(house.left - w * 0.04, house.top)
      ..lineTo(house.center.dx, house.top - h * 0.15)
      ..lineTo(house.right + w * 0.04, house.top)
      ..close(),
    p(Tokens.colorPosuvneRoof),
  );
  canvas.drawRect(
    Rect.fromLTWH(house.left + w * 0.04, house.top + h * 0.05, w * 0.08, h * 0.07),
    p(Tokens.colorPosuvneWindow),
  );
  canvas.drawRect(
    Rect.fromLTWH(house.right - w * 0.12, house.top + h * 0.08, w * 0.07, h * 0.14),
    p(Tokens.colorPosuvneRoof),
  );
  // Tree on the right.
  canvas.drawRect(Rect.fromLTWH(r.left + w * 0.70, r.top + h * 0.55, w * 0.06, h * 0.2), p(Tokens.colorPosuvneTrunk));
  canvas.drawCircle(at(0.73, 0.50), w * 0.13, p(Tokens.colorPosuvneTree));
  // Flowers along the bottom.
  for (final x in [0.10, 0.30, 0.52, 0.88]) {
    canvas.drawCircle(at(x, 0.90), w * 0.03, p(Tokens.colorPosuvneFlower));
    canvas.drawCircle(at(x, 0.90), w * 0.012, p(Tokens.colorPosuvneSun));
  }
}

/// The common picture in [r]: the world's [art] when it has one, else the code's landscape.
void _picture(Canvas canvas, Rect r, ui.Image? art) =>
    art == null ? paintPosuvnePicture(canvas, r) : paintCover(canvas, art, r);

/// One puzzle: frame, empty slot, tiles each showing its part of the picture and a small number.
/// [hint] lights that tile; a solved board shows the whole picture. [picture] and [frame] are world art
/// (`puzzle.picture`, `board.edge`); null draws them by code.
void paintPosuvneBoard(
  Canvas canvas,
  Rect board,
  List<int> tiles,
  int n, {
  required double gapShare,
  int? hint,
  bool dim = false,
  ui.Image? picture,
  ui.Image? frame,
}) {
  final cell = board.width / n;
  final pad = cell * gapShare;
  final radius = Radius.circular(cell * 0.08);
  final rim = RRect.fromRectAndRadius(board.inflate(pad * 2), Radius.circular(cell * 0.12));
  if (frame != null) {
    paintTexture(canvas, frame, rim.outerRect, rrect: rim, tile: cell);
  } else {
    canvas.drawRRect(rim, Paint()..color = const Color(Tokens.colorPosuvneFrame));
  }
  canvas.drawRect(board, Paint()..color = const Color(Tokens.colorPosuvneSlot));
  var solved = tiles.last == 0;
  for (var i = 0; i < tiles.length - 1 && solved; i++) {
    solved = tiles[i] == i + 1;
  }
  if (solved) {
    _picture(canvas, board, picture);
    canvas.drawRect(
      board.inflate(pad),
      Paint()
        ..color = const Color(Tokens.colorPosuvneSolved)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pad * 2,
    );
    return;
  }
  for (var pos = 0; pos < tiles.length; pos++) {
    final v = tiles[pos];
    if (v == 0) continue;
    final at = board.topLeft + Offset(pos % n * cell, pos ~/ n * cell);
    final home = board.topLeft + Offset((v - 1) % n * cell, (v - 1) ~/ n * cell);
    final rect = RRect.fromRectAndRadius((at & Size(cell, cell)).deflate(pad), radius);
    canvas.save();
    canvas.clipRRect(rect);
    canvas.translate(at.dx - home.dx, at.dy - home.dy);
    _picture(canvas, board, picture);
    canvas.restore();
    canvas.drawRRect(
      rect,
      Paint()
        ..color = Color(v == hint ? Tokens.colorPosuvneHint : Tokens.colorPosuvneTileEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = v == hint ? pad * 2.5 : pad,
    );
    _number(canvas, rect.outerRect, '$v', cell);
  }
  if (dim) canvas.drawRect(board, Paint()..color = const Color(Tokens.colorUiScrim));
}

void _number(Canvas canvas, Rect tile, String text, double cell) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: const Color(Tokens.colorPosuvneNumber),
        fontSize: cell * 0.2,
        fontWeight: FontWeight.bold,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final box = Rect.fromLTWH(tile.left + cell * 0.05, tile.top + cell * 0.05, tp.width + cell * 0.08, tp.height);
  canvas.drawRRect(
    RRect.fromRectAndRadius(box, Radius.circular(cell * 0.05)),
    Paint()..color = const Color(Tokens.colorPosuvneNumberBack),
  );
  tp.paint(canvas, box.topLeft + Offset(cell * 0.04, 0));
}
