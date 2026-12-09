import 'dart:convert';
import 'dart:io';

import 'package:shared_gen/shared_gen.dart';

import 'meta_state.dart';

/// meta.json in `<app support>/meta/` (specs/meta.md, Úložiště): atomic writes, a broken file moves to
/// `meta.json.bad`, a newer version is left untouched and the app runs on an in-memory state.
class MetaStore {
  MetaStore._(this.dir, this.state, {required this.readOnly});

  static const fileName = 'meta.json';

  /// Opens the store in [dir] (created when missing).
  static Future<MetaStore> open(Directory dir, {Tuning? tuning}) async {
    final max = (tuning ?? defaultTuning).meta.maxProfiles;
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    if (!await file.exists()) return MetaStore._(dir, MetaState(maxProfiles: max), readOnly: false);
    Object? json;
    try {
      json = jsonDecode(await file.readAsString());
    } on FormatException {
      return _broken(dir, file, max);
    }
    final version = json is Map ? json['version'] : null;
    if (version is int && version > MetaState.version) {
      return MetaStore._(dir, MetaState(maxProfiles: max), readOnly: true);
    }
    if (version != MetaState.version) return _broken(dir, file, max);
    try {
      return MetaStore._(dir, MetaState.fromJson(json, maxProfiles: max), readOnly: false);
    } on FormatException {
      return _broken(dir, file, max);
    }
  }

  static Future<MetaStore> _broken(Directory dir, File file, int max) async {
    await file.rename('${file.path}.bad');
    return MetaStore._(dir, MetaState(maxProfiles: max), readOnly: false);
  }

  final Directory dir;
  final MetaState state;

  /// True when meta.json comes from a newer app version: nothing is written so its data survives.
  final bool readOnly;

  Future<void> _pending = Future.value();

  /// Applies [change] to the state and saves it; saves run one after another.
  Future<T> update<T>(T Function(MetaState s) change) {
    final result = change(state);
    final json = const JsonEncoder.withIndent('  ').convert(state.toJson());
    _pending = _pending.then((_) => _write(json));
    return _pending.then((_) => result);
  }

  Future<void> _write(String json) async {
    if (readOnly) return;
    final tmp = File('${dir.path}/$fileName.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename('${dir.path}/$fileName');
  }
}
