import 'package:skin_kit/skin_kit.dart';
import 'package:sound_kit/sound_kit.dart';

/// The guide's voice for [locale] (`assets/packs/voice-<locale>`, 8.5) and the babble syllables of pack-guides
/// (`assets/packs/guides`, 7.4). Whatever is missing stays a placeholder: bubble text and babble made by code.
Future<void> loadVoices(TableSound sound, String locale) async {
  final voice = await VoicePack.open(AssetPackSource('assets/packs/voice-$locale'));
  sound.useVoice(voice?.lines.keys.toSet(), voice?.line);
  final guides = await Skin.open('guides', AssetPackSource('assets/packs/guides'));
  for (final v in guides.pack.babble.keys) {
    await sound.useBabble(v, await guides.babble(v));
  }
  guides.dispose();
}

/// The world's own sounds replace the placeholders while its games run (9.2 `audio`).
Future<void> useWorldSounds(TableSound sound, Skin skin) async => sound.useWorld(await skin.sounds());
