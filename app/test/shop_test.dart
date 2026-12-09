import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/shop/shop.dart';
import 'package:naproti/src/shop/unlock_screen.dart';
import 'package:shared_gen/shared_gen.dart';

/// A store without a network: answers as told, purchases arrive on [events].
class FakeBackend implements ShopBackend {
  bool available = true;
  String? knownPrice = r'$0.99';
  final calls = <String>[];
  final _events = StreamController<ShopEvent>.broadcast();

  void send(ShopEvent e) => _events.add(e);

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String?> price(String product) async {
    calls.add('price $product');
    return knownPrice;
  }

  @override
  Future<void> buy(String product) async => calls.add('buy $product');

  @override
  Future<void> restore() async => calls.add('restore');

  @override
  Stream<ShopEvent> events(String product) => _events.stream;
}

void main() {
  test('the product id follows the IAP rule of the Ol1n apps', () {
    expect(unlockProduct, 'com.ol1n.naproti.pack.all');
  });

  test('buy: the store confirms later and the app unlocks once', () async {
    final b = FakeBackend();
    var unlocks = 0;
    final shop = Shop(b, owned: false, onOwned: () => unlocks++);
    await shop.load();
    expect(shop.status, ShopStatus.ready);
    expect(shop.price, r'$0.99');
    await shop.buy();
    expect(b.calls, ['price $unlockProduct', 'buy $unlockProduct']);
    expect(shop.status, ShopStatus.busy);
    b.send(ShopEvent.pending);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.pending);
    b.send(ShopEvent.owned);
    b.send(ShopEvent.owned); // a restore of the same purchase later
    await pumpEventQueue();
    expect(shop.owned, isTrue);
    expect(unlocks, 1);
    shop.dispose();
  });

  test('store unavailable or product unknown: nothing to buy; cancel and failure stay on the page', () async {
    final b = FakeBackend()..available = false;
    final shop = Shop(b, owned: false, onOwned: () {});
    await shop.load();
    expect(shop.status, ShopStatus.unavailable);
    b
      ..available = true
      ..knownPrice = null;
    await shop.load();
    expect(shop.status, ShopStatus.unavailable);
    b.knownPrice = r'$0.99';
    await shop.load();
    await shop.buy();
    b.send(ShopEvent.canceled);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.ready);
    b.send(ShopEvent.failed);
    await pumpEventQueue();
    expect(shop.status, ShopStatus.failed);
    expect(shop.owned, isFalse);
    shop.dispose();
  });

  test('restore with nothing to restore leaves the page ready', () async {
    final b = FakeBackend();
    final shop = Shop(b, owned: false, onOwned: () {});
    await shop.load();
    await shop.restore();
    expect(b.calls.last, 'restore');
    expect(shop.status, ShopStatus.ready);
    shop.dispose();
  });

  testWidgets('the page shows the store price, buys, and thanks once unlocked', (tester) async {
    final b = FakeBackend();
    var unlocked = false;
    final shop = Shop(b, owned: false, onOwned: () => unlocked = true);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: UnlockScreen(tuning: defaultTuning, locale: 'cs', shop: shop, onBack: () {}),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(tr('cs', MessageKey.shopBuy, {'price': r'$0.99'})), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shop-buy')));
    await tester.pump();
    expect(b.calls, contains('buy $unlockProduct'));
    b.send(ShopEvent.owned);
    await tester.pump();
    await tester.pump();
    expect(unlocked, isTrue);
    expect(find.text(tr('cs', MessageKey.shopOwned)), findsOneWidget);
    shop.dispose();
  });
}
