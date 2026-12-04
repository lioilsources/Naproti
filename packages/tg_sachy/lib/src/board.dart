/// Chess position and move generation for specs/games/sachy.md. Pure Dart: no Flutter here.
library;

const pawn = 1, knight = 2, bishop = 3, rook = 4, queen = 5, king = 6;

/// Castling rights as bits, in the order of the `castle` string `KQkq`.
const castleAK = 1, castleAQ = 2, castleBK = 4, castleBQ = 8;

const _chars = '.PNBRQK';
const _castleChars = 'KQkq';

/// `P` → 1 (seat A), `p` → −1 (seat B), `.` → 0.
int pieceOf(String ch) {
  if (ch == '.') return 0;
  final up = ch.toUpperCase();
  final k = _chars.indexOf(up);
  if (k <= 0) throw ArgumentError('piece $ch');
  return ch == up ? k : -k;
}

String charOf(int p) => p == 0 ? '.' : (p > 0 ? _chars[p] : _chars[-p].toLowerCase());

String castleToString(int c) {
  final s = StringBuffer();
  for (var i = 0; i < 4; i++) {
    if (c & (1 << i) != 0) s.write(_castleChars[i]);
  }
  return s.isEmpty ? '-' : s.toString();
}

int castleFromString(String s) {
  var c = 0;
  for (var i = 0; i < 4; i++) {
    if (s.contains(_castleChars[i])) c |= 1 << i;
  }
  return c;
}

/// A move as one int: `from << 8 | to`. Sorting the ints orders by from, then to.
int mv(int from, int to) => from << 8 | to;
int mvFrom(int m) => m >> 8;
int mvTo(int m) => m & 0xFF;

const _knightSteps = [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)];
const _diag = [(-1, -1), (-1, 1), (1, -1), (1, 1)];
const _ortho = [(-1, 0), (0, -1), (0, 1), (1, 0)];
const _around = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)];

/// One position: [w] × [h] squares by rows from seat B's edge; [side] +1 = A to move, −1 = B.
/// [full] = the 8 × 8 game with the pawn double step and castling (the junior board has neither).
class Pos {
  const Pos(this.w, this.h, this.sq, this.side, this.castle, this.ep, this.half, {required this.full});

  final int w, h;
  final List<int> sq;
  final int side, castle, ep, half;
  final bool full;

  int at(int r, int c) => r < 0 || c < 0 || r >= h || c >= w ? -1 : r * w + c;

  int kingOf(int s) => sq.indexOf(s * king);

  /// True when square [s] is attacked by side [by] (+1 A, −1 B).
  bool attacked(int s, int by) {
    final r = s ~/ w, c = s % w;
    // An A pawn attacks upwards, so it stands one row below the square (and a B pawn one row above).
    for (final dc in const [-1, 1]) {
      final t = at(r + by, c + dc);
      if (t >= 0 && sq[t] == by * pawn) return true;
    }
    for (final (dr, dc) in _knightSteps) {
      final t = at(r + dr, c + dc);
      if (t >= 0 && sq[t] == by * knight) return true;
    }
    for (final (dr, dc) in _around) {
      final t = at(r + dr, c + dc);
      if (t >= 0 && sq[t] == by * king) return true;
    }
    bool slide(List<(int, int)> dirs, int piece) {
      for (final (dr, dc) in dirs) {
        for (var k = 1; ; k++) {
          final t = at(r + dr * k, c + dc * k);
          if (t < 0) break;
          final p = sq[t];
          if (p == 0) continue;
          if (p == by * piece || p == by * queen) return true;
          break;
        }
      }
      return false;
    }

    return slide(_diag, bishop) || slide(_ortho, rook);
  }

  bool get inCheck {
    final k = kingOf(side);
    return k >= 0 && attacked(k, -side);
  }

  /// Moves that may leave the own king in check; [capturesOnly] for the quiescence search.
  List<int> pseudo({bool capturesOnly = false}) {
    final out = <int>[];
    void target(int from, int t) {
      if (t < 0) return;
      final p = sq[t];
      if (p * side > 0) return;
      if (capturesOnly && p == 0) return;
      out.add(mv(from, t));
    }

    for (var s = 0; s < sq.length; s++) {
      final p = sq[s] * side;
      if (p <= 0) continue;
      final r = s ~/ w, c = s % w;
      switch (p) {
        case pawn:
          final r1 = r - side;
          final one = at(r1, c);
          if (!capturesOnly && one >= 0 && sq[one] == 0) {
            out.add(mv(s, one));
            final start = side == 1 ? h - 2 : 1;
            final two = at(r - 2 * side, c);
            if (full && r == start && two >= 0 && sq[two] == 0) out.add(mv(s, two));
          }
          for (final dc in const [-1, 1]) {
            final t = at(r1, c + dc);
            if (t >= 0 && (sq[t] * side < 0 || t == ep)) out.add(mv(s, t));
          }
        case knight:
          for (final (dr, dc) in _knightSteps) {
            target(s, at(r + dr, c + dc));
          }
        case king:
          for (final (dr, dc) in _around) {
            target(s, at(r + dr, c + dc));
          }
          if (!capturesOnly) _castles(s, out);
        default:
          final dirs = p == bishop ? _diag : (p == rook ? _ortho : _around);
          for (final (dr, dc) in dirs) {
            for (var k = 1; ; k++) {
              final t = at(r + dr * k, c + dc * k);
              if (t < 0) break;
              target(s, t);
              if (sq[t] != 0) break;
            }
          }
      }
    }
    return out;
  }

  void _castles(int k, List<int> out) {
    if (!full) return;
    final base = side == 1 ? 56 : 0;
    if (k != base + 4) return;
    final short = side == 1 ? castleAK : castleBK, long = side == 1 ? castleAQ : castleBQ;
    if (castle & (short | long) == 0 || attacked(k, -side)) return;
    if (castle & short != 0 && sq[base + 5] == 0 && sq[base + 6] == 0 && sq[base + 7] == side * rook) {
      if (!attacked(base + 5, -side)) out.add(mv(k, base + 6));
    }
    if (castle & long != 0 && sq[base + 3] == 0 && sq[base + 2] == 0 && sq[base + 1] == 0) {
      if (sq[base] == side * rook && !attacked(base + 3, -side)) out.add(mv(k, base + 2));
    }
  }

  /// Legal moves ordered by from, then to.
  List<int> legal({bool capturesOnly = false}) {
    final out = <int>[
      for (final m in pseudo(capturesOnly: capturesOnly))
        if (!_leavesCheck(m)) m,
    ];
    return out..sort();
  }

  bool _leavesCheck(int m) {
    final q = play(m);
    final k = q.kingOf(side);
    return k >= 0 && q.attacked(k, side == 1 ? -1 : 1);
  }

  bool isCastle(int m) => sq[mvFrom(m)].abs() == king && (mvTo(m) - mvFrom(m)).abs() == 2;

  bool isEnPassant(int m) =>
      sq[mvFrom(m)].abs() == pawn && mvTo(m) == ep && mvFrom(m) % w != mvTo(m) % w && sq[mvTo(m)] == 0;

  /// The square of the piece [m] takes, or −1.
  int capturedSquare(int m) {
    if (isEnPassant(m)) return mvTo(m) + w * side;
    return sq[mvTo(m)] != 0 ? mvTo(m) : -1;
  }

  bool promotes(int m) => sq[mvFrom(m)].abs() == pawn && mvTo(m) ~/ w == (side == 1 ? 0 : h - 1);

  /// The rook's (from, to) of a castling move.
  (int, int) castleRook(int m) => mvTo(m) > mvFrom(m) ? (mvFrom(m) + 3, mvFrom(m) + 1) : (mvFrom(m) - 4, mvFrom(m) - 1);

  /// The position after [m] (no legality check); promotion always gives a queen.
  Pos play(int m) {
    final from = mvFrom(m), to = mvTo(m);
    final b = List.of(sq);
    final piece = b[from];
    final kind = piece.abs();
    var half = this.half + 1;
    var ep = -1;
    if (b[to] != 0) half = 0;
    if (kind == pawn) {
      half = 0;
      if (isEnPassant(m)) b[to + w * side] = 0;
      if ((to - from).abs() == 2 * w) ep = (from + to) ~/ 2;
    }
    b[to] = promotes(m) ? side * queen : piece;
    b[from] = 0;
    if (isCastle(m)) {
      final (rf, rt) = castleRook(m);
      b[rt] = b[rf];
      b[rf] = 0;
    }
    var castle = this.castle;
    if (full) {
      for (final s in [from, to]) {
        castle &= switch (s) {
          60 => ~(castleAK | castleAQ),
          56 => ~castleAQ,
          63 => ~castleAK,
          4 => ~(castleBK | castleBQ),
          0 => ~castleBQ,
          7 => ~castleBK,
          _ => ~0,
        };
      }
    }
    return Pos(w, h, b, -side, castle, ep, half, full: full);
  }

  /// Only kings, or kings and one knight or bishop: nobody can mate.
  bool get insufficient {
    var minors = 0;
    for (final p in sq) {
      final k = p.abs();
      if (k == pawn || k == rook || k == queen) return false;
      if (k == knight || k == bishop) minors++;
    }
    return minors <= 1;
  }

  /// Material of side [s] in pawns (1, 3, 3, 5, 9), for the time cap.
  int material(int s) {
    var m = 0;
    for (final p in sq) {
      if (p * s > 0) m += const [0, 1, 3, 3, 5, 9, 0][p.abs()];
    }
    return m;
  }
}

/// Counts leaf positions [depth] plies deep (perft), for tests.
int perft(Pos p, int depth) {
  if (depth == 0) return 1;
  final ms = p.legal();
  if (depth == 1) return ms.length;
  var n = 0;
  for (final m in ms) {
    n += perft(p.play(m), depth - 1);
  }
  return n;
}
