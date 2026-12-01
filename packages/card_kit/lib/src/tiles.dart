import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/painting.dart';
import 'package:shared_gen/shared_gen.dart';

/// What a picture tile shows (NAPROTI_PLAN 9.2 tiles): a character of the world or a prop.
sealed class TilePicture {
  const TilePicture();
}

class CharacterPicture extends TilePicture {
  const CharacterPicture(this.team, this.role);

  /// 0 = A, 1 = B, null = neutral.
  final int? team;
  final Role role;
}

class PropPicture extends TilePicture {
  const PropPicture(this.prop);

  final Prop prop;
}

enum Prop { ball, puck, marble, fish }

const _teamRoles = [Role.pawn, Role.runner, Role.heavy, Role.sage, Role.queen, Role.king];

/// The 18 shared pictures: ids 0–5 team A, 6–11 team B (pawn, runner, heavy, sage, queen, king), 12 critter,
/// 13 racer, 14–17 ball, puck, marble, fish (specs/games/pexeso.md, Sloty).
TilePicture tilePicture(int id) => switch (id) {
  < 6 => CharacterPicture(0, _teamRoles[id]),
  < 12 => CharacterPicture(1, _teamRoles[id - 6]),
  12 => const CharacterPicture(null, Role.critter),
  13 => const CharacterPicture(null, Role.racer),
  _ => PropPicture(Prop.values[id - 14]),
};

/// Draws tiles in their own upright frame: callers translate and rotate the canvas so the tile's
/// [rect] faces the viewer (the seat to move, 4.2).
class TilePainter {
  TilePainter();

  final Paint _p = Paint()..isAntiAlias = true;

  void back(Canvas canvas, Rect r) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12));
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardBack));
    canvas.save();
    canvas.clipRRect(rr);
    final step = r.width / 4;
    final pattern = Paint()
      ..color = const Color(Tokens.colorCardBackPattern)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r.width * 0.05;
    for (var d = -r.height; d < r.width + r.height; d += step) {
      canvas.drawLine(Offset(r.left + d, r.top), Offset(r.left + d - r.height, r.bottom), pattern);
    }
    canvas.restore();
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardBackEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.04,
    );
  }

  /// The face: a frame drawn by code over a picture (7.5). [sheet] and [frame] come from the world pack
  /// (live picture L1/L2); without them the picture is drawn by code (L0). [background] is the team colour.
  void face(
    Canvas canvas,
    Rect r,
    TilePicture picture, {
    SpriteSheet? sheet,
    int frame = -1,
    Color? background,
    double sway = 0,
  }) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12));
    final inner = r.deflate(r.width * 0.07);
    canvas.drawRRect(rr, _p..color = const Color(Tokens.colorCardFrame));
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(inner, Radius.circular(r.width * 0.07)));
    if (sheet != null) {
      final ui.Image img = frame >= 0 && sheet.animated ? sheet.page(frame) : sheet.still;
      final src = frame >= 0 && sheet.animated
          ? sheet.source(frame)
          : Rect.fromLTWH(0, 0, sheet.still.width.toDouble(), sheet.still.height.toDouble());
      canvas.drawImageRect(img, src, inner, Paint()..filterQuality = FilterQuality.medium);
    } else {
      _l0(canvas, inner, picture, background, sway);
    }
    canvas.restore();
    canvas.drawRRect(
      rr,
      Paint()
        ..color = const Color(Tokens.colorCardFrameEdge)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.width * 0.03,
    );
  }

  void _l0(Canvas canvas, Rect r, TilePicture picture, Color? background, double sway) {
    switch (picture) {
      case CharacterPicture(:final team, :final role):
        final bg =
            background ??
            Color(switch (team) {
              0 => Tokens.colorTeamA,
              1 => Tokens.colorTeamB,
              _ => Tokens.colorCardProp,
            });
        canvas.drawRect(r, _p..color = Color.lerp(bg, const Color(0xFFFFFFFF), 0.45)!);
        final cell = math.min(r.width, r.height) * 0.95;
        canvas.save();
        canvas.translate(r.center.dx, r.bottom);
        canvas.rotate(sway * 0.08);
        canvas.translate(-cell / 2, -cell);
        paintL0(canvas, cell, team ?? 0, role);
        canvas.restore();
      case PropPicture(:final prop):
        canvas.drawRect(r, _p..color = const Color(Tokens.colorCardProp));
        final c = r.center + Offset(0, math.sin(sway * math.pi) * r.height * 0.03);
        final s = r.width * 0.32;
        switch (prop) {
          case Prop.ball:
            canvas.drawCircle(c, s, _p..color = const Color(Tokens.colorCardBall));
            canvas.drawArc(
              Rect.fromCircle(center: c, radius: s * 0.7),
              -0.6,
              1.4,
              false,
              Paint()
                ..color = const Color(Tokens.colorCardFrame)
                ..style = PaintingStyle.stroke
                ..strokeWidth = s * 0.15,
            );
          case Prop.puck:
            canvas.drawOval(
              Rect.fromCenter(center: c, width: s * 2.2, height: s * 1.1),
              _p..color = const Color(Tokens.colorCardPuck),
            );
          case Prop.marble:
            canvas.drawCircle(c, s * 0.7, _p..color = const Color(Tokens.colorCardMarble));
            canvas.drawCircle(c - Offset(s * 0.25, s * 0.25), s * 0.18, _p..color = const Color(Tokens.colorCardFrame));
          case Prop.fish:
            final body = Rect.fromCenter(center: c, width: s * 2, height: s * 1.1);
            canvas.drawOval(body, _p..color = const Color(Tokens.colorCardFish));
            canvas.drawPath(
              Path()..addPolygon([
                body.centerRight - Offset(s * 0.1, 0),
                body.centerRight + Offset(s * 0.6, -s * 0.5),
                body.centerRight + Offset(s * 0.6, s * 0.5),
              ], true),
              _p..color = const Color(Tokens.colorCardFish),
            );
            canvas.drawCircle(
              body.centerLeft + Offset(s * 0.45, -s * 0.1),
              s * 0.12,
              _p..color = const Color(Tokens.colorCardPropInk),
            );
        }
    }
  }
}
