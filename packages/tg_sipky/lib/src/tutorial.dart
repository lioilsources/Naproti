import 'dart:collection';

import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'rules.dart';
import 'table_rules.dart';

/// The tutorial throws without scatter, so the guide's demo dart lands where the guide says.
SipkyV2Config sipkyTutorialConfig(TuningGamesSipky t) => SipkyV2Config.fromTuning(t, scatterA: 0, scatterB: 0);

/// Reads content/games/sipky/tutorial.yaml: setup `{turn, a, b}` (remaining scores), demo `{by, value, ring}`
/// (ring `bull|single|double|triple`, the point on the sector's centre line) or `{by, x, y}`, expect `{by}` (any
/// dart of that seat counts: a child's flick is never exact). Pure Dart.
class SipkyTutorial implements TutorialAdapter<SipkyV2State, SipkyV2Action> {
  SipkyTutorial(this.table, this.config, {this.seed = 1});

  final SipkyTable table;
  final SipkyV2Config config;
  final int seed;

  @override
  SipkyV2State setup(Map<String, Object> setup) {
    final s = table.start(config, seed);
    final turn = Seat.fromId(setup['turn'] as String? ?? 'a');
    final a = setup['a'] as int? ?? s.a, b = setup['b'] as int? ?? s.b;
    return s.copyWith(a: a, b: b, turn: turn, turnStart: turn == Seat.a ? a : b);
  }

  @override
  SipkyV2Action demo(Map<String, Object> demo, SipkyV2State s) {
    final by = Seat.fromId(demo['by'] as String);
    final ring = demo['ring'] as String?;
    if (ring == null) return SipkyV2Action(by, demo['x'] as int? ?? 0, demo['y'] as int? ?? 0);
    if (ring == 'bull') return SipkyV2Action(by, 0, 0);
    final r = switch (ring) {
      'double' => SipkyAim.double,
      'triple' => SipkyAim.triple,
      _ => SipkyAim.single,
    };
    final (x, y) = sipkyPointOn(demo['value'] as int, r);
    return SipkyV2Action(by, x, y);
  }

  @override
  bool matches(Map<String, Object> expect, SipkyV2Action action, SipkyV2State s) {
    if (action.by == null) return false;
    return expect['by'] == null || expect['by'] == action.by!.id;
  }

  /// Throws are continuous: the list holds the rules' sample, but [List.contains] accepts any dart of the seat to
  /// move (TutorialRun checks legality with `contains`).
  @override
  List<SipkyV2Action> legal(SipkyV2State s) {
    if (s.over) return const [];
    return _ShotList(table.legalActions(s, s.turn), (a) => a.by == s.turn);
  }

  @override
  SipkyV2State apply(SipkyV2State s, SipkyV2Action action) => table.apply(s, action);
}

/// A finite sample of continuous shots whose [contains] asks [isLegal] instead (the shot need not be in the sample).
class _ShotList<A> extends ListBase<A> {
  _ShotList(this.sample, this.isLegal);

  final List<A> sample;
  final bool Function(A action) isLegal;

  @override
  int get length => sample.length;

  @override
  set length(int n) => throw UnsupportedError('_ShotList is read-only');

  @override
  A operator [](int i) => sample[i];

  @override
  void operator []=(int i, A value) => throw UnsupportedError('_ShotList is read-only');

  @override
  bool contains(Object? element) => element is A && isLegal(element);
}
