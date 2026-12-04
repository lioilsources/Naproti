/// Trefa config, specs/games/trefa.md "Config". Pure Dart: no Flutter here (a test checks it).
library;

class TrefaConfig {
  TrefaConfig({
    this.goal = 5,
    this.maxDice = 3,
    this.targetMin = 2,
    this.targetMax = 30,
    this.pool = const [4, 6, 8, 10, 12, 20],
    this.maxRounds = 20,
    this.aiErrorPct = const [100, 45, 20, 8, 0],
    this.aiAwareLevel = 3,
    this.extraRolls = const [0, 0],
  }) {
    if (goal < 1) throw ArgumentError.value(goal, 'goal');
    if (maxDice < 1 || maxDice > pool.length) throw ArgumentError.value(maxDice, 'maxDice');
    if (targetMin < 1 || targetMax < targetMin) throw ArgumentError.value(targetMax, 'targetMax');
    for (var i = 0; i < pool.length; i++) {
      if (pool[i] < 2 || (i > 0 && pool[i] <= pool[i - 1])) throw ArgumentError.value(pool, 'pool', 'ascending');
    }
    if (maxRounds < 1) throw ArgumentError.value(maxRounds, 'maxRounds');
    if (aiErrorPct.length != 5) throw ArgumentError.value(aiErrorPct, 'aiErrorPct', 'five levels');
    if (extraRolls.length != 2 || extraRolls.any((n) => n < 0)) {
      throw ArgumentError.value(extraRolls, 'extraRolls', 'two counts ≥ 0');
    }
  }

  factory TrefaConfig.fromJson(Map<String, Object?> j) {
    final d = TrefaConfig();
    return TrefaConfig(
      goal: j['goal'] as int? ?? d.goal,
      maxDice: j['maxDice'] as int? ?? d.maxDice,
      targetMin: j['targetMin'] as int? ?? d.targetMin,
      targetMax: j['targetMax'] as int? ?? d.targetMax,
      pool: (j['pool'] as List?)?.cast<int>() ?? d.pool,
      maxRounds: j['maxRounds'] as int? ?? d.maxRounds,
      aiErrorPct: (j['aiErrorPct'] as List?)?.cast<int>() ?? d.aiErrorPct,
      aiAwareLevel: j['aiAwareLevel'] as int? ?? d.aiAwareLevel,
      extraRolls: (j['extraRolls'] as List?)?.cast<int>() ?? d.extraRolls,
    );
  }

  final int goal, maxDice, targetMin, targetMax, maxRounds, aiAwareLevel;
  final List<int> pool, aiErrorPct;

  /// Fair play (8.4, version 2): extra throws of seat A and B per roll; the throw nearest the target counts.
  final List<int> extraRolls;

  int get targetSpan => targetMax - targetMin + 1;

  Map<String, Object?> toJson() => {
    'goal': goal,
    'maxDice': maxDice,
    'targetMin': targetMin,
    'targetMax': targetMax,
    'pool': pool,
    'maxRounds': maxRounds,
    'aiErrorPct': aiErrorPct,
    'aiAwareLevel': aiAwareLevel,
    'extraRolls': extraRolls,
  };
}
