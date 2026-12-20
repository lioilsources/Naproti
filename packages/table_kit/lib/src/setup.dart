import 'dart:ui' as ui;

import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_api/table_api.dart';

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
    this.game,
    this.handicap = Handicap.none,
    this.comments = true,
    this.guideArt = const {},
    this.onFinished,
    this.onTutorialDone,
    this.onRules,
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

  /// The game being played: picks the guide (voice, portrait, comment lines) and the handicap kind. The shelf and
  /// the Gallery set it; a game may also override `TableShell.gameId`.
  final GameId? game;

  /// "Fér hra" per physical seat, levels 0–3 (8.4).
  final Handicap handicap;

  /// The guide comments on events (8.3); the setting can switch it off.
  final bool comments;

  /// Guide stills from pack-guides (`Skin.guidePortrait`); a guide without one is drawn by code (L0).
  final Map<GuideId, ui.Image> guideArt;

  /// Called once per finished game (rules over or someone gave up) with the winning physical seat, null for a
  /// draw. Home records stats and stickers from it (specs/meta.md); a game left unfinished never calls it.
  final void Function(Seat? winner)? onFinished;

  /// Called when the tutorial ran to its end (not when it was skipped): the guide's medal (specs/meta.md).
  final void Function()? onTutorialDone;

  /// Opens the rule cards from the pause for the physical seat that asked; null hides the button.
  final void Function(Seat seat)? onRules;

  TableSetup copyWith({int? seed, GameId? game, Handicap? handicap, bool? comments}) => TableSetup(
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
    game: game ?? this.game,
    handicap: handicap ?? this.handicap,
    comments: comments ?? this.comments,
    guideArt: guideArt,
    onFinished: onFinished,
    onTutorialDone: onTutorialDone,
    onRules: onRules,
  );
}

/// "Fér hra" (NAPROTI_PLAN 8.4, specs/table.md): a level 0–3 per physical seat; the higher, the more that seat is
/// helped. Only the difference counts: [edge] is a seat's level minus the opponent's, never below 0.
class Handicap {
  const Handicap({this.a = 0, this.b = 0});

  static const none = Handicap();

  /// Levels of the bottom (a) and top (b) physical seats.
  final int a, b;

  int of(Seat physSeat) => physSeat == Seat.a ? a : b;

  /// How much [physSeat] is helped over the other seat (0–3).
  int edge(Seat physSeat) {
    final d = of(physSeat) - of(physSeat.other);
    return d < 0 ? 0 : d;
  }

  bool get isNone => a == 0 && b == 0;

  Handicap withLevel(Seat physSeat, int level) =>
      physSeat == Seat.a ? Handicap(a: level, b: b) : Handicap(a: a, b: level);

  @override
  bool operator ==(Object other) => other is Handicap && other.a == a && other.b == b;

  @override
  int get hashCode => Object.hash(a, b);
}

/// Which row of the 8.4 table a game follows (`tuning.yaml` → `handicap.<kind>`).
enum HandicapKind {
  /// Unlimited hints, undo without confirmation, fewer opponent pieces from level 2 where the rules allow.
  board,

  /// Playable cards of the helped seat glow gently.
  cards,

  /// Extra rolls per round for the helped seat.
  dice,

  /// Longer aim line, bigger hole or target for the helped seat.
  flick,

  /// Longer aim line, bigger goal or hole for the helped seat.
  sport,

  /// The stronger seat gets a smaller, slower paddle (or a slower snake).
  realtime,

  /// The stronger seat sees each task later.
  postreh,
}

/// The handicap kind of [game]: realtime games (turns R) are `realtime`; arcade, puzzle and simultaneous card games
/// are `postreh`; the rest follow their engine.
HandicapKind handicapKindOf(GameId game) {
  final m = gameCatalog[game]!;
  if (m.turns == TurnKind.r) return HandicapKind.realtime;
  return switch (m.engine) {
    EngineId.board => HandicapKind.board,
    EngineId.cards => m.turns == TurnKind.s ? HandicapKind.postreh : HandicapKind.cards,
    EngineId.dice => HandicapKind.dice,
    EngineId.flick => HandicapKind.flick,
    EngineId.sport => HandicapKind.sport,
    EngineId.arcade || EngineId.puzzle => HandicapKind.postreh,
  };
}
