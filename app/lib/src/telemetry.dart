import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:shared_gen/shared_gen.dart';

import 'liveops.dart';
import 'shop/packs.dart';

/// The app id in StoreMetrics `apps.yaml` (the same as LiveOps).
const telemetryApp = liveOpsApp;

/// Tester build: `--dart-define=TESTER=true`.
const testerBuild = bool.fromEnvironment('TESTER');

/// Steps of the home screen, reported as screens: who plays → kind of game → game → world, or the tournament.
const homeSteps = ['players', 'category', 'games', 'worlds', 'tournament', 'standings'];

/// Route names of the pushed screens; the home route reports its step.
const homeRoute = '/';
const gameRoute = '/game';
const screenRoutes = {
  homeRoute: 'players',
  gameRoute: 'game',
  '/rules': 'rules',
  '/album': 'album',
  '/profile': 'profile',
  '/shop': 'shop',
  '/gate': 'gate',
  '/gallery': 'gallery',
};

/// Where a game at the table was started from.
enum GameFrom { home, tournament, lesson }

/// Packs of the shop as `purchase_start.pack`: one by one, or everything.
Set<String> get purchasePacks => {...shopPacks, allPack};

/// The one event dictionary of Naproti, mirrored in `docs/telemetry.md`. The version comes from the build (the
/// release workflow sets it from the tag), so the dictionary is made at start.
TelemetryDictionary naprotiDictionary(String appVersion) => TelemetryDictionary(
  appVersion: appVersion,
  languages: {...messageLocales},
  screens: {...homeSteps, ...screenRoutes.values},
  features: {'album', 'rules', 'rules_in_game', 'lesson', 'tournament', 'profile_add', 'restore'},
  errorKinds: {'store_unavailable', 'purchase_failed', 'download_failed'},
  lockedTargets: {...shopPacks},
  sessionPause: {'games': const IntProp(100000)},
  events: {
    ...TelemetryDictionary.liveOps(coreActions: {coreAction}, moments: {coreAction}),
    ...TelemetryDictionary.flow(
      'game',
      results: {'finished', 'quit'},
      start: {
        'game': EnumProp({for (final g in GameId.values) g.id}),
        'engine': EnumProp({for (final e in EngineId.values) e.id}),
        'world': EnumProp({for (final w in WorldId.values) w.id}),
        'vs_guide': const BoolProp(),
        'from': EnumProp({for (final f in GameFrom.values) f.name}),
        'tutorial': const BoolProp(),
        'profiles': const IntProp(2),
      },
      end: {
        'game': EnumProp({for (final g in GameId.values) g.id}),
        'games': const IntProp(1000),
      },
    ),
    'game_result': {
      'game': EnumProp({for (final g in GameId.values) g.id}),
      'winner': const EnumProp({'a', 'b', 'draw'}),
      'vs_guide': const BoolProp(),
    },
    ...TelemetryDictionary.flow(
      'download',
      start: {
        'world': EnumProp({for (final w in WorldId.values) w.id}),
      },
      end: {
        'world': EnumProp({for (final w in WorldId.values) w.id}),
      },
    ),
    ...TelemetryDictionary.flow(
      'purchase',
      results: {'pending'},
      start: {
        'pack': EnumProp(purchasePacks),
        'from': const EnumProp({'locked', 'shop'}),
      },
      end: {'pack': EnumProp(purchasePacks)},
    ),
  },
);

/// The few keys the package keeps, one small file each in `<app support>/telemetry/`.
TelemetryStore telemetryStore(Directory support) => FileTelemetryStore('${support.path}/telemetry');

/// No network during a game (R9): while [hold] says so, every batch waits in the queue for the next try.
class HoldDuringPlaySink implements TelemetrySink {
  HoldDuringPlaySink(this.inner, this.hold);

  final TelemetrySink inner;
  final bool Function() hold;

  @override
  Future<SinkResult> send(List<TelemetryEvent> batch) async => hold() ? SinkResult.retry : inner.send(batch);
}

/// Turns home steps, games at the table and the game's results into events. Measuring never steers the app:
/// nothing here is read back by it.
class NaprotiTelemetry {
  /// The home screen's step as last reported.
  String homeScreen = homeSteps.first;

  /// Games played to the end since the app was launched (sent with `session_pause`).
  int games = 0;

  int _holds = 0;
  TelemetryFlow? _table;
  GameId? _game;
  int _finished = 0;

  /// A game (or the Galerie, which plays them too) is on screen: nothing is sent meanwhile.
  bool get holding => _holds > 0;

  /// Holds the network until [visit] completes (the route was popped).
  Future<T> holdWhile<T>(Future<T> visit) async {
    _holds++;
    try {
      return await visit;
    } finally {
      _holds--;
    }
  }

  /// The home screen moved to [step] (one of [homeSteps]) while on top.
  void homeStep(String step) {
    homeScreen = step;
    Telemetry.screen(step);
  }

  /// A game was set on the table from home.
  void tableOpened({
    required GameId game,
    required WorldId world,
    required bool vsGuide,
    required GameFrom from,
    required bool tutorial,
    required int profiles,
  }) {
    _table?.end('quit', _endProps());
    _game = game;
    _finished = 0;
    _table = Telemetry.flow(
      'game',
      {
        'game': game.id,
        'engine': gameCatalog[game]!.engine.id,
        'world': world.id,
        'vs_guide': vsGuide,
        'from': from.name,
        'tutorial': tutorial,
        'profiles': profiles.clamp(0, 2),
      },
      // A table left in the background ends with these if the app never comes back.
      _endProps,
    );
  }

  /// A game at the table was played to the end; [winner] is `a`, `b` or null for a draw. A rematch at the same
  /// table is another one.
  void gameFinished(String? winner, {required bool vsGuide}) {
    final game = _game;
    if (game == null) return;
    _finished++;
    games++;
    Telemetry.track('game_result', {'game': game.id, 'winner': winner ?? 'draw', 'vs_guide': vsGuide});
    // The first game played to the end is the first real use (once per install, the package keeps it).
    Telemetry.activation();
  }

  /// The table was left.
  void tableClosed() {
    final table = _table;
    _table = null;
    if (table != null && !table.ended) table.end(_finished > 0 ? 'finished' : 'quit', _endProps());
    _game = null;
  }

  Map<String, Object> _endProps() => {if (_game != null) 'game': _game!.id, 'games': _finished.clamp(0, 1000)};
}

/// The app's hooks, one per process.
final naprotiTelemetry = NaprotiTelemetry();

/// Screens from route names; the home route reports its step.
class NaprotiNavigatorObserver extends TelemetryNavigatorObserver {
  NaprotiNavigatorObserver(this.telemetry) : super(screenRoutes);

  final NaprotiTelemetry telemetry;

  @override
  String screenOf(Route<dynamic> route) =>
      route.settings.name == homeRoute ? telemetry.homeScreen : super.screenOf(route);
}

/// Starts measuring (docs/telemetry.md). Not awaited by the app: nothing waits on it, and a build without
/// `TELEMETRY_KEY` and `TELEMETRY_HOST` does nothing at all.
Future<void> startTelemetry({
  required String appVersion,
  required Directory support,
  required bool hadDataBefore,
  required String Function() lang,
}) {
  final inner = Telemetry.defaultSink(telemetryApp);
  if (inner == null) return Future.value();
  return Telemetry.init(
    app: telemetryApp,
    appVersion: appVersion,
    dictionary: naprotiDictionary(appVersion),
    store: telemetryStore(support),
    lang: lang,
    tester: testerBuild,
    hadDataBefore: () => hadDataBefore,
    pauseProps: () => {'games': naprotiTelemetry.games.clamp(0, 100000)},
    sink: HoldDuringPlaySink(inner, () => naprotiTelemetry.holding),
  );
}
