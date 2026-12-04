part of 'game.dart';

/// The court in mover-facing coordinates: the sheet at the far side, the tray at the mover's side.
/// [angle] turns it about the centre to the seat to move (4.2), [projection] tilts it (4.8).
class _Court {
  _Court(this.size, {required this.projection, required this.angle, required this.trayShare});

  final Size size;
  final TableProjection projection;
  final double angle;
  final double trayShare;

  static const rows = 16; // header, 13 categories, bonus, total

  Rect get sheet =>
      Rect.fromLTWH(size.width * 0.04, size.height * 0.02, size.width * 0.92, size.height * (0.96 - trayShare));
  Rect get tray => Rect.fromLTWH(
    size.width * 0.04,
    size.height * (1 - trayShare),
    size.width * 0.92,
    size.height * (trayShare - 0.02),
  );
  double get rowH => sheet.height / rows;
  Rect row(int i) => Rect.fromLTWH(sheet.left, sheet.top + i * rowH, sheet.width, rowH);
  double get die => math.min(tray.width / 6.2, tray.height * 0.62);
  Offset dieAt(int i) => Offset(tray.left + tray.width * (i + 0.5) / 5, tray.center.dy);

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final p = projection.toBoard(local) - size.center(Offset.zero);
    final c = math.cos(-angle), s = math.sin(-angle);
    return size.center(Offset.zero) + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  ({int die, int cat})? hit(Offset local) {
    final p = court(local);
    for (var i = 0; i < 5; i++) {
      if ((p - dieAt(i)).distance <= die * 0.75) return (die: i, cat: -1);
    }
    if (sheet.contains(p)) {
      final r = ((p.dy - sheet.top) / rowH).floor();
      if (r >= 1 && r <= kostkyCats) return (die: -1, cat: r - 1);
    }
    return null;
  }
}

class _CourtPainter extends CustomPainter {
  _CourtPainter(this.g, this.c);

  final _KostkyGameState g;
  final _Court c;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    final now = g._frame.value;
    canvas.save();
    canvas.transform(c.projection.matrix);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(c.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    _sheet(canvas, st);
    // tray
    canvas.drawRRect(
      RRect.fromRectAndRadius(c.tray, Radius.circular(c.tray.height * 0.2)),
      Paint()..color = const Color(Tokens.colorDiceTray),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(c.tray, Radius.circular(c.tray.height * 0.2)),
      Paint()
        ..color = const Color(Tokens.colorDiceTrayEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = c.tray.height * 0.04,
    );
    if (st.dice.isNotEmpty) {
      final roll = g._roll;
      final rollT = roll == null ? 1.0 : (now - roll.t0) / (g._s.tuning.dice.rollMs / 1000);
      final hintKeep = g._hint?.action.isRoll == true ? g._hint!.action.keep : null;
      for (var i = 0; i < 5; i++) {
        final rolling = roll != null && roll.rolled.contains(i);
        final f = rolling ? rollFrame(DieType.d6, st.dice[i], rollT, seed: i + st.round * 5) : null;
        final at = c.dieAt(i) - Offset(0, (f?.lift ?? 0) * c.die * 0.5);
        final held = (g._held[i] && st.rolls < g._maxRolls && roll == null) || (hintKeep?.contains(i) ?? false);
        g._dice.paint(
          canvas,
          at,
          c.die,
          DieType.d6,
          f?.face ?? st.dice[i],
          angle: f?.angle ?? 0,
          held: held,
          sheet: g._d6,
        );
      }
    }
    canvas.restore();
  }

  void _sheet(Canvas canvas, KostkyV2State st) {
    final mover = st.turn;
    final cfg = g._rules.config;
    final mine = st.table(mover), theirs = st.table(mover.other);
    final r = c.sheet;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(c.rowH * 0.4));
    canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorDiceSheet));
    final line = Paint()
      ..color = const Color(Tokens.colorDiceSheetLine)
      ..strokeWidth = 1;
    final nameW = r.width * 0.56, colW = r.width * 0.22;
    final fs = c.rowH * 0.55;
    void text(String s, Rect cell, int color, {bool bold = false, bool right = false}) {
      final tp = g._label(s, fs, color, bold: bold)..layout(maxWidth: cell.width - 6);
      final x = right ? cell.right - tp.width - 4 : cell.left + 4;
      tp.paint(canvas, Offset(x, cell.center.dy - tp.height / 2));
    }

    final hintCat = g._hint?.action.isScore == true ? g._hint!.action.cat : -1;
    for (var i = 0; i < _Court.rows; i++) {
      final row = c.row(i);
      final name = Rect.fromLTWH(row.left, row.top, nameW, row.height);
      final a = Rect.fromLTWH(row.left + nameW, row.top, colW, row.height);
      final b = Rect.fromLTWH(row.left + nameW + colW, row.top, colW, row.height);
      if (i > 0) canvas.drawLine(row.topLeft, row.topRight, line);
      if (i == 0) {
        // Column heads: the team colour of the seat to move (left) and of the other seat.
        for (final (cell, seat) in [(a, mover), (b, mover.other)]) {
          final color = seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
          canvas.drawCircle(cell.center, row.height * 0.35, Paint()..color = Color(color));
        }
        continue;
      }
      if (i <= kostkyCats) {
        final cat = i - 1;
        if (cat == hintCat) {
          canvas.drawRect(row, Paint()..color = const Color(Tokens.colorBoardSelected));
        }
        text(tr(g._loc, MessageKey.values.byName('kostkyCat$cat')), name, Tokens.colorDiceSheetInk);
        if (mine[cat] >= 0) {
          text('${mine[cat]}', a, Tokens.colorDiceSheetInk, bold: true, right: true);
        } else if (st.rolls > 0 && st.dice.isNotEmpty && g._roll == null) {
          text('${catValue(cat, st.dice)}', a, Tokens.colorDiceSheetPreview, right: true);
        }
        if (theirs[cat] >= 0) text('${theirs[cat]}', b, Tokens.colorDiceSheetMuted, right: true);
      } else if (i == kostkyCats + 1) {
        text(tr(g._loc, MessageKey.kostkyBonus), name, Tokens.colorDiceSheetInk);
        for (final (cell, t, color) in [(a, mine, Tokens.colorDiceSheetInk), (b, theirs, Tokens.colorDiceSheetMuted)]) {
          final up = upperSum(t);
          text(up >= cfg.bonusAt ? '${cfg.bonus}' : '$up/${cfg.bonusAt}', cell, color, right: true);
        }
      } else {
        text(tr(g._loc, MessageKey.kostkyTotal), name, Tokens.colorDiceSheetInk, bold: true);
        text('${tableTotal(mine, cfg)}', a, Tokens.colorDiceSheetInk, bold: true, right: true);
        text('${tableTotal(theirs, cfg)}', b, Tokens.colorDiceSheetMuted, bold: true, right: true);
      }
    }
  }

  @override
  bool shouldRepaint(_CourtPainter old) => true;
}

/// The roll button in the apron of the seat to move: a die and the rolls left.
class _RollButton extends StatelessWidget {
  const _RollButton({required this.left, required this.size, required this.onTap, required this.label});

  final int left;
  final double size;
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: SizedBox(
          width: size * 1.3,
          height: size,
          child: CustomPaint(painter: _RollGlyph(left)),
        ),
      ),
    ),
  );
}

class _RollGlyph extends CustomPainter {
  _RollGlyph(this.left);

  final int left;
  static final _dice = DicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height * 0.7;
    _dice.paint(canvas, Offset(size.width * 0.42, size.height / 2), s, DieType.d6, math.max(1, left), angle: -0.2);
    for (var i = 0; i < left; i++) {
      canvas.drawCircle(
        Offset(size.width * 0.92, size.height * (0.25 + i * 0.25)),
        size.height * 0.07,
        Paint()..color = const Color(Tokens.colorUiAccent),
      );
    }
  }

  @override
  bool shouldRepaint(_RollGlyph old) => old.left != left;
}
