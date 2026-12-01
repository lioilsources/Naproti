import 'dart:ui' as ui;

import 'package:dice_kit/dice_kit.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a d6 face has as many pips as its value, all inside the face', () {
    for (var v = 1; v <= 6; v++) {
      final p = pips(v);
      expect(p, hasLength(v));
      expect(p.every((o) => o.dx.abs() <= 0.5 && o.dy.abs() <= 0.5), isTrue);
    }
  });

  test('a roll always lands on the face the rules chose and rests flat', () {
    for (final type in DieType.values) {
      for (var v = 1; v <= type.faces; v++) {
        final end = rollFrame(type, v, 1, seed: v);
        expect(end.face, v);
        expect(end.angle, 0);
        expect(end.lift, 0);
        expect(rollFrame(type, v, 0.9, seed: v).face, v);
        for (var t = 0.0; t < 1; t += 0.05) {
          final f = rollFrame(type, v, t, seed: 3).face;
          expect(f, inInclusiveRange(1, type.faces));
        }
      }
    }
  });

  test('every type paints, held and not', () {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final p = DicePainter();
    for (final type in DieType.values) {
      p.paint(canvas, const Offset(50, 50), 40, type, type.faces, held: true, angle: 0.3);
      p.paint(canvas, const Offset(50, 50), 40, type, 1);
    }
    rec.endRecording().dispose();
  });
}
