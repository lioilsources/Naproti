import 'package:shared_gen/shared_gen.dart';

/// Product ids of the shop (specs/meta.md, Odemčení): `com.ol1n.naproti.pack.<packId>`, non-consumable.
/// Prices live only in the stores: a pack $0.99, everything $4.99, cheaper by $1 for every pack bought.
const productPrefix = 'com.ol1n.naproti.pack.';

/// The purchase of everything.
const allPack = 'all';

/// Discount steps of [allPack] (`all_s1` … `all_s4` = $3.99 … $0.99).
const allSteps = 4;

/// A category of games is the guide's shelf: every engine of the guide.
const Map<GuideId, String> categoryPack = {
  GuideId.sova: 'board',
  GuideId.lisak: 'cards',
  GuideId.zajic: 'dice',
  GuideId.bobr: 'sport',
  GuideId.veverka: 'skill',
};

String worldPack(WorldId w) => 'world_${w.id}';

String productOf(String pack) => '$productPrefix$pack';

/// The pack a store product unlocks; the discounted steps of everything are everything.
String? packOf(String product) {
  if (!product.startsWith(productPrefix)) return null;
  final id = product.substring(productPrefix.length);
  return id == allPack || id.startsWith('${allPack}_s') ? allPack : id;
}

/// Worlds sold one by one: all but the free ones.
List<WorldId> get paidWorlds => [
  for (final w in WorldId.values)
    if (!freeWorlds.contains(w)) w,
];

/// Every pack of the shop except [allPack], categories first.
List<String> get shopPacks => [...categoryPack.values, for (final w in paidWorlds) worldPack(w)];

/// Every product the stores must know, the discount steps included.
List<String> get shopProducts => [
  productOf(allPack),
  for (var i = 1; i <= allSteps; i++) productOf('${allPack}_s$i'),
  for (final p in shopPacks) productOf(p),
];

/// The games of a category, in catalog order.
List<GameMeta> gamesOf(GuideId guide) => [
  for (final g in gameCatalog.values)
    if (engineGuide[g.engine] == guide) g,
];

/// What is open: the free part, bought packs, or everything (bought here or through the Ol1n Pass).
class Unlocks {
  const Unlocks({this.full = false, this.packs = const {}, this.pass = false});

  final bool full;
  final Set<String> packs;

  /// The Ol1n Pass owns every pack (Prompts/02-PASS_PLAN.md); it does not count as a bought pack.
  final bool pass;

  bool owns(String pack) => full || pass || packs.contains(pack);

  /// The same purchases with or without the Pass.
  Unlocks withPass(bool on) => on == pass ? this : Unlocks(full: full, packs: packs, pass: on);

  bool game(GameId g) {
    final meta = gameCatalog[g]!;
    return meta.free || owns(categoryPack[engineGuide[meta.engine]]!);
  }

  bool world(WorldId w) => freeWorlds.contains(w) || owns(worldPack(w));

  /// The pack that opens a locked [game] or [world].
  static String packFor({GameId? game, WorldId? world}) =>
      game != null ? categoryPack[engineGuide[gameCatalog[game]!.engine]]! : worldPack(world!);

  /// Packs bought one by one; each makes everything $1 cheaper, down to the last step.
  int get bought => shopPacks.where(packs.contains).length;

  /// The product that buys everything now.
  String get allProduct {
    final step = bought.clamp(0, allSteps);
    return productOf(step == 0 ? allPack : '${allPack}_s$step');
  }
}
