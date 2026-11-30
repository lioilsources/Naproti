import 'package:flutter/services.dart';

/// The device as a table (specs/table.md 4.6): portrait lock and full screen with sticky immersive
/// mode, so edge swipes where the players' hands rest do not leave the app. iOS edge-gesture
/// deferral lives in the app's native view controller.
abstract final class TableDevice {
  static Future<void> enter() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  static Future<void> leave() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}
