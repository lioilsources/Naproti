part of 'game.dart';

/// The table in flat coordinates: a track at each physical edge (B top, A bottom) and the tray in the middle.
/// Nothing turns: the d6 has pips (4.2); [projection] only tilts the table to the seat to move (4.8).
class _Court {
  _Court(this.size, {required this.projection});

  static const aspect = 0.8;

  /// Track height as a share of the table height.
  static const trackH = 0.09;

  final Size size;
  final TableProjection projection;

  double get trackPad => size.height * 0.04;

  /// The banked-score track of the physical seat [p], at its own edge.
  Rect track(Seat p) {
    final h = size.height * trackH;
    final top = p == Seat.b ? size.height * 0.05 : size.height * 0.95 - h;
    return Rect.fromLTWH(size.width * 0.06, top, size.width * 0.88, h);
  }

  Rect get tray {
    final side = math.min(size.width * 0.62, size.height * 0.5);
    return Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side);
  }

  double get die => tray.shortestSide * 0.5;
}

class _CourtPainter extends CustomPainter {
  _CourtPainter(this.g, this.c);

  final _PraseGameState g;
  final _Court c;

  @override
  void paint(Canvas canvas, Size size) {
    final v = g._shown;
    canvas.save();
    canvas.transform(c.projection.matrix);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03)),
      Paint()..color = const Color(Tokens.colorBoardLight),
    );
    for (final p in Seat.values) {
      _track(canvas, p, v);
    }
    _tray(canvas, v);
    canvas.restore();
  }

  void _track(Canvas canvas, Seat phys, PraseV2State v) {
    final seat = g.rulesOf(phys);
    final r = c.track(phys);
    final target = g._rules.config.target;
    final radius = Radius.circular(r.height * 0.3);
    canvas.drawRRect(RRect.fromRectAndRadius(r, radius), Paint()..color = const Color(Tokens.colorBoardDark));
    double x(int points) => r.left + r.width * math.min(points, target) / target;
    final banked = v.score(seat);
    final pending = v.turn == seat && !v.over ? v.turnScore : 0;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, radius));
    if (pending > 0) {
      final lit = g._hint?.seat == phys && g._hint!.action.isHold;
      canvas.drawRect(
        Rect.fromLTRB(x(banked), r.top, x(banked + pending), r.bottom),
        Paint()..color = Color(lit ? Tokens.colorBoardHighlight : Tokens.colorBoardSelected),
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(r.left, r.top, x(banked), r.bottom),
      Paint()..color = Color(seat == Seat.a ? Tokens.colorTeamA : Tokens.colorTeamB),
    );
    canvas.restore();
    // A notch every ten points, so the distance to the goal reads without numbers.
    final notch = Paint()
      ..color = const Color(Tokens.colorBoardGroove)
      ..strokeWidth = 1.5;
    for (var p = 10; p < target; p += 10) {
      canvas.drawLine(Offset(x(p), r.top + r.height * 0.25), Offset(x(p), r.bottom - r.height * 0.25), notch);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, radius),
      Paint()
        ..color = Color(v.turn == seat && !v.over ? Tokens.colorUiAccent : Tokens.colorBoardEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.height * 0.1,
    );
  }

  void _tray(Canvas canvas, PraseV2State v) {
    final t = c.tray;
    final rr = RRect.fromRectAndRadius(t, Radius.circular(t.width * 0.12));
    canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorDiceTray));
    final busted = g._rollT0 == null && v.bust && v.die == 1;
    final lit = g._hint?.action.isRoll == true;
    canvas.drawRRect(
      rr,
      Paint()
        ..color = Color(
          busted
              ? Tokens.colorBoardTakeable
              : lit
              ? Tokens.colorBoardHighlight
              : Tokens.colorDiceTrayEdge,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = t.width * 0.03,
    );
    final t0 = g._rollT0;
    final face = g._st.die;
    if (t0 == null && v.die == 0) return;
    final rollT = t0 == null ? 1.0 : (g._frame.value - t0) / (g._s.tuning.dice.rollMs / 1000);
    final f = t0 == null ? null : rollFrame(DieType.d6, face, rollT, seed: g._rolls);
    final at = t.center - Offset(0, (f?.lift ?? 0) * c.die * 0.5);
    g._dice.paint(canvas, at, c.die, DieType.d6, f?.face ?? v.die, angle: f?.angle ?? 0, sheet: g._d6);
  }

  @override
  bool shouldRepaint(_CourtPainter old) => true;
}

/// Roll (a die) or bank (a check mark) in the apron of the seat to move; [onTap] null = disabled.
class _ActButton extends StatelessWidget {
  const _ActButton({super.key, required this.label, required this.roll, required this.lit, required this.onTap});

  final String label;
  final bool roll, lit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: CustomPaint(painter: _ActGlyph(roll, lit), child: const SizedBox.expand()),
      ),
    ),
  );
}

class _ActGlyph extends CustomPainter {
  _ActGlyph(this.roll, this.lit);

  final bool roll, lit;
  static final _dice = DicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final o = size.center(Offset.zero);
    canvas.drawCircle(o, r, Paint()..color = Color(lit ? Tokens.colorUiAccent : Tokens.colorUiButtonStrong));
    if (roll) {
      _dice.paint(canvas, o, r * 1.1, DieType.d6, 6, angle: -0.2);
      return;
    }
    canvas.save();
    canvas.translate(o.dx - r * 0.6, o.dy - r * 0.6);
    GlyphPainter(Glyph.yes, const Color(Tokens.colorUiBackground)).paint(canvas, Size.square(r * 1.2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ActGlyph old) => old.roll != roll || old.lit != lit;
}
