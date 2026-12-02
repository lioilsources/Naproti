import 'package:figure_kit/figure_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin_kit/skin_kit.dart';

/// The bundled Farma pack (packs.lock → pack-farma-1-2x) opens from the asset bundle: every pubspec asset
/// directory is listed, every figure of both teams is L1 and the board and props slots load.
void main() {
  testWidgets('bundled Farma pack loads figures, portraits and slots', (tester) async {
    await tester.runAsync(() async {
      final skin = await Skin.open('farma', AssetPackSource('assets/packs/farma'));
      expect(skin.pack.id, 'farma');
      for (final team in [0, 1]) {
        for (final role in [Role.pawn, Role.runner, Role.heavy, Role.sage, Role.queen, Role.king]) {
          expect(skin.figureTier(team, role), isNot(FigureTier.l0), reason: 'team $team $role');
          expect(await skin.figure(team, role), isNotNull, reason: 'figure $team $role');
          expect(await skin.portrait(team, role), isNotNull, reason: 'portrait $team $role');
        }
      }
      for (final slot in skin.pack.slots.keys.where((k) => k.startsWith('board.') || k.startsWith('props.'))) {
        expect(await skin.image(slot), isNotNull, reason: slot);
      }
      expect(skin.pack.slots.keys.where((k) => k.startsWith('board.')), isNotEmpty);
      final sounds = await skin.sounds();
      for (final name in ['place', 'capture', 'roll', 'win', 'seesaw', 'flip', 'goal']) {
        expect(sounds[name], isNotNull, reason: 'audio.$name');
      }
    });
  });

  testWidgets('bundled guide voices cover the guide lines', (tester) async {
    await tester.runAsync(() async {
      for (final lang in ['cs', 'en']) {
        final voice = await VoicePack.open(AssetPackSource('assets/packs/voice-$lang'));
        expect(voice, isNotNull, reason: lang);
        expect(voice!.lang, lang);
        for (final key in ['hintGeneric', 'tutorialDone', 'ovecky_t1']) {
          expect(voice.has(key), isTrue, reason: '$lang $key');
          expect(await voice.line(key), isNotNull, reason: '$lang $key');
        }
      }
    });
  });
}
