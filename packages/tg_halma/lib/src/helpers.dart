import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';

/// The rules config of a game from the tuning (spec "Config"); [junior] picks the small board.
Map<String, Object?> halmaConfig(TuningGamesHalma g, {required bool junior}) => {
  'size': junior ? g.sizeJunior : g.size,
  'corner': junior ? g.cornerJunior : g.corner,
  'aiDepth': g.aiDepth,
  'aiErrorPct': g.aiErrorPct,
  'aiNodes': g.aiNodes,
  'fastPlies': junior ? g.fastPliesJunior : g.fastPlies,
  'maxPlies': g.maxPlies,
  'squatPlies': junior ? g.squatPliesJunior : g.squatPlies,
};

/// Touching pieces of one team: candidates for an idle chat (7.3).
List<(Object, Object)> neighbourPairs(HalmaState s) {
  final g = s.geo;
  return [
    for (final seat in Seat.values)
      for (final i in s.piecesOf(seat))
        for (final j in s.piecesOf(seat))
          if (i < j && (g.row(i) - g.row(j)).abs() <= 1 && (g.col(i) - g.col(j)).abs() <= 1) (i, j),
  ];
}

/// Where a piece moving along [path] is after [t] segments, and the 0–1 progress of the current hop.
(Offset, double) pathPoint(GridBoardView view, List<int> path, double t) {
  final tt = t.clamp(0.0, (path.length - 1).toDouble());
  final k = math.min(tt.floor(), path.length - 2);
  final u = tt - k;
  return (Offset.lerp(view.center(path[k]), view.center(path[k + 1]), u)!, u);
}

/// Tints both goal triangles in the colour of the team heading there (specs/games/halma.md "Naproti").
class HalmaGoalPainter extends CustomPainter {
  HalmaGoalPainter({required this.view, required this.geo});

  final GridBoardView view;
  final HalmaGeo geo;

  @override
  void paint(Canvas canvas, Size size) {
    final s = view.side;
    canvas.save();
    canvas.transform(view.projection.matrix);
    if (view.flip) {
      canvas.translate(s, s);
      canvas.rotate(math.pi);
    }
    final c = view.cell;
    for (final (seat, color) in [(Seat.a, Tokens.colorHalmaGoalA), (Seat.b, Tokens.colorHalmaGoalB)]) {
      final p = Paint()..color = Color(color);
      for (final q in geo.goal(seat)) {
        canvas.drawRect(Rect.fromCenter(center: view.center(q), width: c, height: c), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HalmaGoalPainter old) => true;
}
