import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';

/// Roles of a world's cast (NAPROTI_PLAN 9.2): six per team and two neutral characters.
enum Role { pawn, runner, heavy, sage, queen, king, critter, racer }

/// Tiers of a figure (7.1): L0 drawn by code, L1 one picture moved by code, L2 atlas clips.
enum FigureTier { l0, l1, l2 }

/// One figure on the table for a frame. Positions are screen points of the feet.
class FigureInstance {
  FigureInstance({
    required this.team,
    required this.role,
    required this.feet,
    this.scale = 1,
    this.facing = 0,
    this.phase = 0,
    this.hop = 0,
    this.wobble = 0,
    this.alpha = 1,
  });

  /// 0 = team A, 1 = team B.
  final int team;
  final Role role;
  Offset feet;

  /// Depth scale from the seesaw projection times the board scale.
  double scale;

  /// Rotation in radians: 0 faces seat A, pi faces seat B (specs/table.md 4.2).
  double facing;

  /// Per-figure offset of the idle cycle, so figures do not breathe in sync.
  double phase;

  /// 0–1 progress of a hop; 0 = standing.
  double hop;

  /// Sway in radians after the seesaw swings (4.8 "zavrávorají").
  double wobble;
  double alpha;
}

/// L0 sprites for both teams and all roles in one atlas image, drawn once by code.
/// Every figure is then a single `drawAtlas` entry (R2).
class FigureSprites {
  FigureSprites._(this.image, this.cell);

  /// [cell] is the sprite side in physical pixels.
  factory FigureSprites.l0({double cell = 128}) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    for (var team = 0; team < 2; team++) {
      for (final role in Role.values) {
        canvas.save();
        canvas.translate(role.index * cell, team * cell);
        paintL0(canvas, cell, team, role);
        canvas.restore();
      }
    }
    final image = rec.endRecording().toImageSync((Role.values.length * cell).ceil(), (2 * cell).ceil());
    return FigureSprites._(image, cell);
  }

  final ui.Image image;
  final double cell;

  Rect source(int team, Role role) => Rect.fromLTWH(role.index * cell, team * cell, cell, cell);

  void dispose() => image.dispose();
}

/// A placeholder figure (7.1 L0): a rounded body in the team colour, eyes and a role mark.
/// The feet are at the bottom centre of the [cell] square, the figure faces the viewer.
void paintL0(Canvas canvas, double cell, int team, Role role) {
  final body = Color(team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB);
  final dark = Color(team == 0 ? Tokens.colorTeamADark : Tokens.colorTeamBDark);
  final w =
      cell *
      switch (role) {
        Role.heavy => 0.78,
        Role.king || Role.queen => 0.66,
        Role.critter || Role.racer => 0.6,
        _ => 0.58,
      };
  final h =
      cell *
      switch (role) {
        Role.king || Role.queen => 0.74,
        Role.heavy => 0.66,
        Role.critter || Role.racer => 0.46,
        _ => 0.62,
      };
  final rect = Rect.fromLTWH((cell - w) / 2, cell * 0.96 - h, w, h);
  final shape = RRect.fromRectAndCorners(
    rect,
    topLeft: Radius.circular(w / 2),
    topRight: Radius.circular(w / 2),
    bottomLeft: Radius.circular(w * 0.22),
    bottomRight: Radius.circular(w * 0.22),
  );
  canvas.drawRRect(shape, Paint()..color = body);
  canvas.drawRRect(
    shape,
    Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.035,
  );
  final eyeY = rect.top + h * 0.36, eyeDx = w * 0.18, eyeR = cell * 0.075;
  for (final s in [-1.0, 1.0]) {
    final c = Offset(cell / 2 + s * eyeDx, eyeY);
    canvas.drawCircle(c, eyeR, Paint()..color = const Color(Tokens.colorFigureEye));
    canvas.drawCircle(c + Offset(0, eyeR * 0.25), eyeR * 0.55, Paint()..color = const Color(Tokens.colorFigurePupil));
  }
  final mark = Paint()..color = const Color(Tokens.colorFigureCrown);
  final top = rect.top;
  switch (role) {
    case Role.king || Role.queen:
      final cw = w * (role == Role.king ? 0.5 : 0.38);
      final path = Path()
        ..moveTo(cell / 2 - cw / 2, top + cell * 0.02)
        ..lineTo(cell / 2 - cw / 2, top - cell * 0.1)
        ..lineTo(cell / 2 - cw / 4, top - cell * 0.03)
        ..lineTo(cell / 2, top - cell * 0.13)
        ..lineTo(cell / 2 + cw / 4, top - cell * 0.03)
        ..lineTo(cell / 2 + cw / 2, top - cell * 0.1)
        ..lineTo(cell / 2 + cw / 2, top + cell * 0.02)
        ..close();
      canvas.drawPath(path, mark);
    case Role.runner:
      canvas.drawPath(
        Path()..addPolygon([
          Offset(cell / 2, top - cell * .1),
          Offset(cell / 2 + w * .2, top + cell * .04),
          Offset(cell / 2 - w * .2, top + cell * .04),
        ], true),
        mark,
      );
    case Role.sage:
      canvas.drawCircle(Offset(cell / 2, top - cell * 0.02), cell * 0.06, mark);
    case Role.heavy:
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cell / 2, rect.top + h * 0.7), width: w * 0.5, height: cell * 0.06),
        mark,
      );
    case Role.pawn || Role.critter || Role.racer:
      break;
  }
}

/// Clips playing at once are limited (7.2: 6 figures, 7.5: 4 live pictures); the rest hold still.
class ClipBudget {
  ClipBudget(this.max);

  final int max;
  final Set<Object> _active = {};

  bool get full => _active.length >= max;
  int get active => _active.length;

  /// True when [id] may play a clip now (it keeps its slot until [release]).
  bool request(Object id) {
    if (_active.contains(id)) return true;
    if (full) return false;
    _active.add(id);
    return true;
  }

  void release(Object id) => _active.remove(id);
}

/// Draws figures with one shadow pass and one `drawAtlas` call (R2). [timeS] drives the idle motion
/// (L1 style breathing from code); [heightDp] is a figure's height at scale 1.
class FigurePainter {
  FigurePainter(this.sprites);

  final FigureSprites sprites;
  final List<RSTransform> _xf = [];
  final List<Rect> _src = [];
  final List<Color> _colors = [];
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _shadow = Paint()..color = const Color(Tokens.colorFigureShadow);

  void paint(Canvas canvas, List<FigureInstance> figures, {required double timeS, required double heightDp}) {
    _xf.clear();
    _src.clear();
    _colors.clear();
    final sorted = [...figures]..sort((a, b) => a.feet.dy.compareTo(b.feet.dy));
    for (final f in sorted) {
      final size = heightDp * f.scale;
      canvas.drawOval(Rect.fromCenter(center: f.feet, width: size * 0.62, height: size * 0.18), _shadow);
    }
    for (final f in sorted) {
      final breathe = 1 + 0.025 * math.sin(2 * math.pi * (timeS / 2 + f.phase));
      final s = heightDp * f.scale / sprites.cell * breathe;
      final lift = math.sin(math.pi * f.hop.clamp(0, 1)) * heightDp * 0.35 * f.scale;
      final angle = f.facing + f.wobble;
      // Lift goes "up" in the figure's own frame, so a figure facing B hops towards B's up.
      final up = Offset(math.sin(angle), -math.cos(angle)) * lift;
      final at = f.feet + up;
      _xf.add(
        RSTransform.fromComponents(
          rotation: angle,
          scale: s,
          anchorX: sprites.cell / 2,
          anchorY: sprites.cell * 0.96,
          translateX: at.dx,
          translateY: at.dy,
        ),
      );
      _src.add(sprites.source(f.team, f.role));
      _colors.add(Color.fromARGB((255 * f.alpha).round(), 255, 255, 255));
    }
    canvas.drawAtlas(sprites.image, _xf, _src, _colors, BlendMode.modulate, null, _paint);
  }
}

/// A canvas layer of standing figures (never projected flat) over a tilted board.
class FiguresLayer extends CustomPainter {
  FiguresLayer({required this.figures, required this.painter, required this.timeS, required this.heightDp});

  final List<FigureInstance> figures;
  final FigurePainter painter;
  final double timeS, heightDp;

  @override
  void paint(Canvas canvas, Size size) => painter.paint(canvas, figures, timeS: timeS, heightDp: heightDp);

  @override
  bool shouldRepaint(FiguresLayer old) => true;
}
