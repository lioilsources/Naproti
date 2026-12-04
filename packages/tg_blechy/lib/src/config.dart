import 'package:shared_gen/shared_gen.dart';

import 'model.dart';

/// The rules config from tuning.yaml `games.blechy` with the scatter (mm at `ref_mm`) of each seat.
BlechyConfig blechyConfig(TuningGamesBlechy t, {required int scatterA, required int scatterB}) => BlechyConfig(
  widthMm: t.widthMm,
  lengthMm: t.lengthMm,
  counterR: t.counterR,
  bowlR: t.bowlR,
  startMm: t.startMm,
  counters: t.counters,
  flicks: t.flicks,
  refMm: t.refMm,
  scatterA: scatterA,
  scatterB: scatterB,
  aiAimErr: List.unmodifiable(t.aiAimErr),
  approachMm: t.approachMm,
  starMargins: List.unmodifiable(t.starMargins),
);
