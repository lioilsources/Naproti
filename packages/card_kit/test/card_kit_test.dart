import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every tile centre maps back to its index, gaps snap to the nearest tile', () {
    for (final (cols, rows) in [(4, 4), (4, 6), (6, 6)]) {
      final g = TileGrid(const Size(360, 520), cols: cols, rows: rows);
      for (var i = 0; i < g.count; i++) {
        expect(g.indexAt(g.rect(i).center), i);
        expect(g.indexAt(g.rect(i).topLeft - Offset(g.gap * 0.4, g.gap * 0.4)), i);
      }
      expect(g.indexAt(const Offset(-50, -50)), -1);
      // tiles keep 8 : 11 and stay inside the box
      expect(g.tile.width / g.tile.height, closeTo(8 / 11, 1e-9));
      expect(g.rect(g.count - 1).bottomRight.dx, lessThanOrEqualTo(360 + 1e-6));
      expect(g.rect(g.count - 1).bottomRight.dy, lessThanOrEqualTo(520 + 1e-6));
    }
  });

  test('a box with aspectOf is filled without margins', () {
    final a = TileGrid.aspectOf(4, 6);
    final g = TileGrid(Size(300, 300 / a), cols: 4, rows: 6);
    expect(g.rect(0).left - g.gap, closeTo(0, 1e-6));
    expect(g.rect(0).top - g.gap, closeTo(0, 1e-6));
  });

  test('18 pictures: 6 per team, two neutrals, four props', () {
    expect((tilePicture(0) as CharacterPicture).team, 0);
    expect((tilePicture(11) as CharacterPicture).role, Role.king);
    expect((tilePicture(12) as CharacterPicture).team, isNull);
    expect((tilePicture(17) as PropPicture).prop, Prop.fish);
  });

  test('a flip shows the back first, the face after half way', () {
    expect(flipAt(0).face, isFalse);
    expect(flipAt(0.49).face, isFalse);
    expect(flipAt(0.51).face, isTrue);
    expect(flipAt(0.5).scaleX, lessThan(0.05));
    expect(flipAt(1).scaleX, closeTo(1, 1e-9));
  });

  test('back and faces of every picture paint without errors', () {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final p = TilePainter();
    const r = Rect.fromLTWH(0, 0, 80, 110);
    p.back(canvas, r);
    for (var id = 0; id < 18; id++) {
      p.face(canvas, r, tilePicture(id), sway: 0.3);
    }
    rec.endRecording().dispose();
  });
}
