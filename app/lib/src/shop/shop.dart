import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'packs.dart';

/// What the store said about a product.
enum ShopEvent { owned, pending, failed, canceled }

typedef ProductEvent = ({String product, ShopEvent event});

/// The store behind the purchases; a fake one in tests.
abstract class ShopBackend {
  Future<bool> isAvailable();

  /// Localised prices of the products the store knows.
  Future<Map<String, String>> prices(Set<String> products);
  Future<void> buy(String product);
  Future<void> restore();
  Stream<ProductEvent> events();
}

/// App Store / Google Play through `in_app_purchase`. The store is asked only when the shop page opens
/// (R10: no network during play).
class StoreBackend implements ShopBackend {
  InAppPurchase get _iap => InAppPurchase.instance;
  final Map<String, ProductDetails> _details = {};

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<Map<String, String>> prices(Set<String> products) async {
    final r = await _iap.queryProductDetails(products);
    for (final p in r.productDetails) {
      _details[p.id] = p;
    }
    return {for (final p in r.productDetails) p.id: p.price};
  }

  @override
  Future<void> buy(String product) async {
    if (!_details.containsKey(product)) await prices({product});
    final p = _details[product];
    if (p == null) throw StateError('product $product not found');
    await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Stream<ProductEvent> events() => _iap.purchaseStream.expand((list) sync* {
    for (final d in list) {
      if (packOf(d.productID) == null) continue;
      if (d.pendingCompletePurchase) _iap.completePurchase(d);
      yield (
        product: d.productID,
        event: switch (d.status) {
          PurchaseStatus.purchased || PurchaseStatus.restored => ShopEvent.owned,
          PurchaseStatus.pending => ShopEvent.pending,
          PurchaseStatus.canceled => ShopEvent.canceled,
          PurchaseStatus.error => ShopEvent.failed,
        },
      );
    }
  });
}

enum ShopStatus { idle, loading, ready, unavailable, busy, pending, failed }

/// The packs of the shop (specs/meta.md, Odemčení). [onOwned] stores a bought pack in meta.json, so the app
/// stays unlocked offline; purchases the store finishes later (also after a restart) arrive through [listen].
class Shop extends ChangeNotifier {
  Shop(this.backend, {required this.unlocks, required this.onOwned});

  final ShopBackend backend;
  final ValueChanged<String> onOwned;

  /// What is open now; replaced when a pack arrives.
  Unlocks unlocks;

  /// Store prices by product id.
  Map<String, String> prices = {};
  ShopStatus status = ShopStatus.idle;

  /// The product being bought, while [status] is busy or pending.
  String? buying;
  StreamSubscription<ProductEvent>? _sub;

  void listen() {
    _sub ??= backend.events().listen(_on, onError: (_) => _set(ShopStatus.failed));
  }

  void _on(ProductEvent e) {
    switch (e.event) {
      case ShopEvent.owned:
        final pack = packOf(e.product)!;
        if (!unlocks.owns(pack)) {
          unlocks = pack == allPack
              ? Unlocks(full: true, packs: unlocks.packs)
              : Unlocks(full: unlocks.full, packs: {...unlocks.packs, pack});
          onOwned(pack);
        }
        buying = null;
        _set(ShopStatus.ready);
      case ShopEvent.pending:
        _set(ShopStatus.pending);
      case ShopEvent.failed:
        buying = null;
        _set(ShopStatus.failed);
      case ShopEvent.canceled:
        buying = null;
        _set(ShopStatus.ready);
    }
  }

  void _set(ShopStatus s) {
    status = s;
    notifyListeners();
  }

  /// Asks the store for the prices (the shop page was opened).
  Future<void> load() async {
    listen();
    _set(ShopStatus.loading);
    try {
      if (!await backend.isAvailable()) return _set(ShopStatus.unavailable);
      prices = await backend.prices(shopProducts.toSet());
      _set(prices.isEmpty ? ShopStatus.unavailable : ShopStatus.ready);
    } catch (_) {
      _set(ShopStatus.unavailable);
    }
  }

  /// The price of [pack] now; everything follows the discount steps.
  String? priceOf(String pack) => prices[pack == allPack ? unlocks.allProduct : productOf(pack)];

  /// The full price of everything, shown crossed out while a step is cheaper.
  String? get allFullPrice => prices[productOf(allPack)];

  bool canBuy(String pack) =>
      !unlocks.owns(pack) && priceOf(pack) != null && (status == ShopStatus.ready || status == ShopStatus.failed);

  Future<void> buy(String pack) async {
    listen();
    final product = pack == allPack ? unlocks.allProduct : productOf(pack);
    buying = product;
    _set(ShopStatus.busy);
    try {
      await backend.buy(product);
    } catch (_) {
      buying = null;
      _set(ShopStatus.failed);
    }
  }

  Future<void> restore() async {
    listen();
    _set(ShopStatus.busy);
    try {
      await backend.restore();
      // Nothing to restore leaves the page as it was.
      if (status == ShopStatus.busy) _set(ShopStatus.ready);
    } catch (_) {
      _set(ShopStatus.failed);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
