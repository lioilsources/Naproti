import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

Future<ByteData> _pixels(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!;
  }))!;
}

void main() {
  // NAPROTI_PLAN 14 "Souměrnost pohledů": for a symmetric state, apron B turned by 180° equals apron A.
  testWidgets('apron B rotated by 180° is pixel-equal to apron A', (tester) async {
    tester.view.physicalSize = const Size(360, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ApronData data(Seat s) => ApronData(seat: s, team: 0, score: '12', toMove: false, hintsLeft: 3, onHint: () {}, onPause: () {});
    const a = Key('a'), b = Key('b');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            SizedBox(
              height: 100,
              child: RepaintBoundary(key: b, child: Apron(data: data(Seat.b), turned: true, buttonDp: 56)),
            ),
            SizedBox(
              height: 100,
              child: RepaintBoundary(key: a, child: Apron(data: data(Seat.a), turned: false, buttonDp: 56)),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pa = await _pixels(tester, a), pb = await _pixels(tester, b);
    expect(pa.lengthInBytes, pb.lengthInBytes);
    final n = pa.lengthInBytes ~/ 4;
    // Rotated rasterisation is not bit-exact at anti-aliased edges, so count only clear differences.
    var diff = 0, maxD = 0;
    for (var i = 0; i < n; i++) {
      var d = 0;
      for (var c = 0; c < 4; c++) {
        d = math.max(d, (pa.getUint8(i * 4 + c) - pb.getUint8((n - 1 - i) * 4 + c)).abs());
      }
      maxD = math.max(maxD, d);
      if (d > 48) diff++;
    }
    printOnFailure('max channel difference $maxD');
    expect(diff / n, lessThan(0.002), reason: '$diff of $n pixels differ');
  });
}
