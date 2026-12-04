import 'package:shared_gen/shared_gen.dart';

/// The rules config the table plays with, from `games.soupana` in tuning.yaml (spec "Config").
Map<String, Object?> soupanaConfigJson(TuningGamesSoupana g) => {
  'rounds': g.rounds,
  'stones': g.stones,
  'extraEnds': g.extraEnds,
  'fieldW': g.fieldW,
  'fieldH': g.fieldH,
  'zoneY': g.zoneY,
  'startY': g.startY,
  'stoneR': g.stoneR,
  'houseR': g.houseR,
  'maxSpeed': g.maxSpeed,
  'dec': g.dec,
  'eStone': g.eStone,
  'maxSteps': g.maxSteps,
  'angleMax': g.angleMax,
  'starMargin': g.starMargin,
  'aiCandidates': g.aiCandidates,
  'aiScatterAngle': g.aiScatterAngle,
  'aiScatterPower': g.aiScatterPower,
  'aiHitPower': g.aiHitPower,
  'sampleAngles': g.sampleAngles,
  'samplePowers': g.samplePowers,
};
