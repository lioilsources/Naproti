import 'package:mg_physics/mg_physics.dart' show isqrt;
import 'package:shared_gen/shared_gen.dart';

/// The rules config of specs/games/plechovky.md v1 ("Config"). Lengths in u, the thrower's edge at y = 0.
/// Pure Dart: no Flutter here.
class PlechovkyConfig {
  PlechovkyConfig({
    required this.fieldW,
    required this.fieldH,
    required this.throwY,
    required this.laneX,
    required this.shelf,
    required this.canX,
    required this.canY,
    required this.canR,
    required this.ballR,
    required this.ballM,
    required this.canM,
    required this.eBody,
    required this.maxSpeed,
    required this.ballDec,
    required this.canDec,
    required this.topple,
    required this.maxSteps,
    required this.maxAngle,
    required this.balls,
    required this.rounds,
    required this.clearBonus,
    required this.starPoints,
    required this.aiTries,
    required this.aiAngleScatter,
    required this.aiXScatter,
    required this.aiPower,
    required this.aiPowerScatter,
    required this.sampleX,
    required this.sampleAngles,
    required this.samplePowers,
  });

  factory PlechovkyConfig.fromTuning(TuningGamesPlechovky g) => PlechovkyConfig.fromJson({
    'fieldW': g.fieldW,
    'fieldH': g.fieldH,
    'throwY': g.throwY,
    'laneX': g.laneX,
    'shelf': g.shelf,
    'canX': g.canX,
    'canY': g.canY,
    'canR': g.canR,
    'ballR': g.ballR,
    'ballM': g.ballM,
    'canM': g.canM,
    'eBody': g.eBody,
    'maxSpeed': g.maxSpeed,
    'ballDec': g.ballDec,
    'canDec': g.canDec,
    'topple': g.topple,
    'maxSteps': g.maxSteps,
    'maxAngle': g.maxAngle,
    'balls': g.balls,
    'rounds': g.rounds,
    'clearBonus': g.clearBonus,
    'starPoints': g.starPoints,
    'aiTries': g.aiTries,
    'aiAngleScatter': g.aiAngleScatter,
    'aiXScatter': g.aiXScatter,
    'aiPower': g.aiPower,
    'aiPowerScatter': g.aiPowerScatter,
    'sampleX': g.sampleX,
    'sampleAngles': g.sampleAngles,
    'samplePowers': g.samplePowers,
  });

  factory PlechovkyConfig.fromJson(Map<String, Object?> j) {
    int i(String k) => j[k] as int;
    List<int> l(String k) => List.unmodifiable((j[k] as List).cast<int>());
    return PlechovkyConfig(
      fieldW: i('fieldW'),
      fieldH: i('fieldH'),
      throwY: i('throwY'),
      laneX: l('laneX'),
      shelf: l('shelf'),
      canX: i('canX'),
      canY: i('canY'),
      canR: i('canR'),
      ballR: i('ballR'),
      ballM: i('ballM'),
      canM: i('canM'),
      eBody: i('eBody'),
      maxSpeed: i('maxSpeed'),
      ballDec: i('ballDec'),
      canDec: i('canDec'),
      topple: i('topple'),
      maxSteps: i('maxSteps'),
      maxAngle: i('maxAngle'),
      balls: i('balls'),
      rounds: i('rounds'),
      clearBonus: l('clearBonus'),
      starPoints: l('starPoints'),
      aiTries: l('aiTries'),
      aiAngleScatter: l('aiAngleScatter'),
      aiXScatter: l('aiXScatter'),
      aiPower: l('aiPower'),
      aiPowerScatter: l('aiPowerScatter'),
      sampleX: l('sampleX'),
      sampleAngles: l('sampleAngles'),
      samplePowers: l('samplePowers'),
    );
  }

  final int fieldW, fieldH, throwY, canX, canY, canR, ballR, ballM, canM, eBody;
  final int maxSpeed, ballDec, canDec, topple, maxSteps, maxAngle, balls, rounds;

  /// `[x0, x1]` of the release line; `[x0, y0, x1, y1]` of the shelf.
  final List<int> laneX, shelf;
  final List<int> clearBonus, starPoints;
  final List<int> aiTries, aiAngleScatter, aiXScatter, aiPower, aiPowerScatter;
  final List<int> sampleX, sampleAngles, samplePowers;

  /// Distance between the rows of the pyramid: the rows touch without overlapping (`isqrt(3 r²) + 1`).
  int get rowDy => isqrt(3 * canR * canR) + 1;

  /// The six cans' places: base row 0, 1, 2 (left to right), middle 3, 4, top 5.
  List<({int x, int y})> get homes {
    final r = canR, d = rowDy;
    return [
      (x: canX - 2 * r, y: canY),
      (x: canX, y: canY),
      (x: canX + 2 * r, y: canY),
      (x: canX - r, y: canY + d),
      (x: canX + r, y: canY + d),
      (x: canX, y: canY + 2 * d),
    ];
  }
}

/// Row of can [i]: 0 base, 1 middle, 2 top.
int canRow(int i) => i < 3 ? 0 : (i < 5 ? 1 : 2);

/// The two cans each upper can stands on.
const canSupports = <int, List<int>>{
  3: [0, 1],
  4: [1, 2],
  5: [3, 4],
};
