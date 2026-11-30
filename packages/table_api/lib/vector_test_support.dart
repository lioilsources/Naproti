/// Vector checks for game packages: `package:table_api/vector_test_support.dart` (uses dart:io).
library;

import 'dart:convert';
import 'dart:io';

import 'table_api.dart';

/// Repo root seen from a package directory (tests run in `packages/<name>`).
const repoRoot = '../..';

/// True when `NAPROTI_RECORD=1`: vector tests rewrite states, events and results instead of comparing.
bool get recording => Platform.environment['NAPROTI_RECORD'] == '1';

Map<String, Object?> readVectors(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

/// Replays every case of `vectors/<id>.json` with contract v2; returns mismatches (empty = pass).
/// While [recording], the file is rewritten from the replay and the list is empty.
List<String> checkTableVectors<S, A, R extends TableResult>(TableRules<S, A, R> rules, {String root = repoRoot}) {
  final path = '$root/vectors/${rules.id}.json';
  final v = readVectors(path);
  final errors = <String>[];
  if (v['specVersion'] != rules.specVersion) errors.add('specVersion ${v['specVersion']} != ${rules.specVersion}');
  for (final c in (v['cases'] as List).cast<Map<String, Object?>>()) {
    final got = replayTable(rules, c);
    final steps = (c['steps'] as List).cast<Map<String, Object?>>();
    if (recording) {
      for (var i = 0; i < steps.length; i++) {
        steps[i]['state'] = got.states[i];
        steps[i]['events'] = got.events[i];
      }
      c['result'] = got.result;
      continue;
    }
    for (var i = 0; i < steps.length; i++) {
      if (canonical(got.states[i]) != canonical(steps[i]['state'])) {
        errors.add('${c['name']} step $i state: ${canonical(got.states[i])} != ${canonical(steps[i]['state'])}');
        break;
      }
      if (canonical(got.events[i]) != canonical(steps[i]['events'] ?? const [])) {
        errors.add('${c['name']} step $i events: ${canonical(got.events[i])} != ${canonical(steps[i]['events'])}');
        break;
      }
    }
    if (canonical(got.result) != canonical(c['result'])) {
      errors.add('${c['name']} result: ${canonical(got.result)} != ${canonical(c['result'])}');
    }
  }
  if (recording) {
    v['specVersion'] = rules.specVersion;
    File(path).writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(v)}\n');
  }
  return errors;
}

/// Replays `vectors/gtt/<id>.json` through an adapter; [replay] returns GTT-shaped states and result.
/// These files are never re-recorded: they prove the vendored rules still behave as in GTT (6.3).
List<String> checkGttVectors(
  String id,
  ({List<Map<String, Object?>> states, Map<String, Object?>? result}) Function(Map<String, Object?> testCase) replay, {
  String root = repoRoot,
}) {
  final v = readVectors('$root/vectors/gtt/$id.json');
  final errors = <String>[];
  for (final c in (v['cases'] as List).cast<Map<String, Object?>>()) {
    final got = replay(c);
    final steps = (c['steps'] as List).cast<Map<String, Object?>>();
    for (var i = 0; i < steps.length; i++) {
      if (canonical(got.states[i]) != canonical(steps[i]['state'])) {
        errors.add('${c['name']} step $i: ${canonical(got.states[i])} != ${canonical(steps[i]['state'])}');
        break;
      }
    }
    if (canonical(got.result) != canonical(c['result'])) {
      errors.add('${c['name']} result: ${canonical(got.result)} != ${canonical(c['result'])}');
    }
  }
  return errors;
}
