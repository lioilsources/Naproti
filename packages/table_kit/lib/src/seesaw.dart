import 'package:flutter/widgets.dart';
import 'package:table_api/table_api.dart';

import 'geometry.dart';

/// Drives the seesaw angle (specs/table.md 4.8). Listen to it and rebuild the table projection.
/// The angle is view only: rules and physics never see it.
class SeesawController extends ChangeNotifier {
  SeesawController(TickerProvider vsync, {required this.maxDeg, required this.swingMs, required this.bounce})
    : _c = AnimationController(
        vsync: vsync,
        duration: Duration(milliseconds: swingMs),
      ) {
    _c.addListener(() {
      _deg = seesawAngle(_from, _to, _c.value, bounce);
      notifyListeners();
    });
  }

  /// Angle limit for this game and device ([TableProjection.safeDeg]); 0 = no seesaw.
  double maxDeg;
  final int swingMs, bounce;
  final AnimationController _c;
  double _deg = 0, _from = 0, _to = 0;

  double get deg => _deg;

  /// While swinging the table takes no touches (aprons do).
  bool get swinging => _c.isAnimating;

  /// Tilts towards [seat]; null = level (pause, draw, result, simultaneous games).
  /// Completes when the swing ends.
  Future<void> swingTo(Seat? seat, {bool animate = true}) {
    final target = switch (seat) {
      Seat.a => maxDeg,
      Seat.b => -maxDeg,
      null => 0.0,
    };
    if (target == _to && !_c.isAnimating) return Future.value();
    _from = _deg;
    _to = target;
    if (!animate || maxDeg == 0) {
      _c.stop();
      _deg = target;
      notifyListeners();
      return Future.value();
    }
    return _c.forward(from: 0).orCancel.catchError((_) {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }
}
