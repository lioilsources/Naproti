import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

/// Figures 'a1'…'a4' belong to team 0, 'b1'…'b4' to team 1.
Director director({int seed = 1}) =>
    Director(prng: Prng(seed), tuning: defaultTuning.figures, teamOf: (f) => (f as String)[0] == 'a' ? 0 : 1);

RoleCast captureCast(GameEvent e) => {
  'actor': ['a1'],
  'victim': ['b1'],
  'team_of_actor': ['a1', 'a2', 'a3', 'a4'],
  'team_of_victim': ['b1', 'b2', 'b3', 'b4'],
};

void main() {
  test('a capture: actor hits with a star, victim is sad and vanishes, two teammates cheer', () {
    final d = director();
    final r = d.react(
      const [GameEvent(GameEventType.moved, seat: Seat.a), GameEvent(GameEventType.captured, seat: Seat.a)],
      10,
      captureCast,
    );
    final byFig = {for (final c in r.cues) c.figure: c};
    expect(byFig['a1']!.clip, 'hit'); // captured (8) wins over moved (2): one clip per figure
    expect(byFig['a1']!.bubble, 'star');
    expect(byFig['b1']!.clip, 'sad');
    expect(byFig['b1']!.then, 'poof');
    final cheering = r.cues.where((c) => c.clip == 'cheer').map((c) => c.figure).toSet();
    expect(cheering, hasLength(2));
    expect(cheering.contains('a1'), isFalse);
    expect(r.sfx, ['capture']);
  });

  test('one bubble per side at a time and a gap between bubbles of a side', () {
    final d = director();
    final first = d.react(const [GameEvent(GameEventType.captured, seat: Seat.a)], 10, captureCast);
    // team A got the star, team B the sweat: one each
    final bubbles = first.cues.where((c) => c.bubble.isNotEmpty).toList();
    expect(bubbles.map((c) => c.figure as String).map((f) => f[0]).toSet(), {'a', 'b'});
    expect(bubbles, hasLength(2));
    final soon = d.react(const [GameEvent(GameEventType.captured, seat: Seat.a)], 11, captureCast);
    expect(soon.cues.where((c) => c.bubble.isNotEmpty), isEmpty);
    final later = d.react(
      const [GameEvent(GameEventType.captured, seat: Seat.a)],
      10 + defaultTuning.figures.bubbleGapS,
      captureCast,
    );
    expect(later.cues.where((c) => c.bubble.isNotEmpty), isNotEmpty);
  });

  test('the guide comments at most once per gap', () {
    final d = director(seed: 3);
    var lines = 0;
    for (var t = 0; t < 20; t++) {
      if (d.react(const [GameEvent(GameEventType.captured, seat: Seat.a)], t.toDouble(), captureCast).guideLine !=
          null) {
        lines++;
      }
    }
    expect(lines, lessThanOrEqualTo(1));
  });

  test('neighbours chat after a quiet spell, not before; a move postpones it', () {
    final d = director();
    final pairs = [('a1', 'a2')];
    d.touch(0);
    expect(d.idle(defaultTuning.figures.idleMinS - 0.1, pairs), isNull);
    final chat = d.idle(defaultTuning.figures.idleMaxS + 0.1, pairs)!;
    expect(chat.cues.map((c) => c.clip), ['talk', 'talk']);
    expect(chat.cues.every((c) => c.babble), isTrue);
    expect(d.idle(defaultTuning.figures.idleMaxS + 0.2, pairs), isNull);
  });

  test('code motion of clips: hop lifts, sad squashes, every clip ends at rest', () {
    expect(clipMotion('hop', 0.5).lift, greaterThan(0.2));
    expect(clipMotion('sad', 0.75).sy, lessThan(1));
    for (final c in ['hop', 'cheer', 'sad', 'hit', 'wave']) {
      final end = clipMotion(c, 5);
      expect(end.lift, 0, reason: c);
      expect(end.sy, 1, reason: c);
    }
  });

  test('figures with clips and bubbles paint, L0 and from a sheet', () {
    final rec0 = ui.PictureRecorder();
    Canvas(rec0).drawRect(const Rect.fromLTWH(0, 0, 32, 48), Paint()..color = const Color(0xFF00FF00));
    final still = rec0.endRecording().toImageSync(32, 48);
    final sprites = FigureSprites.l0(cell: 32);
    final painter = FigurePainter(
      sprites,
      sheets: {(0, Role.king): SpriteSheet(still: still, frame: const Size(32, 48), pivot: const Offset(0.5, 0.96))},
    );
    final rec = ui.PictureRecorder();
    painter.paint(
      Canvas(rec),
      [
        FigureInstance(
          team: 0,
          role: Role.king,
          feet: const Offset(50, 80),
          clip: 'cheer',
          clipT: 0.3,
          bubble: 'trophy',
        ),
        FigureInstance(team: 1, role: Role.pawn, feet: const Offset(90, 80), clip: 'sad', clipT: 0.5, bubble: 'sweat'),
      ],
      timeS: 1,
      heightDp: 40,
    );
    rec.endRecording().dispose();
    sprites.dispose();
    still.dispose();
  });
}
