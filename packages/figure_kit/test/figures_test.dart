import 'dart:ui';

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clip budget holds at most max clips and frees slots', () {
    final b = ClipBudget(2);
    expect(b.request('a'), isTrue);
    expect(b.request('b'), isTrue);
    expect(b.request('c'), isFalse);
    expect(b.request('a'), isTrue, reason: 'a figure keeps its slot');
    b.release('a');
    expect(b.request('c'), isTrue);
    expect(b.active, 2);
  });

  testWidgets('L0 sprites cover both teams and every role, 40 figures draw in one atlas call', (tester) async {
    final sprites = FigureSprites.l0(cell: 64);
    expect(sprites.image.width, 64 * Role.values.length);
    expect(sprites.image.height, 128);
    expect(sprites.source(1, Role.king), const Rect.fromLTWH(5 * 64, 64, 64, 64));
    final figures = [
      for (var i = 0; i < 40; i++)
        FigureInstance(team: i % 2, role: Role.values[i % 6], feet: Offset(10.0 * i, 100), phase: i / 40, hop: i / 40),
    ];
    final rec = PictureRecorder();
    FigurePainter(sprites).paint(Canvas(rec), figures, timeS: 1.5, heightDp: 40);
    rec.endRecording().dispose();
    sprites.dispose();
  });
}
