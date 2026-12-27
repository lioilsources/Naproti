// The checks every app copies from ol1n_telemetry (README "Testovací sada") plus the app's own hooks: screens,
// games at the table, purchases and the hold during play (R9).

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naproti/src/shop/packs.dart';
import 'package:naproti/src/shop/shop.dart';
import 'package:naproti/src/telemetry.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:ol1n_telemetry/testing.dart';
import 'package:shared_gen/shared_gen.dart';

import 'shop_test.dart' show FakeBackend;

/// The version in pubspec.yaml; release builds report the tag's version (PackageInfo).
final pubspecVersion = RegExp(
  r'^version:\s*([0-9.]+)',
  multiLine: true,
).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dictionary = naprotiDictionary(pubspecVersion);

  test('docs/telemetry.md lists exactly the dictionary', () {
    expect(telemetryDocProblems(dictionary, File('../docs/telemetry.md').readAsStringSync()), isEmpty);
  });

  test('no property is free text', () {
    expect(telemetryDictionaryProblems(dictionary), isEmpty);
  });

  test('app version matches pubspec.yaml', () {
    expect(telemetryVersionProblems(pubspecVersion, File('pubspec.yaml').readAsStringSync()), isEmpty);
  });

  test('the code sends only dictionary events, and every one of them', () {
    expect(telemetryTrackCallProblems(dictionary), isEmpty);
  });

  test('no key, no network', () async {
    expect(await telemetryNoKeyProblems(dictionary, pauseProps: () => {'games': 0}), isEmpty);
  }, skip: const bool.fromEnvironment('TELEMETRY_DEBUG'));

  test('off means nothing', () async {
    expect(await telemetryOffProblems(dictionary, pauseProps: () => {'games': 0}), isEmpty);
  });

  test('a build without a key does not start measuring', () async {
    Telemetry.resetForTest();
    await startTelemetry(
      appVersion: pubspecVersion,
      support: Directory.systemTemp,
      hadDataBefore: false,
      lang: () => 'en',
    );
    expect(Telemetry.isConfigured, isFalse);
  }, skip: const bool.fromEnvironment('TELEMETRY_DEBUG'));

  test('route names map to screens; the home route follows its step', () {
    final hooks = NaprotiTelemetry();
    final observer = NaprotiNavigatorObserver(hooks);
    for (final screen in screenRoutes.values) {
      expect(dictionary.screens, contains(screen));
    }
    for (final step in homeSteps) {
      expect(dictionary.screens, contains(step));
    }
    expect(observer.screenOfName('/shop'), 'shop');
    expect(observer.screenOfName('/nowhere'), 'other');
    hooks.homeScreen = 'worlds';
    final route = PageRouteBuilder<void>(
      settings: const RouteSettings(name: homeRoute),
      pageBuilder: (_, _, _) => const SizedBox(),
    );
    expect(observer.screenOf(route), 'worlds');
  });

  test('the network waits while a game is on the table', () async {
    final inner = FakeSink();
    var hold = true;
    final sink = HoldDuringPlaySink(inner, () => hold);
    final event = TelemetryEvent('app_open', const {}, DateTime.utc(2026, 12, 27), '0' * 32, 1);
    expect(await sink.send([event]), SinkResult.retry);
    expect(inner.batches, isEmpty);
    hold = false;
    expect(await sink.send([event]), SinkResult.sent);
    expect(inner.batches, hasLength(1));

    final hooks = NaprotiTelemetry();
    expect(hooks.holding, isFalse);
    final visit = hooks.holdWhile(Future<void>.delayed(const Duration(milliseconds: 10)));
    expect(hooks.holding, isTrue);
    await visit;
    expect(hooks.holding, isFalse);
  });

  group('app hooks', () {
    late NaprotiTelemetry hooks;

    setUp(() async {
      Telemetry.resetForTest();
      await Telemetry.init(
        app: telemetryApp,
        appVersion: pubspecVersion,
        dictionary: dictionary,
        store: MemoryTelemetryStore(),
        lang: () => 'en',
        pauseProps: () => {'games': 0},
        sink: FakeSink(),
        startTimer: false,
        observeLifecycle: false,
      );
      hooks = NaprotiTelemetry();
    });

    tearDown(Telemetry.resetForTest);

    List<String> names() => [for (final e in Telemetry.debugQueue) e.name];
    TelemetryEvent last(String name) => Telemetry.debugQueue.lastWhere((e) => e.name == name);

    void open({GameFrom from = GameFrom.home}) => hooks.tableOpened(
      game: GameId.dama,
      world: WorldId.ocean,
      vsGuide: true,
      from: from,
      tutorial: false,
      profiles: 1,
    );

    test('home steps are screens', () {
      hooks.homeStep('category');
      expect(Telemetry.debugScreen, 'category');
      hooks.homeStep('worlds');
      expect(last('screen_leave').props['screen'], 'category');
      expect(hooks.homeScreen, 'worlds');
    });

    test('a table with a game and a rematch played to the end activates once', () {
      open();
      hooks.gameFinished('b', vsGuide: true);
      hooks.gameFinished(null, vsGuide: true);
      hooks.tableClosed();

      final start = last('game_start').props;
      expect(start, containsPair('game', 'dama'));
      expect(start, containsPair('engine', 'board'));
      expect(start, containsPair('world', 'ocean'));
      expect(start, containsPair('vs_guide', true));
      expect(start, containsPair('from', 'home'));
      expect(start, containsPair('profiles', 1));
      expect(
        [for (final e in Telemetry.debugQueue.where((e) => e.name == 'game_result')) e.props['winner']],
        ['b', 'draw'],
      );
      expect(names().where((n) => n == 'activation'), hasLength(1));
      final end = last('game_end').props;
      expect(end, containsPair('result', 'finished'));
      expect(end, containsPair('games', 2));
      expect(hooks.games, 2);
    });

    test('leaving the table before the end is a quit, not an activation', () {
      open(from: GameFrom.lesson);
      hooks.tableClosed();
      // Closing twice ends nothing more; a result without a table is ignored.
      hooks.tableClosed();
      hooks.gameFinished('a', vsGuide: false);

      expect(last('game_start').props, containsPair('from', 'lesson'));
      expect(names().where((n) => n == 'game_end'), hasLength(1));
      expect(last('game_end').props, containsPair('result', 'quit'));
      expect(names(), isNot(contains('game_result')));
      expect(names(), isNot(contains('activation')));
    });

    test('a purchase is a flow that ends with the store answer', () async {
      final backend = FakeBackend();
      final shop = Shop(backend, unlocks: const Unlocks(), onOwned: (_) {})..listen();
      await shop.load();
      await shop.buy('board', from: 'locked');
      backend.send(productOf('board'), ShopEvent.owned);
      await Future<void>.delayed(Duration.zero);
      expect(last('purchase_start').props, containsPair('pack', 'board'));
      expect(last('purchase_start').props, containsPair('from', 'locked'));
      expect(last('purchase_end').props, containsPair('result', 'ok'));
      expect(last('purchase_end').props, containsPair('pack', 'board'));

      await shop.buy(allPack);
      backend.send(shop.unlocks.allProduct, ShopEvent.canceled);
      await Future<void>.delayed(Duration.zero);
      expect(last('purchase_start').props, containsPair('pack', 'all'));
      expect(last('purchase_end').props, containsPair('result', 'cancel'));

      await shop.buy('dice');
      backend.send(productOf('dice'), ShopEvent.failed);
      await Future<void>.delayed(Duration.zero);
      expect(last('purchase_end').props, containsPair('result', 'error'));
      expect(last('error_shown').props, containsPair('kind', 'purchase_failed'));
      shop.dispose();
    });

    test('a store without prices is an error the player sees', () async {
      final backend = FakeBackend()..available = false;
      final shop = Shop(backend, unlocks: const Unlocks(), onOwned: (_) {});
      await shop.load();
      expect(last('error_shown').props, containsPair('kind', 'store_unavailable'));
      shop.dispose();
    });
  });
}
