part of 'game.dart';

/// The court in mover-facing coordinates: the score board at the far side, the kept dice in the middle, the tray at
/// the mover's side. [angle] turns it about the centre to the seat to move (4.2), [projection] tilts it (4.8).
class _Court {
  _Court(this.size, {required this.projection, required this.angle, required this.trayShare});

  final Size size;
  final TableProjection projection;
  final double angle;
  final double trayShare;

  Rect get board => Rect.fromLTWH(size.width * 0.04, size.height * 0.03, size.width * 0.92, size.height * 0.36);
  Rect get keptRow => Rect.fromLTWH(
    size.width * 0.04,
    size.height * 0.42,
    size.width * 0.92,
    size.height * (1 - trayShare - 0.45),
  );
  Rect get tray => Rect.fromLTWH(
    size.width * 0.04,
    size.height * (1 - trayShare),
    size.width * 0.92,
    size.height * (trayShare - 0.03),
  );

  double get die => math.min(tray.width / 7.4, tray.height * 0.62);
  Offset dieAt(int i, int n) => Offset(tray.center.dx + (i - (n - 1) / 2) * die * 1.18, tray.center.dy);
  double get keptDie => math.min(keptRow.height * 0.5, keptRow.width / 9);
  Offset keptAt(int i) => Offset(keptRow.left + keptDie * (0.8 + i * 1.15), keptRow.center.dy);

  /// Table-local point → court point (undoing the tilt and the turn).
  Offset court(Offset local) {
    final p = projection.toBoard(local) - size.center(Offset.zero);
    final c = math.cos(-angle), s = math.sin(-angle);
    return size.center(Offset.zero) + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  /// The die of an [n]-dice roll under [local], skipping the kept ones in [out].
  int? hit(Offset local, int n, Set<int> out) {
    final p = court(local);
    for (var i = 0; i < n; i++) {
      if (!out.contains(i) && (p - dieAt(i, n)).distance <= die * 0.6) return i;
    }
    return null;
  }
}

class _CourtPainter extends CustomPainter {
  _CourtPainter(this.g, this.c);

  final _DesetitisicGameState g;
  final _Court c;

  @override
  void paint(Canvas canvas, Size size) {
    final st = g._st;
    canvas.save();
    canvas.transform(c.projection.matrix);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(c.angle);
    canvas.translate(-size.width / 2, -size.height / 2);
    _board(canvas, st);
    _keptRow(canvas, st);
    _tray(canvas, st);
    canvas.restore();
  }

  void _text(Canvas canvas, String s, Offset at, double fs, int color, {bool bold = false, double align = 0}) {
    final tp = g._label(s, fs, color, bold: bold)..layout(maxWidth: c.board.width);
    tp.paint(canvas, Offset(at.dx - tp.width * align, at.dy - tp.height / 2));
  }

  /// Both banked scores (the mover on top) with a bar towards the target, the target and the round.
  void _board(Canvas canvas, DesetitisicV2State st) {
    final r = c.board;
    final cfg = g._rules.config;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.08)),
      Paint()..color = const Color(Tokens.colorDiceSheet),
    );
    final rowH = r.height / 3;
    final fs = rowH * 0.32;
    final round = math.min(st.round, cfg.maxRounds);
    _text(
      canvas,
      tr(g._loc, MessageKey.desetitisicTarget, {'n': cfg.target}),
      Offset(r.left + r.width * 0.05, r.top + rowH * 0.5),
      fs,
      Tokens.colorDiceSheetInk,
      bold: true,
    );
    _text(
      canvas,
      tr(g._loc, MessageKey.desetitisicRound, {'n': round, 'm': cfg.maxRounds}),
      Offset(r.right - r.width * 0.05, r.top + rowH * 0.5),
      fs,
      Tokens.colorDiceSheetMuted,
      align: 1,
    );
    final mover = st.turn;
    for (final (i, seat) in [(1, mover), (2, mover.other)]) {
      final y = r.top + rowH * (i + 0.5);
      final team = seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB;
      final dot = Offset(r.left + r.width * 0.08, y);
      canvas.drawCircle(dot, rowH * 0.22, Paint()..color = Color(team));
      canvas.drawCircle(
        dot,
        rowH * 0.22,
        Paint()
          ..color = const Color(Tokens.colorDiceSheetLine)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final bar = Rect.fromLTWH(r.left + r.width * 0.16, y - rowH * 0.12, r.width * 0.5, rowH * 0.24);
      final rr = RRect.fromRectAndRadius(bar, Radius.circular(bar.height / 2));
      canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorDiceSheetLine));
      final banked = st.score(seat);
      final pending = seat == mover ? st.turnScore : 0;
      final f = (banked / cfg.target).clamp(0.0, 1.0), f2 = ((banked + pending) / cfg.target).clamp(0.0, 1.0);
      canvas.save();
      canvas.clipRRect(rr);
      canvas.drawRect(
        Rect.fromLTWH(bar.left, bar.top, bar.width * f2, bar.height),
        Paint()..color = const Color(Tokens.colorDiceHeld),
      );
      canvas.drawRect(
        Rect.fromLTWH(bar.left, bar.top, bar.width * f, bar.height),
        Paint()..color = const Color(Tokens.colorDiceSheetPreview),
      );
      canvas.restore();
      _text(
        canvas,
        '$banked',
        Offset(r.right - r.width * 0.05, y),
        rowH * (seat == mover ? 0.5 : 0.4),
        seat == mover ? Tokens.colorDiceSheetInk : Tokens.colorDiceSheetMuted,
        bold: true,
        align: 1,
      );
    }
  }

  /// Dice kept in this turn and the turn's points (with the pending pick).
  void _keptRow(Canvas canvas, DesetitisicV2State st) {
    final r = c.keptRow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.2)),
      Paint()..color = const Color(Tokens.colorDesetitisicKept),
    );
    for (var i = 0; i < g._kept.length; i++) {
      g._dice.paint(canvas, c.keptAt(i), c.keptDie, DieType.d6, g._kept[i], sheet: g._d6);
    }
    final sel = g._selValue;
    final bad = g._sel.isNotEmpty && sel == null;
    final points = st.turnScore + (sel ?? 0);
    _text(
      canvas,
      tr(g._loc, MessageKey.desetitisicTurn, {'n': points}),
      Offset(r.right - r.width * 0.03, r.top + r.height * 0.82),
      r.height * 0.16,
      bad ? Tokens.colorDesetitisicBust : (sel != null ? Tokens.colorDiceSheetPreview : Tokens.colorDiceSheetInk),
      bold: true,
      align: 1,
    );
  }

  void _tray(Canvas canvas, DesetitisicV2State st) {
    final t = c.tray;
    final roll = g._roll;
    final rollT = roll == null ? 1.0 : (g._frame.value - roll.t0) / (g._s.tuning.dice.rollMs / 1000);
    final bust = roll != null && roll.bust && rollT >= 1;
    final rr = RRect.fromRectAndRadius(t, Radius.circular(t.height * 0.2));
    canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorDiceTray));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = Color(bust ? Tokens.colorDesetitisicBust : Tokens.colorDiceTrayEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = t.height * (bust ? 0.07 : 0.04),
    );
    final values = g._tray;
    final hint = g._hint?.action.isKeep == true ? g._hint!.action.dice : const <int>[];
    for (var i = 0; i < values.length; i++) {
      if (roll == null && g._out.contains(i)) continue;
      final f = roll != null ? rollFrame(DieType.d6, values[i], rollT, seed: i + st.round * 7 + st.dice) : null;
      final at = c.dieAt(i, values.length) - Offset(0, (f?.lift ?? 0) * c.die * 0.5);
      g._dice.paint(
        canvas,
        at,
        c.die,
        DieType.d6,
        f?.face ?? values[i],
        angle: f?.angle ?? 0,
        held: roll == null && (g._sel.contains(i) || hint.contains(i)),
        sheet: g._d6,
      );
    }
  }

  @override
  bool shouldRepaint(_CourtPainter old) => true;
}

/// Roll and bank side by side when the apron's hand slot is wide enough, else stacked (narrow phones).
class _ActButtons extends StatelessWidget {
  const _ActButtons({required this.size, required this.roll, required this.bank});

  final double size;
  final Widget Function(double size) roll, bank;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = Tokens.spaceSm;
      if (c.maxWidth >= 2 * size + gap) {
        return Row(mainAxisSize: MainAxisSize.min, children: [roll(size), const SizedBox(width: gap), bank(size)]);
      }
      final s = math.min(size, math.min(c.maxWidth, (c.maxHeight - gap) / 2));
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [roll(s), const SizedBox(height: gap), bank(s)],
      );
    },
  );
}

/// The roll button in the apron of the seat to move.
class _RollButton extends StatelessWidget {
  const _RollButton({required this.size, required this.onTap, required this.label});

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
        child: SizedBox.square(dimension: size, child: CustomPaint(painter: _RollGlyph())),
      ),
    ),
  );
}

class _RollGlyph extends CustomPainter {
  static final _dice = DicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide * 0.5;
    _dice.paint(canvas, Offset(size.width * 0.38, size.height * 0.4), s, DieType.d6, 5, angle: -0.25);
    _dice.paint(canvas, Offset(size.width * 0.64, size.height * 0.62), s, DieType.d6, 1, angle: 0.2);
  }

  @override
  bool shouldRepaint(_RollGlyph old) => false;
}
