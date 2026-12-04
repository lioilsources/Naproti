import 'package:shared_gen/shared_gen.dart';

/// One of the five animal guides (NAPROTI_PLAN 8, 5.1, specs/guides.md): Sova (board), Lišák (cards), Zajíc (dice),
/// Bobr (flick, sport), Veverka (arcade, puzzle). Which guide leads which engine is in `content/games/catalog.yaml`.
class Guide {
  const Guide(this.id);

  /// The guide of [game], by the game's engine in the catalog.
  factory Guide.forGame(GameId game) => Guide.forEngine(gameCatalog[game]!.engine);

  /// The guide of [engine].
  factory Guide.forEngine(EngineId engine) => Guide(engineGuide[engine]!);

  static const all = [
    Guide(GuideId.sova),
    Guide(GuideId.lisak),
    Guide(GuideId.zajic),
    Guide(GuideId.bobr),
    Guide(GuideId.veverka),
  ];

  final GuideId id;

  /// The engines this guide leads.
  List<EngineId> get engines => [
    for (final e in engineGuide.entries)
      if (e.value == id) e.key,
  ];

  /// The guide's name in `i18n/` (Sova, Lišák, …).
  MessageKey get nameKey => switch (id) {
    GuideId.sova => MessageKey.guideSova,
    GuideId.lisak => MessageKey.guideLisak,
    GuideId.zajic => MessageKey.guideZajic,
    GuideId.bobr => MessageKey.guideBobr,
    GuideId.veverka => MessageKey.guideVeverka,
  };

  /// The babble voice of the guide (`tuning.yaml` → `guides.voices`); used when a line has no recording (8.5).
  String voice(Tuning tuning) {
    final v = tuning.guides.voices;
    return switch (id) {
      GuideId.sova => v.sova,
      GuideId.lisak => v.lisak,
      GuideId.zajic => v.zajic,
      GuideId.bobr => v.bobr,
      GuideId.veverka => v.veverka,
    };
  }

  /// The guide's comment pool by event label (`content/guides.yaml`, 8.3).
  Map<String, List<MessageKey>> get pool => guidePools[id] ?? const {};

  @override
  bool operator ==(Object other) => other is Guide && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Guide(${id.id})';
}
