import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/shop/packs.dart';
import 'package:naproti/src/shop/shop.dart';
import 'package:naproti/src/shop/shop_screen.dart';
import 'package:shared_gen/shared_gen.dart';

/// A store without a network: answers as told, purchases arrive on [send].
class FakeBackend implements ShopBackend {
  bool available = true;
  Map<String, String> known = {
    productOf(allPack): r'$4.99',
    for (var i = 1; i <= allSteps; i++) productOf('${allPack}_s$i'): '\$${4 - i}.99',
    for (final p in shopPacks) productOf(p): r'$0.99',
  };
  final calls = <String>[];
  final _events = StreamController<ProductEvent>.broadcast();

  void send(String product, ShopEvent e) => _events.add((product: product, event: e));

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Map<String, String>> prices(Set<String> products) async {
    calls.add('prices');
    return {
      for (final p in products)
        if (known[p] != null) p: known[p]!,
    };
  }

  @override
  Future<void> buy(String product) async => calls.add('buy $product');

  @override
  Future<void> restore() async => calls.add('restore');

  @override
  Stream<ProductEvent> events() => _events.stream;
}

void main() {
  test('product ids follow the IAP rule of the Ol1n apps', () {
    expect(productOf(allPack), 'com.ol1n.naproti.pack.all');
    expect(shopProducts, contains('com.ol1n.naproti.pack.all_s4'));
    expect(shopProducts, contains('com.ol1n.naproti.pack.board'));
    expect(shopProducts, contains('com.ol1n.naproti.pack.world_ocean'));
    expect(shopProducts, isNot(contains('com.ol1n.naproti.pack.world_farma')), reason: 'free worlds are not sold');
    expect(shopProducts.length, 1 + allSteps + categoryPack.length + WorldId.values.length - freeWorlds.length);
    expect(packOf('com.ol1n.naproti.pack.all_s2'), allPack);
    expect(packOf('com.ol1n.naproti.pack.dice'), 'dice');
    expect(packOf('com.other.app.pack.dice'), isNull);
  });

  test('every category has a free game and every game has a category', () {
    for (final g in GuideId.values) {
      expect(gamesOf(g).where((m) => m.free), isNotEmpty, reason: '$g');
    }
    expect([for (final g in GuideId.values) ...gamesOf(g)].length, gameCatalog.length);
    expect(gameCatalog.values.where((g) => g.free).length, 10);
  });

  test('packs open their games and worlds; each bought pack makes everything one step cheaper', () {
    const none = Unlocks();
    expect(none.game(GameId.dama), isTrue);
    expect(none.game(GameId.mlyn), isFalse);
    expect(none.world(WorldId.farma), isTrue);
    expect(none.world(WorldId.ocean), isFalse);
    expect(none.allProduct, productOf(allPack));
    expect(Unlocks.packFor(game: GameId.mlyn), 'board');
    expect(Unlocks.packFor(game: GameId.had), 'skill');
    expect(Unlocks.packFor(world: WorldId.ocean), 'world_ocean');

    const some = Unlocks(packs: {'board', 'world_ocean'});
    expect(some.game(GameId.mlyn), isTrue);
    expect(some.game(GameId.machacek), isFalse);
    expect(some.world(WorldId.ocean), isTrue);
    expect(some.allProduct, productOf('${allPack}_s2'));
    expect(Unlocks(packs: shopPacks.toSet()).allProduct, productOf('${allPack}_s$allSteps'));
    const full = Unlocks(full: true);
    expect(full.game(GameId.had) && full.world(WorldId.hrackarna), isTrue);
  });

  test('buy a pack: the store confirms later and the pack is stored once', () async {
    final b = FakeBackend();
    final stored = <String>[];
    final shop = Shop(b, unlocks: const Unlocks(), onOwned: stored.add);
    await shop.load();
    expect(shop.status, ShopStatus.ready);
    expect(shop.priceOf('board'), r'$0.99');
    expect(shop.priceOf(allPack), r'$4.99');
    await shop.buy('board');
    expect(b.calls, ['prices', 'buy ${productOf('board')}']);
    expect(shop.status, ShopStatus.busy);
    b.send(productOf('board'), ShopEvent.pending);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.pending);
    b.send(productOf('board'), ShopEvent.owned);
    b.send(productOf('board'), ShopEvent.owned); // a restore of the same purchase later
    await pumpEventQueue();
    expect(shop.unlocks.owns('board'), isTrue);
    expect(stored, ['board']);
    expect(shop.priceOf(allPack), r'$3.99', reason: r'everything is $1 cheaper now');
    await shop.buy(allPack);
    expect(b.calls.last, 'buy ${productOf('${allPack}_s1')}');
    b.send(productOf('${allPack}_s1'), ShopEvent.owned);
    await pumpEventQueue();
    expect(stored, ['board', allPack]);
    expect(shop.unlocks.full, isTrue);
    shop.dispose();
  });

  test('store unavailable or no products: nothing to buy; cancel and failure stay on the page', () async {
    final b = FakeBackend()..available = false;
    final shop = Shop(b, unlocks: const Unlocks(), onOwned: (_) {});
    await shop.load();
    expect(shop.status, ShopStatus.unavailable);
    final known = b.known;
    b
      ..available = true
      ..known = {};
    await shop.load();
    expect(shop.status, ShopStatus.unavailable);
    expect(shop.canBuy('dice'), isFalse);
    b.known = known;
    await shop.load();
    await shop.buy('dice');
    b.send(productOf('dice'), ShopEvent.canceled);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.ready);
    await shop.buy('dice');
    b.send(productOf('dice'), ShopEvent.failed);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.failed);
    expect(shop.unlocks.owns('dice'), isFalse);
    shop.dispose();
  });

  test('restore with nothing to restore leaves the page ready', () async {
    final b = FakeBackend();
    final shop = Shop(b, unlocks: const Unlocks(), onOwned: (_) {});
    await shop.load();
    await shop.restore();
    expect(b.calls.last, 'restore');
    expect(shop.status, ShopStatus.ready);
    shop.dispose();
  });

  testWidgets('the rate row shows only when the app handles it', (tester) async {
    final shop = Shop(FakeBackend(), unlocks: const Unlocks(), onOwned: (_) {})..listen();
    addTearDown(shop.dispose);
    var rated = 0;
    Future<void> page(VoidCallback? onRate) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: ShopScreen(tuning: defaultTuning, locale: 'cs', shop: shop, onBack: () {}, onRate: onRate),
        ),
      ),
    );
    final row = find.byKey(const ValueKey('shop-rate'));
    await page(null);
    expect(row, findsNothing);
    await page(() => rated++);
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(row);
    expect(rated, 1);
  });

  testWidgets('the page shows store prices, buys a world, then shows it as yours', (tester) async {
    final b = FakeBackend();
    final stored = <String>[];
    final shop = Shop(b, unlocks: const Unlocks(packs: {'cards'}), onOwned: stored.add);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: ShopScreen(tuning: defaultTuning, locale: 'cs', shop: shop, focus: 'world_led', onBack: () {}),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final buy = find.byKey(const ValueKey('buy-world_led'));
    expect(tester.getRect(buy).bottom, lessThan(800), reason: 'the page opens at the pack it was asked for');
    await tester.tap(buy);
    await tester.pump();
    expect(b.calls, contains('buy ${productOf('world_led')}'));
    b.send(productOf('world_led'), ShopEvent.owned);
    await tester.pump();
    await tester.pump();
    expect(stored, ['world_led']);
    expect(find.byKey(const ValueKey('have-world_led')), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 20000));
    await tester.pump();
    expect(find.byKey(const ValueKey('all-full-price')), findsOneWidget, reason: 'two packs bought: steps cheaper');
    expect(find.text(tr('cs', MessageKey.shopBuy, {'price': r'$2.99'})), findsOneWidget);
    expect(find.byKey(const ValueKey('have-cards')), findsOneWidget);
    expect(find.byKey(const ValueKey('preview-pexeso')), findsOneWidget);
    shop.dispose();
  });
}
