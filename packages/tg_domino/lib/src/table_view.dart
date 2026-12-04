part of 'game.dart';

/// The table: felt, the snake of tiles, the open ends to choose from, the boneyard (spec "Naproti").
/// Drawn in seat A's rules frame, turned for the physical flip, in the seesaw projection.
class _TablePainter extends CustomPainter {
  _TablePainter(this.g, this.size);

  final _DominoGameState g;
  final Size size;

  @override
  void paint(Canvas canvas, Size _) {
    final st = g._st;
    final shown = g._roundShow;
    final line = shown?.line ?? st.line;
    final origin = shown?.origin ?? st.origin;
    final lay = LineLayout(size.width, g._g.lineCols, line, origin);
    // Pictures face the seat to move face to face; solo and loutky stay upright for seat A (4.2, 4.5).
    final viewer = g._s.mode == SeatMode.naproti ? (g._physToMove ?? g.phys(Seat.a)) : Seat.a;
    final angle = SeatTransform.angleFor(viewer) - (g.flip ? math.pi : 0);

    canvas.save();
    canvas.transform(g._projection(size).matrix);
    final felt = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.03));
    final feltArt = g._felt;
    if (feltArt != null) {
      paintTexture(canvas, feltArt, felt.outerRect, rrect: felt);
    } else {
      canvas.drawRRect(felt, Paint()..color = const Color(Tokens.colorVrhcabyFelt));
    }
    if (g.flip) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    _kings(canvas, lay.unit);
    _boneyard(canvas, (g._view(null)['boneyard'] as int), lay.unit);
    final popAt = _popIndex(line.length, origin);
    for (var i = 0; i < lay.slots.length; i++) {
      final s = lay.slots[i];
      var r = s.rect;
      if (i == popAt && shown == null) {
        final t = ((g._frame.value - g._pop!.t0) * 1000 / g._g.moveMs).clamp(0.0, 1.0);
        r = Rect.fromCenter(center: r.center, width: r.width * (1.25 - 0.25 * t), height: r.height * (1.25 - 0.25 * t));
      }
      g._painter.face(canvas, r, s.first, s.second, angle: angle);
    }
    if (shown == null) _ends(canvas, lay);
    canvas.restore();
  }

  /// The slot index of the tile played last ([LineLayout] lists the centre, the right arm, then the left arm).
  int? _popIndex(int length, int origin) {
    final pop = g._pop;
    if (pop == null || length == 0) return null;
    if (!pop.right && origin > 0) return length - 1;
    return length - origin - 1;
  }

  /// Rings on the ends the pending tile (or the hinted play) can go to.
  void _ends(Canvas canvas, LineLayout lay) {
    final st = g._st;
    final hint = g._hint?.action;
    final ends = <bool>{};
    if (g._pending != null) {
      for (final a in g._rules.legalActions(st, st.turn)) {
        if (a.op == DominoOp.play && a.tile == g._pending) ends.add(a.right);
      }
    } else if (hint != null && hint.op == DominoOp.play) {
      ends.add(hint.right);
    }
    if (st.line.isEmpty) return;
    final paint = Paint()..color = const Color(Tokens.colorDominoEnd);
    for (final right in ends) {
      canvas.drawCircle(right ? lay.rightEnd : lay.leftEnd, lay.unit * 0.9, paint);
    }
  }

  /// Who plays (world art only): each team's king picture in its seat's right corner (rules A = team 0 at the
  /// bottom), upright for that seat, in a ring of the team colour.
  void _kings(Canvas canvas, double unit) {
    final r = unit * 1.1;
    for (final (team, at, turn) in [
      (0, Offset(size.width - r * 1.4, size.height - r * 1.4), 0.0),
      (1, Offset(r * 1.4, r * 1.4), math.pi),
    ]) {
      final img = g._kings[team];
      if (img == null) continue;
      canvas.drawCircle(at, r * 1.12, Paint()..color = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(turn);
      paintRound(canvas, img, Offset.zero, r);
      canvas.restore();
    }
  }

  /// The boneyard as a small stack of backs in A's left corner (a point-mirrored copy would be a second pile).
  void _boneyard(Canvas canvas, int count, double unit) {
    final w = unit * 0.9, h = unit * 1.8;
    for (var i = 0; i < count; i++) {
      final r = Rect.fromLTWH(unit * 0.4 + i * unit * 0.12, size.height - h - unit * 0.4 - i * unit * 0.06, w, h);
      g._painter.back(canvas, r);
    }
  }

  @override
  bool shouldRepaint(_TablePainter old) => true;
}
