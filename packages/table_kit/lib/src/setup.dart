import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';

/// Seat modes (specs/table.md 4.5).
enum SeatMode {
  /// Two people face to face; B's side is turned 180°.
  naproti,

  /// B is the guide driven by the AI; nothing turns, the top apron belongs to the guide.
  solo,

  /// Debug: both aprons at the bottom, nothing turns, one person plays both seats.
  loutky,
}

/// How the seesaw treats figures on the tilted board (4.8, question 13 of the plan).
enum TiltFigures {
  /// Default: every figure faces its owner.
  owner,

  /// Variant `turn`: on each swing every figure turns to face the seat to move.
  turn,
}

/// Everything a game needs from the shelf or the Gallery.
class TableSetup {
  const TableSetup({
    required this.tuning,
    required this.locale,
    this.mode = SeatMode.naproti,
    this.seed = 1,
    this.aiLevel = 3,
    this.world = WorldId.farma,
    this.tiltFigures = TiltFigures.owner,
    this.noSwing = false,
    this.tutorial = false,
    this.sound = const SilentSound(),
  });

  final Tuning tuning;
  final String locale;
  final SeatMode mode;
  final int seed;

  /// Level 1–5 of the guide in solo.
  final int aiLevel;
  final WorldId world;
  final TiltFigures tiltFigures;

  /// "Bez houpání" or the system's reduce-motion setting: the table stays level (4.8).
  final bool noSwing;

  /// Start with the guide's tutorial when the game has one (8.1).
  final bool tutorial;

  /// Table sounds (12); silent in tests.
  final TableSound sound;

  TableSetup copyWith({int? seed}) => TableSetup(
    tuning: tuning,
    locale: locale,
    mode: mode,
    seed: seed ?? this.seed,
    aiLevel: aiLevel,
    world: world,
    tiltFigures: tiltFigures,
    noSwing: noSwing,
    tutorial: tutorial,
    sound: sound,
  );
}
