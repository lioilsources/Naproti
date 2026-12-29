import 'dart:ui' as ui;

import 'dart:io';

import 'package:cute_kid_fonts/cute_kid_fonts.dart';
import 'package:flutter/widgets.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:ol1n_liveops/ol1n_liveops.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_kit/table_kit.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'src/audio.dart';
import 'src/gallery.dart';
import 'src/home/home.dart';
import 'src/home/parental_gate.dart';
import 'src/launcher.dart';
import 'src/liveops.dart';
import 'src/shop/pass.dart';
import 'src/shop/shop.dart';
import 'src/shop/packs.dart';
import 'src/shop/shop_screen.dart';
import 'src/telemetry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TableDevice.enter();
  await WakelockPlus.enable();
  final sound = await SoloudSound.start(defaultTuning.sound);
  await loadVoices(sound, deviceLocale());
  final support = await getApplicationSupportDirectory();
  // meta.json from before this build: the app was played before measuring began.
  final hadMeta = await File('${support.path}/meta/meta.json').exists();
  final meta = await MetaStore.open(Directory('${support.path}/meta'), tuning: defaultTuning);
  final version = (await PackageInfo.fromPlatform()).version;
  // Anonymous statistics (specs/meta.md, Anonymní měření; docs/telemetry.md). Not awaited: nothing waits on it,
  // and a build without TELEMETRY_KEY and TELEMETRY_HOST does nothing at all.
  startTelemetry(appVersion: version, support: support, hadDataBefore: hadMeta, lang: deviceLocale).ignore();
  // The review prompt (specs/meta.md, Hodnocení): rules and limits live in ol1n_liveops; its few events go
  // through the app's statistics.
  await Ol1nLiveOps.init(
    LiveOpsConfig(
      app: liveOpsApp,
      appVersion: version,
      appStoreId: appStoreId,
      store: FileLiveOpsStore(File('${support.path}/meta/liveops.json')),
      kids: liveOpsKids,
      meter: Telemetry.track,
    ),
  );
  // The Ol1n Pass (Prompts/02-PASS_PLAN.md): not awaited, the shop shows it once the store answers. A build
  // without the keys has no Pass.
  final pass = startPass();
  // Purchases the store finishes later (also after a restart) open their packs; the packs live in meta.json.
  final shop = Shop(
    StoreBackend(),
    unlocks: Unlocks(full: meta.state.unlocked, packs: {...meta.state.packs}),
    onOwned: (pack) => meta.update((s) => pack == allPack ? s.unlocked = true : s.packs.add(pack)),
    pass: pass,
  )..listen();
  runApp(
    NaprotiApp(
      meta: meta,
      launcher: GameLauncher(tuning: defaultTuning, sound: sound),
      shop: shop,
    ),
  );
}

/// Locale of the device if there is a text table for it, else English.
String deviceLocale() {
  final code = ui.PlatformDispatcher.instance.locale.languageCode;
  return messageLocales.contains(code) ? code : 'en';
}

class NaprotiApp extends StatelessWidget {
  const NaprotiApp({super.key, required this.meta, required this.launcher, required this.shop});

  final MetaStore meta;
  final GameLauncher launcher;
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final locale = deviceLocale();
    return WidgetsApp(
      title: tr(locale, MessageKey.appTitle),
      color: const Color(Tokens.colorUiAccent),
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(
        fontFamily: KidFonts.baloo2,
        fontFamilyFallback: KidFonts.fallback,
        color: Color(Tokens.colorUiText),
        fontSize: Tokens.fontMd,
      ),
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
      navigatorObservers: [NaprotiNavigatorObserver(naprotiTelemetry)],
      home: Builder(
        builder: (context) => HomeScreen(
          tuning: defaultTuning,
          locale: locale,
          meta: meta,
          launcher: launcher,
          hasPass: shop.pass?.hasPass,
          onUnlock: (ctx, pack) async {
            final owned = (meta.state.unlocked, meta.state.packs.length, shop.hasPass);
            // With everything bought the page is only restore, rating and statistics: no offer.
            final offer = !meta.state.unlocked && !shop.hasPass;
            if (offer) Ol1nLiveOps.paywallView();
            await Navigator.of(ctx).push(
              PageRouteBuilder<void>(
                settings: const RouteSettings(name: '/shop'),
                pageBuilder: (c, _, _) => ShopScreen(
                  tuning: defaultTuning,
                  locale: locale,
                  shop: shop,
                  focus: pack,
                  guideArt: launcher.guideArt,
                  onBack: () => Navigator.of(c).pop(),
                  // The store page is a link out: behind the gate (specs/meta.md, Rodičovská brána).
                  onRate: () async {
                    if (await askParent(c, tuning: defaultTuning, locale: locale)) {
                      await Ol1nLiveOps.review.openStorePage();
                    }
                  },
                ),
              ),
            );
            // Left without buying: no review prompt for a while.
            if (offer && owned == (meta.state.unlocked, meta.state.packs.length, shop.hasPass)) Ol1nLiveOps.paywallClosed();
          },
          // The Galerie plays games too: no network while it is open (R9).
          onGallery: () => naprotiTelemetry.holdWhile(
            Navigator.of(context).push(
              PageRouteBuilder<void>(
                settings: const RouteSettings(name: '/gallery'),
                pageBuilder: (_, _, _) =>
                    Gallery(tuning: defaultTuning, locale: locale, sound: launcher.sound, launcher: launcher),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
