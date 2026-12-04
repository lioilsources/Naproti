import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/gallery.dart';
import 'package:shared_gen/shared_gen.dart';

void main() {
  testWidgets('Gallery lists all 50 catalog games, only playable ones open', (tester) async {
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(s, b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        home: Gallery(tuning: defaultTuning, locale: 'cs'),
      ),
    );
    expect(gameCatalog, hasLength(50));
    expect(find.text(tr('cs', MessageKey.gameDama)), findsOneWidget);
    expect(find.text(tr('cs', MessageKey.gamePexeso)), findsOneWidget);
    // Fér hra per seat and the comments switch (M5, specs/table.md 4.9, specs/guides.md).
    expect(find.byKey(const ValueKey('fair-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('fair-b')), findsOneWidget);
    expect(find.text(tr('cs', MessageKey.galleryComments)), findsOneWidget);
    expect(playableGames.keys.toSet(), {
      GameId.dama,
      GameId.pexeso,
      GameId.kostky,
      GameId.ovecky,
      GameId.hokej,
      GameId.ctyri,
      GameId.reversi,
      GameId.mlyn,
      GameId.piskvorky,
      GameId.sirky,
      GameId.mankala,
      GameId.halma,
      GameId.clovece,
      GameId.zebriky,
      GameId.sneci,
      GameId.sachy,
      GameId.tecky,
      GameId.vrhcaby,
      GameId.zajic,
      GameId.prebijena,
      GameId.desetitisic,
      GameId.prase,
      GameId.placacka,
      GameId.postreh,
      GameId.pretahovana,
      GameId.posuvne,
      GameId.trefa,
      GameId.krabicka,
      GameId.rychlik,
      GameId.petr,
      GameId.prsi,
      GameId.kvarteto,
      GameId.machacek,
      GameId.domino,
      GameId.kulicky,
      GameId.cara,
      GameId.kulecnik,
      GameId.krtek,
      GameId.sipky,
      GameId.minigolf,
      GameId.had,
      GameId.bowling,
      GameId.pinkani,
      GameId.soupana,
      GameId.blechy,
      GameId.knofliky,
      GameId.kdodriv,
      GameId.plechovky,
      GameId.rybky,
      GameId.petanque,
    });
  });

  test('every game and world has a name in every locale', () {
    for (final loc in messageLocales) {
      for (final g in GameId.values) {
        final key = MessageKey.values.byName('game${g.id[0].toUpperCase()}${g.id.substring(1)}');
        expect(tr(loc, key), isNotEmpty);
      }
      for (final w in WorldId.values) {
        expect(MessageKey.values.byName('world${w.id[0].toUpperCase()}${w.id.substring(1)}'), isNotNull);
      }
    }
  });
}
