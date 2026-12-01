import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:shared_gen/shared_gen.dart';

import 'sheet.dart';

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
    this.clip = '',
    this.clipT = 0,
    this.bubble = '',
    this.bubbleT = 0,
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

  /// Clip from the director (7.2) and seconds since it started; '' = idle.
  String clip;
  double clipT;

  /// Bubble pictogram (7.3) and seconds since it appeared; '' = none.
  String bubble;
  double bubbleT;
}

/// Code motion of a clip for L0 and L1 figures (7.1: "pohyb z kódu"): lift as a share of the height, extra
/// rotation, horizontal and vertical scale. Clips last ~1–2 s; loops (talk, sleep) keep going.
({double lift, double turn, double sx, double sy, double lunge}) clipMotion(String clip, double t) {
  const none = (lift: 0.0, turn: 0.0, sx: 1.0, sy: 1.0, lunge: 0.0);
  if (clip.isEmpty || t < 0) return none;
  double fade(double len) => (1 - t / len).clamp(0.0, 1.0);
  switch (clip) {
    case 'hop':
      return t > 1 ? none : (lift: math.sin(math.pi * t) * 0.3, turn: 0, sx: 1, sy: 1, lunge: 0);
    case 'cheer':
      if (t > 1.5) return none;
      final j = (math.sin(2 * math.pi * t / 0.75)).abs();
      return (lift: j * 0.22, turn: math.sin(t * 14) * 0.1 * fade(1.5), sx: 1 + j * 0.06, sy: 1 + j * 0.08, lunge: 0);
    case 'sad':
      if (t > 1.5) return none;
      final k = math.sin(math.pi * t / 1.5);
      return (lift: 0, turn: k * 0.12, sx: 1 + k * 0.06, sy: 1 - k * 0.16, lunge: 0);
    case 'hit':
      if (t > 1) return none;
      return (lift: 0, turn: 0, sx: 1, sy: 1, lunge: math.sin(math.pi * t) * 0.35);
    case 'wave':
      if (t > 1.5) return none;
      return (lift: 0, turn: math.sin(t * 12) * 0.14 * fade(1.5), sx: 1, sy: 1, lunge: 0);
    case 'talk':
      return (lift: (math.sin(t * 16)).abs() * 0.03, turn: math.sin(t * 5) * 0.05, sx: 1, sy: 1, lunge: 0);
    case 'sleep':
      return (lift: 0, turn: 0.18, sx: 1 + math.sin(t * 2) * 0.03, sy: 1 - math.sin(t * 2) * 0.04, lunge: 0);
  }
  return none;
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

/// Draws figures with one shadow pass and one `drawAtlas` call per atlas image (R2): L0 sprites share one
/// image; L1/L2 figures from the world pack ([sheets], keyed by team and role) draw from their own sheet.
/// [timeS] drives the idle motion; [heightDp] is a figure's height at scale 1.
class FigurePainter {
  FigurePainter(this.sprites, {Map<(int, Role), SpriteSheet>? sheets}) : sheets = sheets ?? {};

  final FigureSprites sprites;

  /// Figures with art from the skin; the rest are L0.
  final Map<(int, Role), SpriteSheet> sheets;
  final Map<ui.Image, ({List<RSTransform> xf, List<Rect> src, List<Color> colors})> _batches = {};
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _shadow = Paint()..color = const Color(Tokens.colorFigureShadow);
  final BubblePainter _bubbles = BubblePainter();

  void paint(Canvas canvas, List<FigureInstance> figures, {required double timeS, required double heightDp}) {
    for (final b in _batches.values) {
      b.xf.clear();
      b.src.clear();
      b.colors.clear();
    }
    final sorted = [...figures]..sort((a, b) => a.feet.dy.compareTo(b.feet.dy));
    for (final f in sorted) {
      final size = heightDp * f.scale;
      canvas.drawOval(Rect.fromCenter(center: f.feet, width: size * 0.62, height: size * 0.18), _shadow);
    }
    for (final f in sorted) {
      final sheet = sheets[(f.team, f.role)];
      final m = clipMotion(f.clip, f.clipT);
      final animated = sheet != null && sheet.animated;
      // L2 clips carry their own motion; code motion is for L0 and L1.
      final code = animated ? (lift: 0.0, turn: 0.0, sx: 1.0, sy: 1.0, lunge: 0.0) : m;
      final breathe = animated ? 1.0 : 1 + 0.025 * math.sin(2 * math.pi * (timeS / 2 + f.phase));
      final lift = (math.sin(math.pi * f.hop.clamp(0, 1)) * 0.35 + code.lift) * heightDp * f.scale;
      final angle = f.facing + f.wobble + code.turn;
      // Lift goes "up" in the figure's own frame, so a figure facing B hops towards B's up.
      final up = Offset(math.sin(f.facing), -math.cos(f.facing));
      final at = f.feet + up * (lift + code.lunge * heightDp * f.scale);
      final ui.Image image;
      final Rect src;
      final double cell, anchorX, anchorY;
      if (sheet == null) {
        image = sprites.image;
        src = sprites.source(f.team, f.role);
        cell = sprites.cell;
        anchorX = cell / 2;
        anchorY = cell * 0.96;
      } else {
        final frame = animated
            ? (f.clip.isNotEmpty && sheet.clips.containsKey(f.clip)
                  ? sheet.frameAt(f.clip, f.clipT)
                  : sheet.frameAt('idle', timeS + f.phase * 2))
            : -1;
        image = frame >= 0 ? sheet.page(frame) : sheet.still;
        src = frame >= 0
            ? sheet.source(frame)
            : Rect.fromLTWH(0, 0, sheet.still.width.toDouble(), sheet.still.height.toDouble());
        cell = src.height;
        anchorX = src.width * sheet.pivot.dx;
        anchorY = src.height * sheet.pivot.dy;
      }
      final s = heightDp * f.scale / cell * breathe * code.sy;
      final b = _batches.putIfAbsent(image, () => (xf: [], src: [], colors: []));
      b.xf.add(
        RSTransform.fromComponents(
          rotation: angle,
          scale: s,
          anchorX: anchorX,
          anchorY: anchorY,
          translateX: at.dx,
          translateY: at.dy,
        ),
      );
      b.src.add(src);
      b.colors.add(Color.fromARGB((255 * f.alpha).round(), 255, 255, 255));
    }
    for (final e in _batches.entries) {
      if (e.value.xf.isEmpty) continue;
      canvas.drawAtlas(e.key, e.value.xf, e.value.src, e.value.colors, BlendMode.modulate, null, _paint);
    }
    for (final f in sorted) {
      if (f.bubble.isEmpty) continue;
      final size = heightDp * f.scale;
      final up = Offset(math.sin(f.facing), -math.cos(f.facing));
      _bubbles.paint(canvas, f.feet + up * size * 1.15, size * 0.5, f.bubble, t: f.bubbleT, angle: f.facing);
    }
  }
}

/// Pictogram bubbles drawn by code (7.3: about 24 icons, no text). Unknown names draw a dot.
class BubblePainter {
  final Paint _p = Paint()..isAntiAlias = true;

  /// A bubble of [size] centred at [c], [t] seconds old (pops in, fades out after ~1.8 s), turned by [angle].
  void paint(Canvas canvas, Offset c, double size, String icon, {double t = 0, double angle = 0}) {
    final pop = t < 0.15 ? t / 0.15 : 1.0;
    final alpha = t > 1.5 ? (1 - (t - 1.5) / 0.3).clamp(0.0, 1.0) : 1.0;
    if (alpha <= 0) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    canvas.scale(pop);
    final r = size / 2;
    final white = Color.fromARGB((255 * alpha).round(), 255, 248, 236);
    canvas.drawCircle(Offset.zero, r, _p..color = white);
    canvas.drawPath(
      Path()..addPolygon([Offset(-r * 0.2, r * 0.85), Offset(r * 0.15, r * 0.85), Offset(-r * 0.05, r * 1.35)], true),
      _p..color = white,
    );
    final ink = Color.fromARGB((255 * alpha).round(), 0x2B, 0x24, 0x20);
    final gold = Color.fromARGB((255 * alpha).round(), 0xF4, 0xC4, 0x30);
    final red = Color.fromARGB((255 * alpha).round(), 0xD2, 0x55, 0x3F);
    final blue = Color.fromARGB((255 * alpha).round(), 0x5A, 0xA9, 0xE6);
    final k = r * 0.6;
    switch (icon) {
      case 'star':
        canvas.drawPath(_star(k, 5), _p..color = gold);
      case 'heart':
        final h = Path()
          ..moveTo(0, k * 0.8)
          ..cubicTo(-k * 1.4, -k * 0.2, -k * 0.6, -k * 1.2, 0, -k * 0.4)
          ..cubicTo(k * 0.6, -k * 1.2, k * 1.4, -k * 0.2, 0, k * 0.8);
        canvas.drawPath(h, _p..color = red);
      case 'sweat':
        final d = Path()
          ..moveTo(0, -k)
          ..quadraticBezierTo(k * 0.8, k * 0.2, 0, k * 0.7)
          ..quadraticBezierTo(-k * 0.8, k * 0.2, 0, -k);
        canvas.drawPath(d, _p..color = blue);
      case 'crown':
        canvas.drawPath(
          Path()..addPolygon([
            Offset(-k, k * 0.5),
            Offset(-k, -k * 0.5),
            Offset(-k * 0.5, 0),
            Offset(0, -k * 0.7),
            Offset(k * 0.5, 0),
            Offset(k, -k * 0.5),
            Offset(k, k * 0.5),
          ], true),
          _p..color = gold,
        );
      case 'trophy':
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(-k * 0.6, -k * 0.8, k * 0.6, k * 0.1), Radius.circular(k * 0.3)),
          _p..color = gold,
        );
        canvas.drawRect(Rect.fromLTRB(-k * 0.15, 0, k * 0.15, k * 0.5), _p..color = gold);
        canvas.drawRect(Rect.fromLTRB(-k * 0.5, k * 0.5, k * 0.5, k * 0.75), _p..color = gold);
      case 'question':
        final st = Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.28
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(0, -k * 0.35), radius: k * 0.45),
          math.pi,
          math.pi * 1.4,
          false,
          st,
        );
        canvas.drawLine(Offset(0, k * 0.05), Offset(0, k * 0.3), st);
        canvas.drawCircle(Offset(0, k * 0.7), k * 0.14, _p..color = ink);
      case 'sleep':
        canvas.drawCircle(Offset(-k * 0.3, k * 0.2), k * 0.25, _p..color = blue);
        canvas.drawCircle(Offset(k * 0.35, -k * 0.35), k * 0.18, _p..color = blue);
      default:
        canvas.drawCircle(Offset.zero, k * 0.3, _p..color = ink);
    }
    canvas.restore();
  }

  Path _star(double r, int n) {
    final p = Path();
    for (var i = 0; i < n * 2; i++) {
      final a = -math.pi / 2 + math.pi * i / n;
      final rr = i.isEven ? r : r * 0.45;
      final o = Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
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
