import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_kit/table_kit.dart';

class _Ear extends TableSound {
  final heard = <String>[];

  @override
  bool say(String key) {
    heard.add('say $key');
    return key == MessageKey.oveckyT1.key;
  }

  @override
  void babble(String voice, int seed) => heard.add('babble $voice');

  @override
  void play(String name) {}

  @override
  Future<void> useWorld(Map<String, Uint8List> sounds) async {}

  @override
  Future<void> useBabble(String voice, List<Uint8List> syllables) async {}

  @override
  void useVoice(Set<String>? keys, LineLoader? load) {}

  @override
  void dispose() {}
}

void main() {
  testWidgets('the guide speaks each new line once; without a recording it babbles', (tester) async {
    final ear = _Ear();
    Widget say(MessageKey k) => Directionality(
      textDirection: TextDirection.ltr,
      child: GuideSay(say: k, locale: 'cs', buttonDp: 48, sound: ear, voice: 'velky'),
    );
    await tester.pumpWidget(say(MessageKey.oveckyT1));
    expect(find.text(tr('cs', MessageKey.oveckyT1)), findsOneWidget);
    await tester.pumpWidget(say(MessageKey.oveckyT1)); // a rebuild does not repeat it
    await tester.pumpWidget(say(MessageKey.oveckyT2));
    expect(ear.heard, ['say ovecky_t1', 'say ovecky_t2', 'babble velky']);
  });

  testWidgets('without a voice GuideSay speaks with the guide of the scope', (tester) async {
    final ear = _Ear();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GuideScope(
          guide: const Guide(GuideId.bobr),
          voice: 'brucoun',
          child: GuideSay(say: MessageKey.oveckyT2, locale: 'en', buttonDp: 48, sound: ear),
        ),
      ),
    );
    expect(ear.heard, ['say ovecky_t2', 'babble brucoun']);
    expect(find.byType(GuideAvatar), findsOneWidget);
    expect(tester.widget<GuideAvatar>(find.byType(GuideAvatar)).guide, GuideId.bobr);
  });
}
