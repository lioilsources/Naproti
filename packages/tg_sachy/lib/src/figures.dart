import 'package:figure_kit/figure_kit.dart';

/// Farma roles of the chess pieces (specs/games/sachy.md "Sloty").
Role roleOf(String ch) => switch (ch.toLowerCase()) {
  'p' => Role.pawn,
  'n' => Role.runner,
  'b' => Role.sage,
  'r' => Role.heavy,
  'q' => Role.queen,
  _ => Role.king,
};

/// Team 0 = seat A (upper-case letters), team 1 = seat B.
int teamOf(String ch) => ch == ch.toUpperCase() ? 0 : 1;

/// Size of a piece next to a pawn: kings and queens stand taller.
double sizeOf(String ch) => switch (ch.toLowerCase()) {
  'p' => 0.85,
  'k' => 1.15,
  'q' => 1.1,
  _ => 1.0,
};

const chessRoles = [Role.pawn, Role.runner, Role.sage, Role.heavy, Role.queen, Role.king];
