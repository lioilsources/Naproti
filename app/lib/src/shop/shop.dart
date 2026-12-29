import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:ol1n_pass/ol1n_pass.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';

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
/// [pass] is the Ol1n Pass (Prompts/02-PASS_PLAN.md): a second way to own every pack; null in a build without it.
class Shop extends ChangeNotifier {
  Shop(this.backend, {required Unlocks unlocks, required this.onOwned, this.pass}) : _bought = unlocks {
    pass?.state.addListener(notifyListeners);
  }

  final ShopBackend backend;
  final ValueChanged<String> onOwned;
  final PassService? pass;

  /// Packs bought in this app; replaced when a pack arrives.
  Unlocks _bought;

  /// What is open now: bought packs, and everything while the Pass is owned.
  Unlocks get unlocks => _bought.withPass(hasPass);

  bool get hasPass => pass?.hasPass.value ?? false;

  /// The Pass purchase is running (its store sheet is open).
  bool passBusy = false;

  /// Store prices by product id.
  Map<String, String> prices = {};
  ShopStatus status = ShopStatus.idle;

  /// The product being bought, while [status] is busy or pending.
  String? buying;
  StreamSubscription<ProductEvent>? _sub;

  /// The purchase being measured (`purchase_start` / `purchase_end`, docs/telemetry.md) and its pack.
  TelemetryFlow? _purchase;
  String? _purchasePack;

  void _endPurchase(String result) {
    final f = _purchase, pack = _purchasePack;
    _purchase = null;
    _purchasePack = null;
    if (f != null && pack != null && !f.ended) f.end(result, {'pack': pack});
  }

  void listen() {
    _sub ??= backend.events().listen(_on, onError: (_) => _set(ShopStatus.failed));
  }

  void _on(ProductEvent e) {
    switch (e.event) {
      case ShopEvent.owned:
        final pack = packOf(e.product)!;
        if (!_bought.owns(pack)) {
          _bought = pack == allPack
              ? Unlocks(full: true, packs: _bought.packs)
              : Unlocks(full: _bought.full, packs: {..._bought.packs, pack});
          onOwned(pack);
        }
        if (e.product == buying) _endPurchase('ok');
        buying = null;
        _set(ShopStatus.ready);
      case ShopEvent.pending:
        _endPurchase('pending');
        _set(ShopStatus.pending);
      case ShopEvent.failed:
        _endPurchase('error');
        Telemetry.errorShown('purchase_failed');
        buying = null;
        _set(ShopStatus.failed);
      case ShopEvent.canceled:
        _endPurchase('cancel');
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
      if (!await backend.isAvailable()) return _unavailable();
      prices = await backend.prices(shopProducts.toSet());
      prices.isEmpty ? _unavailable() : _set(ShopStatus.ready);
    } catch (_) {
      _unavailable();
    }
  }

  void _unavailable() {
    Telemetry.errorShown('store_unavailable');
    _set(ShopStatus.unavailable);
  }

  /// The price of [pack] now; everything follows the discount steps.
  String? priceOf(String pack) => prices[pack == allPack ? unlocks.allProduct : productOf(pack)];

  /// The full price of everything, shown crossed out while a step is cheaper.
  String? get allFullPrice => prices[productOf(allPack)];

  bool canBuy(String pack) =>
      !unlocks.owns(pack) &&
      !passBusy &&
      priceOf(pack) != null &&
      (status == ShopStatus.ready || status == ShopStatus.failed);

  /// The Pass can be bought: offered by the store, not owned, nothing else running.
  bool get canBuyPass =>
      pass != null &&
      !hasPass &&
      !passBusy &&
      buying == null &&
      status != ShopStatus.busy &&
      (pass!.state.value.supported);

  /// Buys the lifetime Pass; RevenueCat finishes its transaction, the app's queue never touches it.
  Future<void> buyPass() async {
    final p = pass;
    if (p == null || !canBuyPass) return;
    passBusy = true;
    notifyListeners();
    try {
      final r = await p.buyLifetime();
      passBusy = false;
      _set(switch (r.status) {
        PassPurchaseStatus.success || PassPurchaseStatus.cancelled => status == ShopStatus.failed ? ShopStatus.ready : status,
        PassPurchaseStatus.error => ShopStatus.failed,
      });
    } catch (_) {
      passBusy = false;
      _set(ShopStatus.failed);
    }
  }

  /// Buys [pack]; [from] says how the page was opened: `locked` (a locked game or world) or `shop`.
  Future<void> buy(String pack, {String from = 'shop'}) async {
    listen();
    final product = pack == allPack ? unlocks.allProduct : productOf(pack);
    buying = product;
    _endPurchase('cancel');
    _purchasePack = pack;
    _purchase = Telemetry.flow('purchase', {'pack': pack, 'from': from}, () => {'pack': pack});
    _set(ShopStatus.busy);
    try {
      await backend.buy(product);
    } catch (_) {
      _endPurchase('error');
      Telemetry.errorShown('purchase_failed');
      buying = null;
      _set(ShopStatus.failed);
    }
  }

  Future<void> restore() async {
    Telemetry.feature('restore');
    listen();
    _set(ShopStatus.busy);
    // One button restores both: the app's packs and the Ol1n Pass (App Review wants a single restore).
    final pass = this.pass?.restore().then((_) {}, onError: (Object _) {});
    try {
      await backend.restore();
      await pass;
      // Nothing to restore leaves the page as it was.
      if (status == ShopStatus.busy) _set(ShopStatus.ready);
    } catch (_) {
      await pass;
      _set(ShopStatus.failed);
    }
  }

  @override
  void dispose() {
    pass?.state.removeListener(notifyListeners);
    _sub?.cancel();
    super.dispose();
  }
}
