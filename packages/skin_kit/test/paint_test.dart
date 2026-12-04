import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin_kit/skin_kit.dart';

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);

/// A [w] x [h] image: [top] over its upper [split] share, [bottom] below.
ui.Image _image(int w, int h, {Color top = _red, Color bottom = _red, double split = 0.5}) {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h * split), Paint()..color = top);
  c.drawRect(Rect.fromLTWH(0, h * split, w.toDouble(), h * (1 - split)), Paint()..color = bottom);
  return rec.endRecording().toImageSync(w, h);
}

/// Renders [draw] on a [size] x [size] transparent canvas and returns its RGBA bytes.
Future<_Pixels> _render(void Function(Canvas) draw, {int size = 100}) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec));
  final img = rec.endRecording().toImageSync(size, size);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  return _Pixels(data!, size);
}

class _Pixels {
  _Pixels(this.data, this.size);

  final ByteData data;
  final int size;

  int _at(int x, int y, int ch) => data.getUint8((y * size + x) * 4 + ch);
  int alpha(int x, int y) => _at(x, y, 3);
  bool red(int x, int y) => _at(x, y, 0) > 200 && _at(x, y, 2) < 50 && alpha(x, y) > 200;
  bool blue(int x, int y) => _at(x, y, 2) > 200 && _at(x, y, 0) < 50 && alpha(x, y) > 200;

  /// Bounds of the pixels with alpha above [min].
  Rect opaqueBounds({int min = 128}) {
    var l = size, t = size, r = -1, b = -1;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (alpha(x, y) > min) {
          l = math.min(l, x);
          t = math.min(t, y);
          r = math.max(r, x);
          b = math.max(b, y);
        }
      }
    }
    return r < 0 ? Rect.zero : Rect.fromLTRB(l.toDouble(), t.toDouble(), r + 1.0, b + 1.0);
  }
}

SpriteSheet _sheet(int w, int h, {Offset pivot = const Offset(0.5, 1)}) =>
    SpriteSheet(still: _image(w, h), frame: Size(w.toDouble(), h.toDouble()), pivot: pivot);

void main() {
  group('coverSource', () {
    test('centre-crops a wide image to a square box', () {
      expect(coverSource(200, 100, const Size(50, 50)), const Rect.fromLTWH(50, 0, 100, 100));
    });

    test('centre-crops a tall image unless keepTop', () {
      expect(coverSource(100, 200, const Size(50, 50)), const Rect.fromLTWH(0, 50, 100, 100));
      expect(coverSource(100, 200, const Size(50, 50), keepTop: true), const Rect.fromLTWH(0, 0, 100, 100));
    });

    test('keepTop leaves a wide image centred', () {
      expect(coverSource(200, 100, const Size(400, 100), keepTop: true), const Rect.fromLTWH(0, 25, 200, 50));
    });

    test('keeps the box aspect', () {
      final s = coverSource(300, 120, const Size(40, 90));
      expect(s.width / s.height, closeTo(40 / 90, 1e-9));
      expect(s.height, 120);
    });
  });

  test('figureFitHeight fits the narrower side', () {
    expect(figureFitHeight(50, 100, const Rect.fromLTWH(0, 0, 100, 100)), 100);
    expect(figureFitHeight(100, 50, const Rect.fromLTWH(0, 0, 100, 100)), 50);
  });

  group('paintTexture', () {
    test('fills only the rect', () async {
      final img = _image(8, 8);
      final px = await _render((c) => paintTexture(c, img, const Rect.fromLTWH(20, 30, 40, 20), tile: 10));
      expect(px.opaqueBounds(), const Rect.fromLTWH(20, 30, 40, 20));
      expect(px.red(40, 40), isTrue);
    });

    test('clips to the rrect and the path', () async {
      final img = _image(8, 8);
      const rect = Rect.fromLTWH(0, 0, 100, 100);
      final round = await _render((c) => paintTexture(c, img, rect, rrect: RRect.fromRectAndRadius(rect, const Radius.circular(40))));
      expect(round.alpha(1, 1), 0);
      expect(round.red(50, 50), isTrue);
      final path = Path()..addRect(const Rect.fromLTWH(0, 0, 50, 100));
      final half = await _render((c) => paintTexture(c, img, rect, path: path));
      expect(half.opaqueBounds(), const Rect.fromLTWH(0, 0, 50, 100));
    });

    test('tiles anchored at the rect, one image per tile', () async {
      final img = _image(10, 10, top: _red, bottom: _blue);
      final px = await _render((c) => paintTexture(c, img, const Rect.fromLTWH(5, 5, 80, 80), tile: 20));
      // Each 20 px tile from (5, 5): red upper half, blue lower half.
      expect(px.red(10, 7), isTrue);
      expect(px.blue(10, 22), isTrue);
      expect(px.red(10, 27), isTrue);
    });

    test('opacity scales alpha', () async {
      final img = _image(4, 4);
      final px = await _render((c) => paintTexture(c, img, const Rect.fromLTWH(0, 0, 50, 50), tile: 4, opacity: 0.5));
      expect(px.alpha(10, 10), closeTo(128, 3));
    });
  });

  test('paintCover with keepTop shows the top of a tall image', () async {
    final img = _image(10, 40, top: _red, bottom: _blue, split: 0.25);
    final centre = await _render((c) => paintCover(c, img, const Rect.fromLTWH(0, 0, 100, 100)));
    final top = await _render((c) => paintCover(c, img, const Rect.fromLTWH(0, 0, 100, 100), keepTop: true));
    expect(centre.blue(50, 50), isTrue);
    expect(top.red(50, 50), isTrue);
    expect(top.opaqueBounds(), const Rect.fromLTWH(0, 0, 100, 100));
  });

  test('paintProp and paintDisc stretch the whole image into the box', () async {
    final img = _image(10, 30);
    final prop = await _render((c) => paintProp(c, img, const Rect.fromLTWH(10, 10, 40, 40)));
    expect(prop.opaqueBounds(), const Rect.fromLTWH(10, 10, 40, 40));
    final disc = await _render((c) => paintDisc(c, img, const Offset(50, 50), 20));
    expect(disc.opaqueBounds(), const Rect.fromLTWH(30, 30, 40, 40));
    expect(disc.red(31, 31), isTrue, reason: 'paintDisc does not clip');
  });

  test('paintRound clips to the circle', () async {
    final img = _image(20, 20);
    final px = await _render((c) => paintRound(c, img, const Offset(50, 50), 20));
    expect(px.opaqueBounds(), const Rect.fromLTWH(30, 30, 40, 40));
    expect(px.alpha(31, 31), 0);
    expect(px.red(50, 50), isTrue);
  });

  group('paintFigure', () {
    test('stands on its feet, height tall, aspect kept', () async {
      final sheet = _sheet(10, 20);
      final px = await _render((c) => paintFigure(c, sheet, const Offset(50, 80), 60));
      expect(px.opaqueBounds(), const Rect.fromLTWH(35, 20, 30, 60));
    });

    test('angle pi turns it about the feet', () async {
      final sheet = _sheet(10, 20);
      final px = await _render((c) => paintFigure(c, sheet, const Offset(50, 20), 60, angle: math.pi));
      expect(px.opaqueBounds(), const Rect.fromLTWH(35, 20, 30, 60));
    });

    test('shadow draws under the feet only when asked', () async {
      final sheet = _sheet(10, 20);
      final plain = await _render((c) => paintFigure(c, sheet, const Offset(50, 60), 40));
      final shaded = await _render((c) => paintFigure(c, sheet, const Offset(50, 60), 40, shadow: true));
      expect(plain.alpha(50, 63), 0);
      expect(shaded.alpha(50, 63), greaterThan(0));
    });

    test('paintFigureIn fits the box and centres it', () async {
      final sheet = _sheet(10, 20);
      final px = await _render((c) => paintFigureIn(c, sheet, const Rect.fromLTWH(10, 10, 80, 40)));
      expect(px.opaqueBounds(), const Rect.fromLTWH(40, 10, 20, 40));
    });
  });

  testWidgets('SeatPortrait paints a team disc at its size', (tester) async {
    final img = _image(16, 16);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(width: 120, height: 40, child: SeatPortrait(image: img, team: 1, size: 40)),
        ),
      ),
    );
    final box = tester.getRect(find.byType(CustomPaint).last);
    expect(box.size, const Size(40, 40));
    expect(box.right, tester.getRect(find.byType(SeatPortrait)).right);
    expect(tester.takeException(), isNull);
  });
}
