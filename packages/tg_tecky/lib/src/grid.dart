/// Edge and box indexing of an n × n Tečky board (specs/games/tecky.md "Stav"). Pure Dart.
class TeckyGrid {
  TeckyGrid._(this.n)
    : edgeCount = 2 * n * (n + 1),
      boxEdges = List.generate(n * n, (b) {
        final r = b ~/ n, c = b % n;
        return [r * n + c, (r + 1) * n + c, n * (n + 1) + r * (n + 1) + c, n * (n + 1) + r * (n + 1) + c + 1];
      }) {
    edgeBoxes = List.generate(edgeCount, (_) => <int>[]);
    for (var b = 0; b < n * n; b++) {
      for (final e in boxEdges[b]) {
        edgeBoxes[e].add(b);
      }
    }
  }

  static final Map<int, TeckyGrid> _cache = {};

  factory TeckyGrid(int n) => _cache.putIfAbsent(n, () => TeckyGrid._(n));

  /// Boxes per side.
  final int n;
  final int edgeCount;

  /// The four sides of each box: top, bottom, left, right.
  final List<List<int>> boxEdges;

  /// The one or two boxes next to each edge, ascending.
  late final List<List<int>> edgeBoxes;

  int get boxCount => n * n;
  bool isHorizontal(int e) => e < n * (n + 1);

  /// The two dots an edge joins, as (row, col) of the dot grid ((n + 1)²).
  ((int, int), (int, int)) dots(int e) {
    if (isHorizontal(e)) {
      final r = e ~/ n, c = e % n;
      return ((r, c), (r, c + 1));
    }
    final v = e - n * (n + 1);
    final r = v ~/ (n + 1), c = v % (n + 1);
    return ((r, c), (r + 1, c));
  }

  /// Drawn sides of [box] when [drawn] tells whether an edge is drawn.
  int sides(int box, bool Function(int e) drawn) {
    var k = 0;
    for (final e in boxEdges[box]) {
      if (drawn(e)) k++;
    }
    return k;
  }
}
