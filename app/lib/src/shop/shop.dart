import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// The one non-consumable product that unlocks every game and world (specs/meta.md, Odemčení; $0.99 in the
/// stores, the price itself is never in the code).
const unlockProduct = 'com.ol1n.naproti.pack.all';

/// What the store said about the product.
enum ShopEvent { owned, pending, failed, canceled }

/// The store behind the purchase; a fake one in tests.
abstract class ShopBackend {
  Future<bool> isAvailable();

  /// The localised price, or null when the store does not know the product.
  Future<String?> price(String product);
  Future<void> buy(String product);
  Future<void> restore();
  Stream<ShopEvent> events(String product);
}

/// App Store / Google Play through `in_app_purchase`. The store is asked only when a grown-up passed the
/// parental gate and opened the purchase page (R10: no network during play).
class StoreBackend implements ShopBackend {
  InAppPurchase get _iap => InAppPurchase.instance;
  ProductDetails? _product;

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<String?> price(String product) async {
    final r = await _iap.queryProductDetails({product});
    _product = r.productDetails.where((p) => p.id == product).firstOrNull;
    return _product?.price;
  }

  @override
  Future<void> buy(String product) async {
    final p = _product ?? (await price(product) == null ? null : _product);
    if (p == null) throw StateError('product $product not found');
    await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Stream<ShopEvent> events(String product) => _iap.purchaseStream.expand((list) sync* {
    for (final d in list) {
      if (d.productID != product) continue;
      if (d.pendingCompletePurchase) _iap.completePurchase(d);
      yield switch (d.status) {
        PurchaseStatus.purchased || PurchaseStatus.restored => ShopEvent.owned,
        PurchaseStatus.pending => ShopEvent.pending,
        PurchaseStatus.canceled => ShopEvent.canceled,
        PurchaseStatus.error => ShopEvent.failed,
      };
    }
  });
}

enum ShopStatus { idle, loading, ready, unavailable, busy, pending, failed }

/// The purchase that unlocks everything. [onOwned] stores the unlock in meta.json, so the app stays unlocked
/// offline; purchases the store finishes later (also after a restart) arrive through [listen].
class Shop extends ChangeNotifier {
  Shop(this.backend, {this.product = unlockProduct, required this.owned, required this.onOwned});

  final ShopBackend backend;
  final String product;
  final VoidCallback onOwned;

  bool owned;
  String? price;
  ShopStatus status = ShopStatus.idle;
  StreamSubscription<ShopEvent>? _sub;

  void listen() {
    _sub ??= backend.events(product).listen(_on, onError: (_) => _set(ShopStatus.failed));
  }

  void _on(ShopEvent e) {
    switch (e) {
      case ShopEvent.owned:
        if (!owned) {
          owned = true;
          onOwned();
        }
        _set(ShopStatus.ready);
      case ShopEvent.pending:
        _set(ShopStatus.pending);
      case ShopEvent.failed:
        _set(ShopStatus.failed);
      case ShopEvent.canceled:
        _set(ShopStatus.ready);
    }
  }

  void _set(ShopStatus s) {
    status = s;
    notifyListeners();
  }

  /// Asks the store for the price (the purchase page was opened).
  Future<void> load() async {
    listen();
    _set(ShopStatus.loading);
    try {
      if (!await backend.isAvailable()) return _set(ShopStatus.unavailable);
      price = await backend.price(product);
      _set(price == null ? ShopStatus.unavailable : ShopStatus.ready);
    } catch (_) {
      _set(ShopStatus.unavailable);
    }
  }

  Future<void> buy() async {
    listen();
    _set(ShopStatus.busy);
    try {
      await backend.buy(product);
    } catch (_) {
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
