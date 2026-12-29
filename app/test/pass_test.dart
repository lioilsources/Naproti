import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:naproti/src/shop/packs.dart';
import 'package:naproti/src/shop/pass.dart';
import 'package:naproti/src/shop/shop.dart';
import 'package:naproti/src/shop/shop_screen.dart';
import 'package:ol1n_pass/ol1n_pass.dart';
import 'package:ol1n_pass/ol1n_pass_testing.dart';
import 'package:shared_gen/shared_gen.dart';

import 'shop_test.dart' show FakeBackend;

/// The Ol1n Pass in the shop (Prompts/02-PASS_PLAN.md, specs/meta.md, Odemčení), with a store and a catalog that
/// never touch the network.
const _catalog = {
  'version': 1,
  'updated': '2026-12-29',
  'entitlement': 'all_apps',
  'pass': {
    'name': 'Ol1n Pass',
    'lifetime_usd': 49.99,
    'landing_url': 'https://olin.now/pass',
    'catalog_url': 'https://olin.now/pass.json',
    'api_url': 'https://pass.ol1n.com',
  },
  'apps': [
    {'slug': 'kirian', 'name': 'Kirian', 'unlock_value_usd': 30, 'unlocks': ['skins'], 'pass_since': '2.6.0'},
    {'slug': 'mirrorbooth', 'name': 'Mirror Booth', 'unlock_value_usd': 25, 'pass_since': '1.2.0'},
    {'slug': 'naproti', 'name': 'Naproti', 'unlock_value_usd': 12.87, 'pass_since': '0.12.0'},
    {'slug': 'lexify', 'name': 'Lexify', 'unlock_value_usd': 9, 'pass_since': null},
  ],
};

class _NoBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => Future.error(StateError('no bundled catalog in tests'));
}

Future<(PassService, FakePassStore)> _pass({bool owned = false}) async {
  final store = FakePassStore(prices: const PassPrices(lifetime: r'$19.99', yearly: null));
  final identity = InMemoryIdentityStore('user-1');
  if (owned) store.entitledUsers.add('user-1');
  final pass = PassService.withDependencies(
    store: store,
    localIdentity: identity,
    sharedIdentity: InMemoryIdentityStore(),
    catalogLoader: CatalogLoader(
      remoteUrl: Uri.parse('https://olin.now/pass.json'),
      client: MockClient((_) async => http.Response(jsonEncode(_catalog), 200)),
      bundle: _NoBundle(),
    ),
  );
  await pass.init(
    const PassConfig(appSlug: passSlug, revenueCatApiKeyIos: 'appl_test', revenueCatApiKeyAndroid: 'goog_test'),
  );
  await pumpEventQueue();
  return (pass, store);
}

Future<void> _page(WidgetTester tester, Shop shop, {String? focus}) async {
  tester.view.physicalSize = const Size(400, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 4000)),
        child: ShopScreen(tuning: defaultTuning, locale: 'cs', shop: shop, focus: focus, onBack: () {}),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Pass owns every pack but is not a bought pack', () {
    const pass = Unlocks(packs: {'board'}, pass: true);
    expect(pass.owns('dice') && pass.owns(allPack), isTrue);
    expect(pass.game(GameId.machacek) && pass.world(WorldId.ocean), isTrue);
    expect(pass.bought, 1, reason: 'the discount steps count only packs bought here');
    expect(const Unlocks(packs: {'board'}).withPass(true).owns('dice'), isTrue);
    expect(pass.withPass(false).owns('dice'), isFalse);
  });

  test('the offer shows the store price, other apps with the Pass and the value only above the price', () async {
    final (pass, _) = await _pass();
    final offer = PassOffer.of(pass.state.value, pass.catalog, now: DateTime(2026, 12, 29))!;
    expect(offer.price, r'$19.99');
    expect([for (final a in offer.apps) a.slug], ['kirian', 'mirrorbooth'], reason: 'not this app, not coming soon');
    expect(offer.valueUsd, r'$67.87');
    expect(offer.priceUsd, r'$49.99');
    final cheap = PassCatalog.fromJson({
      ..._catalog,
      'apps': [(_catalog['apps']! as List).first],
    });
    expect(PassOffer.of(pass.state.value, cheap)!.valueUsd, isNull, reason: r'$30 of apps does not beat $49.99');
    expect(PassOffer.of(const PassState(), pass.catalog), isNull, reason: 'no store, no offer');
  });

  test('buying the Pass opens everything; restore asks both the app store and the Pass', () async {
    final (pass, store) = await _pass();
    final b = FakeBackend();
    final stored = <String>[];
    final shop = Shop(b, unlocks: const Unlocks(), onOwned: stored.add, pass: pass);
    await shop.load();
    expect(shop.unlocks.owns('board'), isFalse);
    expect(shop.canBuyPass, isTrue);
    await shop.buyPass();
    expect(store.calls, contains('purchase:lifetime'));
    expect(shop.hasPass && shop.unlocks.owns('board') && shop.unlocks.owns(allPack), isTrue);
    expect(stored, isEmpty, reason: 'the Pass is not written into meta.json');
    expect(shop.canBuy('dice'), isFalse);
    await shop.restore();
    expect(b.calls.last, 'restore');
    expect(store.calls.last, startsWith('restore'));
    expect(shop.status, ShopStatus.ready);
    shop.dispose();
  });

  test('a cancelled or failed Pass purchase leaves the packs as they were', () async {
    final (pass, store) = await _pass();
    final shop = Shop(FakeBackend(), unlocks: const Unlocks(), onOwned: (_) {}, pass: pass);
    await shop.load();
    store.nextPurchase = const PassPurchaseResult.cancelled();
    await shop.buyPass();
    expect(shop.hasPass, isFalse);
    expect(shop.status, ShopStatus.ready);
    store.nextPurchase = const PassPurchaseResult.error('store down');
    await shop.buyPass();
    expect(shop.status, ShopStatus.failed);
    expect(shop.unlocks.owns('board'), isFalse);
    shop.dispose();
  });

  testWidgets('the page offers the Pass under everything and under a locked pack, after the pack', (tester) async {
    final (pass, store) = await tester.runAsync(_pass) as (PassService, FakePassStore);
    final shop = Shop(FakeBackend(), unlocks: const Unlocks(), onOwned: (_) {}, pass: pass);
    addTearDown(shop.dispose);
    await _page(tester, shop, focus: 'world_led');
    expect(find.byKey(const ValueKey('pass-offer')), findsOneWidget);
    expect(find.text(tr('cs', MessageKey.shopPassBuy, {'price': r'$19.99'})), findsOneWidget);
    expect(find.byKey(const ValueKey('pass-app-kirian')), findsOneWidget);
    expect(find.byKey(const ValueKey('pass-app-lexify')), findsNothing);
    expect(find.byKey(const ValueKey('pass-value')), findsOneWidget);
    final buy = find.byKey(const ValueKey('buy-world_led'));
    final also = find.byKey(const ValueKey('pass-also-world_led'));
    expect(also, findsOneWidget);
    expect(find.byKey(const ValueKey('pass-also-world_ocean')), findsNothing, reason: 'only under the asked pack');
    expect(tester.getRect(also).top, greaterThan(tester.getRect(buy).bottom), reason: 'the pack comes first');
    await tester.tap(also);
    await tester.pump();
    await tester.pump();
    expect(store.calls, contains('purchase:lifetime'));
    expect(find.byKey(const ValueKey('pass-owned')), findsOneWidget);
    expect(find.byKey(const ValueKey('pass-offer')), findsNothing);
    expect(find.byKey(const ValueKey('have-world_led')), findsOneWidget);
    expect(find.byKey(const ValueKey('have-all')), findsOneWidget);
  });

  testWidgets('without the Pass the page has no Pass card', (tester) async {
    final shop = Shop(FakeBackend(), unlocks: const Unlocks(), onOwned: (_) {});
    addTearDown(shop.dispose);
    await _page(tester, shop, focus: 'board');
    expect(find.byKey(const ValueKey('pass-offer')), findsNothing);
    expect(find.byKey(const ValueKey('pass-also-board')), findsNothing);
  });

  testWidgets('an owned Pass shows where else it opens', (tester) async {
    final (pass, _) = await tester.runAsync(() => _pass(owned: true)) as (PassService, FakePassStore);
    final shop = Shop(FakeBackend(), unlocks: const Unlocks(), onOwned: (_) {}, pass: pass);
    addTearDown(shop.dispose);
    await _page(tester, shop);
    expect(find.byKey(const ValueKey('pass-owned')), findsOneWidget);
    expect(find.textContaining('Kirian · Mirror Booth'), findsOneWidget);
    expect(find.byKey(const ValueKey('have-board')), findsOneWidget);
  });
}
