import 'dart:io';

import 'package:ol1n_pass/ol1n_pass.dart';

/// The Ol1n Pass (Prompts/02-PASS_PLAN.md, specs/meta.md, Odemčení): one purchase that opens every Ol1n app.
/// Keys come from the release build (`--dart-define`); a build without them has no Pass at all.
const passSlug = 'naproti';
const _rcIos = String.fromEnvironment('RC_IOS_KEY');
const _rcAndroid = String.fromEnvironment('RC_ANDROID_KEY');
const _keychainGroup = String.fromEnvironment('PASS_KEYCHAIN_GROUP');

/// Whether this build can sell and check the Pass on this platform.
bool get passConfigured => (Platform.isIOS && _rcIos.isNotEmpty) || (Platform.isAndroid && _rcAndroid.isNotEmpty);

/// Starts the Pass without waiting for it: the shop shows the card once the store answers. Null when the build
/// has no keys.
PassService? startPass() {
  if (!passConfigured) return null;
  final pass = PassService.instance;
  pass
      .init(
        const PassConfig(
          appSlug: passSlug,
          revenueCatApiKeyIos: _rcIos,
          revenueCatApiKeyAndroid: _rcAndroid,
          iosKeychainAccessGroup: _keychainGroup,
        ),
      )
      .ignore();
  return pass;
}

/// What the Pass card shows, read from the Pass state and catalog. Prices of the stores win over the catalog.
class PassOffer {
  const PassOffer({required this.price, required this.apps, this.valueUsd, this.priceUsd});

  /// Localised store price, or the catalog price in USD before the store answers.
  final String price;

  /// Other Ol1n apps the Pass opens today.
  final List<PassApp> apps;

  /// "Value of all packs today" and the Pass price it is compared with, only when the value is higher.
  final String? valueUsd;
  final String? priceUsd;

  static PassOffer? of(PassState state, PassCatalog? catalog, {DateTime? now}) {
    if (!state.supported) return null;
    final intro = catalog?.pass.intro;
    final introNow = intro != null && intro.activeAt(now ?? DateTime.now()) ? intro : null;
    final usd = introNow?.priceUsd ?? catalog?.pass.lifetimeUsd;
    final price = state.lifetimePrice ?? (usd == null ? null : PassStrings.usd(usd));
    if (price == null) return null;
    final value = catalog?.totalUnlockValueUsd ?? 0;
    final anchor = usd != null && value > usd;
    return PassOffer(
      price: price,
      apps: [
        for (final a in catalog?.appsWithPass ?? const <PassApp>[])
          if (a.slug != passSlug) a,
      ],
      valueUsd: anchor ? PassStrings.usd(value) : null,
      priceUsd: anchor ? PassStrings.usd(usd) : null,
    );
  }
}
