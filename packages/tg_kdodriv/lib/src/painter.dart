import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'animals.dart';
import 'field.dart';
import 'rules.dart';

/// What the painter needs of one physical half.
class KdodrivHalf {
  const KdodrivHalf({required this.phys, required this.seat, this.hint, this.held = false});

  final Seat phys;

  /// The rules seat of the owner.
  final Seat seat;

  /// A lit hint: the pick to show.
  final int? hint;

  /// The challenge is still held back from this half (fair play): it looks like `ready`.
  final bool held;
}

/// Both halves of the table, each with its owner's copy of the challenge (spec "Naproti").
class KdodrivPainter extends CustomPainter {
  KdodrivPainter({
    required this.field,
    required this.state,
    required this.halves,
    required this.figures,
    required this.timeS,
    required this.phaseS,
  });

  final KdodrivField field;
  final KdodrivState state;
  final List<KdodrivHalf> halves;
  final FigurePainter figures;

  /// Seconds of the game clock, and since the phase of the round began (clips).
  final double timeS, phaseS;

  static final _fill = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = const Color(Tokens.colorKdodrivGround));
    for (final h in halves) {
      canvas.save();
      field.applyTo(canvas, h.phys);
      _paintHalf(canvas, h);
      canvas.restore();
    }
    canvas.drawRect(
      Rect.fromCenter(center: size.center(Offset.zero), width: size.width, height: size.height * 0.012),
      _fill..color = const Color(Tokens.colorKdodrivDivider),
    );
  }

  /// Ring colour of [pick] in the half of [h]: the right one after the round, a wrong own pick, a hint.
  int? _ring(KdodrivHalf h, int pick) {
    final s = state;
    if (s.done && s.outcome != 'early' && pick == s.answer) return Tokens.colorKdodrivRight;
    if (s.done && s.lastSeat == h.seat && s.outcome != 'win' && pick == s.lastPick) return Tokens.colorKdodrivWrong;
    if (s.go && !h.held && h.hint == pick) return Tokens.colorKdodrivHint;
    return null;
  }

  void _paintHalf(Canvas canvas, KdodrivHalf h) {
    final s = state, f = field;
    final ready = s.ready || h.held;
    canvas.drawRect(f.half, _fill..color = const Color(Tokens.colorKdodrivGroundAlt));
    if (s.done && s.lastSeat == h.seat && s.outcome == 'early') {
      canvas.drawRect(
        f.half.deflate(f.hh * 0.015),
        Paint()
          ..color = const Color(Tokens.colorKdodrivWrong)
          ..style = PaintingStyle.stroke
          ..strokeWidth = f.hh * 0.03,
      );
    }
    switch (s.kind) {
      case 0:
        _paintWake(canvas, h);
      case 1:
        if (ready) {
          paintCover(canvas, f.targetBox);
        } else {
          paintTile(canvas, f.targetBox, fill: Tokens.colorKdodrivFrame);
          paintAnimal(canvas, s.target, f.targetBox.center, f.targetBox.shortestSide * 0.42);
        }
        for (var i = 0; i < s.grid.length; i++) {
          final r = f.cellRect(i, s.grid.length);
          if (ready) {
            paintCover(canvas, r);
            continue;
          }
          paintTile(canvas, r, fill: Tokens.colorKdodrivFrame, ring: _ring(h, i));
          paintAnimal(canvas, s.grid[i], r.center, r.shortestSide * 0.4);
        }
      default:
        canvas.drawRRect(
          RRect.fromRectAndRadius(f.tray, Radius.circular(f.tray.shortestSide * 0.12)),
          _fill..color = const Color(Tokens.colorKdodrivTray),
        );
        if (!ready) {
          for (final m in kdodrivMarbles(s.look, s.count, KdodrivField.marbleCols, KdodrivField.marbleRows)) {
            final g = f.marble(m);
            paintMarble(canvas, g.at, g.r);
          }
        }
        for (var i = 0; i < s.options.length; i++) {
          paintNumber(canvas, f.buttonRect(i, s.options.length), s.options[i], ring: _ring(h, i));
        }
    }
  }

  void _paintWake(Canvas canvas, KdodrivHalf h) {
    final s = state;
    final won = s.done && s.outcome == 'win' && s.lastSeat == h.seat;
    final ready = s.ready || h.held;
    final figure = FigureInstance(
      team: 0,
      role: Role.pawn,
      feet: field.figureFeet,
      clip: ready ? 'sleep' : (s.go ? 'hop' : (won ? 'cheer' : 'wave')),
      clipT: ready ? timeS : phaseS,
      bubble: ready ? 'sleep' : (won ? 'star' : ''),
      bubbleT: phaseS,
    );
    if (won) {
      canvas.drawCircle(
        field.figureCentre,
        field.figureReach * 0.8,
        Paint()
          ..color = const Color(Tokens.colorKdodrivRight)
          ..style = PaintingStyle.stroke
          ..strokeWidth = field.hh * 0.025,
      );
    }
    figures.paint(canvas, [figure], timeS: timeS, heightDp: field.figureHeight);
  }

  @override
  bool shouldRepaint(KdodrivPainter old) => true;
}
