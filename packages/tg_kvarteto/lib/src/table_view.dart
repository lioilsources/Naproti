part of 'game.dart';

/// Card height / width (8 : 11, as `table.peek.card_aspect`).
const _tall = 1.375;

/// Table width / height: a tall table between the aprons, hand strips at both edges.
const kvartetoTableAspect = 0.62;

/// Where things lie on the table in the viewer's frame (the viewer's edge at the bottom), specs/games/kvarteto.md
/// Naproti: the other seat's quartets, the stock and the last ask, own quartets, the ask picker.
class KvartetoLayout {
  KvartetoLayout(this.size, this.groups) {
    final w = size.width, h = size.height;
    final cols = groups.length <= 1 ? 1 : 2;
    final rows = groups.isEmpty ? 1 : (groups.length + cols - 1) ~/ cols;
    _cols = cols;
    _rowH = (_pickerBottom - _pickerTop) * h / rows;
    final units = cols * 4.24 + (cols - 1) * 0.5;
    card = Size.fromHeight(math.min(w * 0.96 / units * _tall, _rowH * 0.88));
    card = Size(card.height / _tall, card.height);
    _left = (w - card.width * units) / 2;
  }

  static const _pickerTop = 0.53, _pickerBottom = 0.98;

  final Size size;

  /// Quartets in the picker, ascending.
  final List<int> groups;
  late Size card;
  late final int _cols;
  late final double _rowH, _left;

  Rect pickerCard(int group, int member) {
    final col = group % _cols, row = group ~/ _cols;
    final x = _left + col * 4.74 * card.width + member * 1.08 * card.width;
    final y = size.height * _pickerTop + row * _rowH + (_rowH - card.height) / 2;
    return Rect.fromLTWH(x, y, card.width, card.height);
  }

  /// The picker card at [p], or null.
  int? pickerAt(Offset p) {
    for (var g = 0; g < groups.length; g++) {
      for (var m = 0; m < 4; m++) {
        if (pickerCard(g, m).inflate(card.width * 0.04).contains(p)) return groups[g] * 4 + m;
      }
    }
    return null;
  }

  Rect get stock {
    final ch = size.height * 0.16;
    return Rect.fromLTWH(size.width * 0.08, size.height * 0.19, ch / _tall, ch);
  }

  Rect get ask {
    final ch = size.height * 0.17;
    return Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.27), width: ch / _tall, height: ch);
  }

  Rect get askMark {
    final a = ask, s = a.height * 0.45;
    return Rect.fromLTWH(a.right + s * 0.3, a.center.dy - s / 2, s, s);
  }

  /// Laid quartet [i] of [n] in the bottom row ([mine]) or the top row.
  Rect laid(int i, int n, {required bool mine}) {
    final bh = size.height * 0.1, bw = bh * 0.8, step = bw * 1.35;
    final x = size.width / 2 - (n * step - (step - bw)) / 2 + i * step;
    return Rect.fromLTWH(x, size.height * (mine ? 0.39 : 0.05), bw, bh);
  }
}

class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.layout, this.projection, this.turned, this.bottomSeat);

  final _KvartetoGameState g;
  final KvartetoLayout layout;
  final TableProjection projection;

  /// The frame is turned 180° for the top seat.
  final bool turned;

  /// Rules seat whose quartets lie in the bottom row.
  final Seat bottomSeat;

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
    if (turned) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    // Stock: a pile as thick as it is high.
    final pile = math.min(st.stock.length, 12);
    for (var i = 0; i < pile; i++) {
      g._tiles.back(canvas, layout.stock.shift(Offset(i * 0.8, -i * 1.2)));
    }
    for (final (seat, mine) in [(bottomSeat, true), (bottomSeat.other, false)]) {
      final laid = st.laidOf(seat);
      for (var i = 0; i < laid.length; i++) {
        g._cards.badge(canvas, layout.laid(i, laid.length, mine: mine), laid[i]);
      }
    }
    final ask = g._ask;
    if (ask != null) {
      g._cards.face(canvas, layout.ask, ask.card);
      final mark = layout.askMark;
      canvas.save();
      canvas.translate(mark.left, mark.top);
      GlyphPainter(
        ask.got ? Glyph.yes : Glyph.no,
        Color(ask.got ? Tokens.colorUiAccent : Tokens.colorBoardTakeable),
      ).paint(canvas, mark.size);
      canvas.restore();
    }
    for (var gi = 0; gi < layout.groups.length; gi++) {
      for (var m = 0; m < 4; m++) {
        final r = layout.pickerCard(gi, m);
        final card = layout.groups[gi] * 4 + m;
        g._cards.face(canvas, r, card);
        final glow = g._glow(card);
        if (glow > 0) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r.inflate(r.width * 0.05), Radius.circular(r.width * 0.14)),
            Paint()
              ..color = const Color(Tokens.colorBoardHighlight).withValues(alpha: glow)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.width * 0.07,
          );
        }
        if (g._hint?.card == card) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(r.inflate(r.width * 0.08), Radius.circular(r.width * 0.15)),
            Paint()
              ..color = const Color(Tokens.colorBoardSelected)
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.width * 0.08,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
