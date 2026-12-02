import 'dart:ui' as ui;

import 'package:cute_kid_fonts/cute_kid_fonts.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_kit/table_kit.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'src/audio.dart';
import 'src/gallery.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TableDevice.enter();
  await WakelockPlus.enable();
  final sound = await SoloudSound.start(defaultTuning.sound);
  await loadVoices(sound, deviceLocale());
  runApp(NaprotiApp(sound: sound));
}

/// Locale of the device if there is a text table for it, else English.
String deviceLocale() {
  final code = ui.PlatformDispatcher.instance.locale.languageCode;
  return messageLocales.contains(code) ? code : 'en';
}

class NaprotiApp extends StatelessWidget {
  const NaprotiApp({super.key, this.sound = const SilentSound()});

  final TableSound sound;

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
      home: Gallery(tuning: defaultTuning, locale: locale, sound: sound),
    );
  }
}
