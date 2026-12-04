/// Exact expectation over tile subsets for Zavři krabičku (specs/games/krabicka.md "AI"). Integers only:
/// values are the expected standing sum at the end of the turn in fixed point ×[scale].
class KrabickaDp {
  KrabickaDp._(this.tiles, this.dice, this.oneDie) {
    final size = 1 << tiles;
    _sum = List.filled(size, 0);
    for (var m = 1; m < size; m++) {
      final low = m & -m;
      _sum[m] = _sum[m ^ low] + low.bitLength;
    }
    _dist = {for (var n = 1; n <= dice.length; n++) n: _distribution(dice.take(n).toList())};
    _after = List.filled(size * 13, -1);
    _value = List.filled(size, 0);
    // Removing tiles makes the mask smaller, so increasing masks see their successors done.
    for (var m = 1; m < size; m++) {
      for (var sub = m; sub > 0; sub = (sub - 1) & m) {
        final r = _sum[sub];
        if (r > 12) continue;
        final v = _value[m ^ sub];
        final i = m * 13 + r;
        if (_after[i] < 0 || v < _after[i]) _after[i] = v;
      }
      var best = -1;
      for (final n in rolls(m)) {
        final v = rollValue(m, n);
        if (best < 0 || v < best) best = v;
      }
      _value[m] = best;
    }
  }

  static const scale = 1024;
  static final Map<String, KrabickaDp> _cache = {};

  /// The table of one config, computed once (at most 2^12 masks, 3^12 submask steps).
  static KrabickaDp of(int tiles, List<int> dice, bool oneDie) =>
      _cache.putIfAbsent('$tiles/${dice.join(',')}/$oneDie', () => KrabickaDp._(tiles, dice, oneDie));

  final int tiles;
  final List<int> dice;
  final bool oneDie;
  late final List<int> _sum, _after, _value;
  late final Map<int, List<int>> _dist;

  /// Ways to roll each sum 0..12 with the dice [faces].
  static List<int> _distribution(List<int> faces) {
    var d = List.filled(13, 0)..[0] = 1;
    for (final f in faces) {
      final n = List.filled(13, 0);
      for (var s = 0; s <= 12; s++) {
        if (d[s] == 0) continue;
        for (var x = 1; x <= f && s + x <= 12; x++) {
          n[s + x] += d[s];
        }
      }
      d = n;
    }
    return d;
  }

  /// Dice counts a seat may throw with standing tiles [mask].
  List<int> rolls(int mask) => [dice.length, if (oneDie && dice.length == 2 && mask >> dice[0] == 0) 1];

  /// E of standing tiles [mask] before a roll; 0 when the box is shut.
  int value(int mask) => _value[mask];

  /// E of throwing [n] dice with standing tiles [mask].
  int rollValue(int mask, int n) {
    final d = _dist[n]!;
    var total = 0, ways = 0;
    for (var r = 0; r <= 12; r++) {
      if (d[r] == 0) continue;
      final after = _after[mask * 13 + r];
      total += d[r] * (after < 0 ? _sum[mask] * scale : after);
      ways += d[r];
    }
    return total ~/ ways;
  }
}
