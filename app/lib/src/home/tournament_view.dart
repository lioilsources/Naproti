import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

/// Choosing a tournament (specs/meta.md, Turnaj): which kinds of games and how many games.
class TournamentSetupView extends StatelessWidget {
  const TournamentSetupView({
    super.key,
    required this.tuning,
    required this.locale,
    required this.engines,
    required this.kinds,
    required this.length,
    required this.guideArt,
    required this.onKind,
    required this.onLength,
    required this.onStart,
  });

  final Tuning tuning;
  final String locale;

  /// Kinds that have playable games.
  final List<EngineId> engines;
  final Set<EngineId> kinds;
  final int length;
  final Map<GuideId, ui.Image> guideArt;
  final ValueChanged<EngineId> onKind;
  final ValueChanged<int> onLength;

  /// Null while the chosen kinds have no playable game.
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final button = tuning.table.buttonDp;
    String t(MessageKey k) => tr(locale, k);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: Tokens.spaceSm,
            runSpacing: Tokens.spaceSm,
            children: [
              for (final e in engines)
                Semantics(
                  button: true,
                  selected: kinds.contains(e),
                  label: t(MessageKey.values.byName('engine${e.id[0].toUpperCase()}${e.id.substring(1)}')),
                  child: GestureDetector(
                    key: ValueKey('kind-${e.id}'),
                    onTap: () => onKind(e),
                    child: Container(
                      padding: const EdgeInsets.all(Tokens.spaceSm),
                      decoration: BoxDecoration(
                        color: Color(kinds.contains(e) ? Tokens.colorUiApronActive : Tokens.colorUiApron),
                        borderRadius: BorderRadius.circular(Tokens.radiusLg),
                      ),
                      child: GuideAvatar(guide: engineGuide[e]!, size: button * 1.4, art: guideArt[engineGuide[e]!]),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Semantics(
          label: t(MessageKey.tournamentLength),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final n in tuning.meta.tournamentLengths)
                Padding(
                  padding: const EdgeInsets.all(Tokens.spaceSm),
                  child: GestureDetector(
                    key: ValueKey('length-$n'),
                    onTap: () => onLength(n),
                    child: _Dots(n: n, size: button, on: n == length),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Tokens.spaceMd),
        Center(
          child: Semantics(
            label: t(MessageKey.homeTournament),
            child: GlyphButton(
              key: const ValueKey('tour-start'),
              glyph: Glyph.play,
              size: button * 1.4,
              strong: true,
              onTap: onStart,
            ),
          ),
        ),
      ],
    );
  }
}

/// [n] dots in a pill: the number of games, readable without numbers.
class _Dots extends StatelessWidget {
  const _Dots({required this.n, required this.size, required this.on});

  final int n;
  final double size;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    height: size,
    padding: EdgeInsets.symmetric(horizontal: size * 0.25),
    decoration: BoxDecoration(
      color: Color(on ? Tokens.colorUiApronActive : Tokens.colorUiButton),
      borderRadius: BorderRadius.circular(size / 2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          Container(
            width: size * 0.22,
            height: size * 0.22,
            margin: EdgeInsets.symmetric(horizontal: size * 0.05),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(Tokens.colorUiText)),
          ),
      ],
    ),
  );
}

/// The series so far: who won each game and the points; at the end the shared ceremony with two cups.
class StandingsView extends StatelessWidget {
  const StandingsView({
    super.key,
    required this.tuning,
    required this.locale,
    required this.tournament,
    required this.seatAvatar,
    required this.onNext,
    required this.onDone,
  });

  final Tuning tuning;
  final String locale;
  final Tournament tournament;

  /// The avatar of a physical seat (`a`, `b`) at [size].
  final Widget Function(String seat, double size) seatAvatar;
  final VoidCallback onNext;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final s = tournament;
    final button = tuning.table.buttonDp;
    String t(MessageKey k) => tr(locale, k);
    final champion = s.champion;
    Widget side(String seat) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.over)
          SizedBox.square(
            key: ValueKey('cup-$seat'),
            // Both get a cup; the winner of the series a bigger one (a tie: two big ones).
            dimension: button * (champion == null || champion == seat ? 2.2 : 1.4),
            child: CustomPaint(painter: GlyphPainter(Glyph.cup, const Color(Tokens.colorUiAccent))),
          ),
        seatAvatar(seat, button * 1.4),
        Text(
          '${s.points(seat)}',
          key: ValueKey('points-$seat'),
          style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [side('a'), side('b')]),
        const SizedBox(height: Tokens.spaceMd),
        Expanded(
          child: ListView(
            children: [
              for (final (i, g) in s.games.indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: Tokens.spaceXs),
                  padding: const EdgeInsets.all(Tokens.spaceSm),
                  decoration: BoxDecoration(
                    color: Color(i == s.index ? Tokens.colorUiApronActive : Tokens.colorUiApron),
                    borderRadius: BorderRadius.circular(Tokens.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t(MessageKey.values.byName('game${g.id[0].toUpperCase()}${g.id.substring(1)}')),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      switch (s.results[i]) {
                        null => SizedBox.square(dimension: button * 0.6),
                        'draw' => Row(children: [seatAvatar('a', button * 0.6), seatAvatar('b', button * 0.6)]),
                        final w => seatAvatar(w, button * 0.6),
                      },
                    ],
                  ),
                ),
            ],
          ),
        ),
        Center(
          child: s.over
              ? Semantics(
                  label: t(MessageKey.tournamentHome),
                  child: GlyphButton(
                    key: const ValueKey('tour-done'),
                    glyph: Glyph.yes,
                    size: button * 1.4,
                    strong: true,
                    onTap: onDone,
                  ),
                )
              : Semantics(
                  label: t(MessageKey.tournamentNext),
                  child: GlyphButton(
                    key: const ValueKey('tour-next'),
                    glyph: Glyph.play,
                    size: button * 1.4,
                    strong: true,
                    onTap: onNext,
                  ),
                ),
        ),
      ],
    );
  }
}
