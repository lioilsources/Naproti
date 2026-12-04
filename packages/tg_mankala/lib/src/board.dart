part of 'game.dart';

/// Where pits and stores lie, in flat table coordinates (before the tilt). Eight columns: B's store, six pits,
/// A's store; A's pits along the bottom edge, B's along the top. [flip] turns everything by 180° through
/// [SeatTransform] when rules seat A sits at the top.
class _Board {
  _Board(this.size, {required this.flip, required this.projection});

  final Size size;
  final bool flip;
  final TableProjection projection;

  double get colW => size.width / 8;
  double get pitR => math.min(colW * 0.43, size.height * 0.19);
  double get stoneR => pitR * 0.27;
  Rect get storeBox => Rect.fromCenter(center: Offset.zero, width: colW * 0.82, height: size.height * 0.78);

  /// Centre of [cell] (seat A coordinates of the rules) on the flat table.
  Offset center(int cell) {
    final Offset p;
    if (cell == storeA) {
      p = Offset(colW * 7.5, size.height / 2);
    } else if (cell == storeB) {
      p = Offset(colW * 0.5, size.height / 2);
    } else if (cell < storeA) {
      p = Offset(colW * (cell + 1.5), size.height * 0.74);
    } else {
      p = Offset(colW * (13 - cell + 0.5), size.height * 0.26);
    }
    return flip ? SeatTransform(size).map(p, Seat.b) : p;
  }

  /// Where the [k]-th stone of [cell] lies: a golden-angle spiral in a pit, rows from the middle in a store.
  Offset stone(int cell, int k) {
    final c = center(cell);
    if (cell == storeA || cell == storeB) {
      final cols = math.max(1, (storeBox.width / (stoneR * 2.1)).floor());
      final rows = math.max(1, ((storeBox.height - stoneR) / (stoneR * 1.7)).floor());
      final layer = k ~/ (cols * rows);
      final row = (k ~/ cols) % rows, col = k % cols;
      final dy = ((row + 1) ~/ 2) * (row.isOdd ? -1 : 1) * stoneR * 1.7 + layer * stoneR * 0.6;
      final dx = (col - (cols - 1) / 2) * stoneR * 2.05 + layer * stoneR * 0.5;
      return c + Offset(dx, dy);
    }
    final rho = math.min(math.sqrt(k.toDouble()) * stoneR * 1.15, pitR - stoneR);
    final a = k * 2.39996 + cell;
    return c + Offset(math.cos(a) * rho, math.sin(a) * rho);
  }

  /// The pit among [pits] under a table-local (screen) point, or −1.
  int hit(Offset local, Iterable<int> pits) {
    final p = projection.toBoard(local);
    var best = -1;
    var bestD = pitR * 1.25;
    for (final i in pits) {
      final d = (center(i) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.g, this.board);

  final _MankalaGameState g;
  final _Board board;

  static const _stones = [
    Tokens.colorMankalaStone1,
    Tokens.colorMankalaStone2,
    Tokens.colorMankalaStone3,
    Tokens.colorMankalaStone4,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.transform(board.projection.matrix);
    final table = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height * 0.12));
    canvas.drawRRect(table, Paint()..color = const Color(Tokens.colorBoardLight));
    canvas.drawRRect(
      table,
      Paint()
        ..color = const Color(Tokens.colorBoardEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.height * 0.02,
    );
    final frame = g._frameView();
    for (var cell = 0; cell < mankalaCells; cell++) {
      _cell(canvas, cell);
    }
    for (var cell = 0; cell < mankalaCells; cell++) {
      for (var k = 0; k < frame.counts[cell]; k++) {
        _stone(canvas, board.stone(cell, k), cell * 3 + k);
      }
    }
    for (final f in frame.flying) {
      final hop = math.sin(f.t * math.pi) * board.pitR * 0.5;
      for (var k = 0; k < f.count; k++) {
        final from = board.stone(f.from, k), to = board.stone(f.to, f.toBase + k);
        _stone(canvas, Offset.lerp(from, to, f.t)! - Offset(0, hop), f.to * 3 + f.toBase + k, lift: 1 + f.t * 0.2);
      }
    }
    canvas.restore();
  }

  void _cell(Canvas canvas, int cell) {
    final c = board.center(cell);
    final store = cell == storeA || cell == storeB;
    final shape = store
        ? RRect.fromRectAndRadius(board.storeBox.shift(c), Radius.circular(board.storeBox.width / 2))
        : RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: board.pitR), Radius.circular(board.pitR));
    canvas.drawRRect(shape, Paint()..color = Color(store ? Tokens.colorMankalaStore : Tokens.colorMankalaPit));
    final glow = g._glow(cell);
    if (glow != null) {
      canvas.drawRRect(shape.inflate(board.pitR * 0.08), Paint()..color = Color(glow));
      canvas.drawRRect(shape.deflate(board.pitR * 0.06), Paint()..color = const Color(Tokens.colorMankalaPit));
    }
    final owner = ownerOf(cell) ?? (cell == storeA ? Seat.a : Seat.b);
    canvas.drawRRect(
      shape,
      Paint()
        ..color = Color(owner == Seat.a ? Tokens.colorTeamADark : Tokens.colorTeamBDark)
        ..style = PaintingStyle.stroke
        ..strokeWidth = board.pitR * 0.08,
    );
  }

  void _stone(Canvas canvas, Offset c, int colour, {double lift = 1}) {
    final r = board.stoneR * lift;
    final img = g._stoneImage;
    canvas.drawCircle(c + Offset(r * 0.2, r * 0.25), r, Paint()..color = const Color(Tokens.colorFigureShadow));
    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      canvas.drawImageRect(
        img,
        src,
        Rect.fromCircle(center: c, radius: r),
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }
    canvas.drawCircle(c, r, Paint()..color = Color(_stones[colour % _stones.length]));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(Tokens.colorMankalaStoneEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.15,
    );
    canvas.drawCircle(c - Offset(r * 0.35, r * 0.35), r * 0.28, Paint()..color = const Color(Tokens.colorMankalaShine));
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
