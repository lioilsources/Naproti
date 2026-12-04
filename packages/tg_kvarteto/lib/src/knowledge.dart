import 'package:table_api/table_api.dart';

/// What a seat can know about the other hand from its own view (specs/games/kvarteto.md, AI). Pure Dart, integers.
class KvartetoKnowledge {
  KvartetoKnowledge._(this.mine, this.has, this.lacks, this.interest, this.unknown, this.otherCount);

  /// Builds from `view(state, seat)` only, remembering the last [memory] public asks.
  factory KvartetoKnowledge.fromView(Map<String, Object?> view, Seat seat, int memory) {
    final hands = view['hands'] as Map<String, Object?>;
    final mine = (hands[seat.id] as List).cast<int>().toSet();
    final otherCount = (hands[seat.other.id] as List).length;
    final laid = view['laid'] as Map<String, Object?>;
    final gone = {for (final l in laid.values) ...(l as List).cast<int>()};
    final asks = (view['asks'] as List).cast<Map<String, Object?>>();
    final has = <int>{}, lacks = <int>{}, interest = <int>{};
    for (final k in asks.skip(asks.length - memory.clamp(0, asks.length))) {
      final card = k['card'] as int, got = k['got'] as bool;
      if (k['by'] == seat.id) {
        got ? has.remove(card) : lacks.add(card);
      } else {
        interest.add(card ~/ 4);
        if (got) {
          has.add(card);
          lacks.remove(card);
        }
      }
    }
    bool live(int c) => !gone.contains(c ~/ 4) && !mine.contains(c);
    final quartets = view['quartets'] as int;
    return KvartetoKnowledge._(
      mine,
      has.where(live).toSet(),
      lacks.where(live).toSet(),
      interest.where((q) => !gone.contains(q)).toSet(),
      [
        for (var c = 0; c < quartets * 4; c++)
          if (live(c)) c,
      ],
      otherCount,
    );
  }

  final Set<int> mine;

  /// Cards the other seat surely holds (it got them from this seat).
  final Set<int> has;

  /// Cards the other seat did not have when this seat asked.
  final Set<int> lacks;

  /// Quartets the other seat asked about (it holds some card of them).
  final Set<int> interest;

  /// Cards neither in this hand nor laid down: in the other hand or the stock.
  final List<int> unknown;
  final int otherCount;

  /// Chance in ‰ that the other seat holds [card].
  int chance(int card) {
    if (has.contains(card)) return 1000;
    final free = unknown.length - has.length;
    var p = free <= 0 ? 0 : 1000 * (otherCount - has.length).clamp(0, free) ~/ free;
    final q = card ~/ 4;
    if (interest.contains(q) && !has.any((c) => c ~/ 4 == q)) {
      final open = unknown.where((c) => c ~/ 4 == q && !lacks.contains(c)).length;
      if (open > 0 && 1000 ~/ open > p) p = 1000 ~/ open;
    }
    if (lacks.contains(card)) p ~/= 4;
    return p;
  }

  /// How good asking for [card] looks (AI and hints): the chance, more when it fills a quartet further.
  int score(int card) {
    final q = card ~/ 4;
    return chance(card) * (4 + mine.where((c) => c ~/ 4 == q).length) ~/ 4;
  }
}
