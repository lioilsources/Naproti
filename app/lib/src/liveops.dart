import 'dart:convert';
import 'dart:io';

import 'package:ol1n_liveops/ol1n_liveops.dart';

/// The app id in StoreMetrics `apps.yaml`.
const liveOpsApp = 'naproti';

/// The numeric App Store id for the store page on iOS. Android opens the Play page by package name.
const appStoreId = '6841283987';

/// As in `apps.yaml`: children play, so the package never shows the review dialog by itself (specs/meta.md,
/// Hodnocení). Only the row behind the parental gate leads to the store.
const liveOpsKids = true;

/// The app's main action (specs/meta.md, Hodnocení).
const coreAction = 'game_finished';

/// The package's few values in one small JSON file next to `meta.json`; never leaves the device.
class FileLiveOpsStore implements LiveOpsStore {
  FileLiveOpsStore(this.file);

  final File file;
  Map<String, String>? _values;

  Future<Map<String, String>> _load() async {
    final v = _values;
    if (v != null) return v;
    var read = <String, String>{};
    try {
      if (await file.exists()) {
        read = (jsonDecode(await file.readAsString()) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
      }
    } catch (_) {
      // A broken file starts over; the package treats every value as optional.
    }
    return _values = read;
  }

  Future<void> _save(Map<String, String> v) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(v));
    await tmp.rename(file.path);
  }

  @override
  Future<String?> read(String key) async => (await _load())[key];

  @override
  Future<void> write(String key, String value) async {
    final v = await _load();
    v[key] = value;
    await _save(v);
  }

  @override
  Future<void> remove(String key) async {
    final v = await _load();
    if (v.remove(key) != null) await _save(v);
  }
}

/// A game ended at the home table: counts as the core action; with [liveOpsKids] the package never asks for a
/// review here.
ReviewVerdict gameFinished() {
  Ol1nLiveOps.coreAction(coreAction);
  return Ol1nLiveOps.review.happyMoment(coreAction);
}
