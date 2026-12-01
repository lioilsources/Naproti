import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// One clip of a sprite sheet: frame indexes into the atlas pages.
class SheetClip {
  const SheetClip(this.frames, {this.loop = false});

  final List<int> frames;
  final bool loop;
}

/// Decoded art of one figure or live picture from a world pack (specs/pack.md, L1 and L2).
///
/// L1 has only [still]; L2 adds atlas [pages] laid out row by row in a [grid] of full pages.
class SpriteSheet {
  SpriteSheet({
    required this.still,
    required this.frame,
    required this.pivot,
    this.pages = const [],
    this.grid = (0, 0),
    this.fps = 0,
    this.clips = const {},
  });

  final ui.Image still;

  /// Frame size in pixels of the pack density.
  final Size frame;

  /// Feet as a fraction of the frame (0.5, ~0.96 for figures; centre for pictures).
  final Offset pivot;
  final List<ui.Image> pages;

  /// Columns and rows of a full page.
  final (int, int) grid;
  final int fps;
  final Map<String, SheetClip> clips;

  bool get animated => pages.isNotEmpty && clips.isNotEmpty;

  /// Page holding frame [index].
  ui.Image page(int index) => pages[index ~/ (grid.$1 * grid.$2)];

  /// Source rectangle of frame [index] on its page.
  Rect source(int index) {
    final local = index % (grid.$1 * grid.$2);
    return Rect.fromLTWH((local % grid.$1) * frame.width, (local ~/ grid.$1) * frame.height, frame.width, frame.height);
  }

  /// Frame index of [clip] at [timeS] seconds since it started; holds the last frame of one-shot clips.
  int frameAt(String clip, double timeS) {
    final c = clips[clip];
    if (c == null || c.frames.isEmpty) return -1;
    final i = (timeS * fps).floor();
    return c.frames[c.loop ? i % c.frames.length : i.clamp(0, c.frames.length - 1)];
  }

  /// Length of [clip] in seconds.
  double duration(String clip) => (clips[clip]?.frames.length ?? 0) / (fps == 0 ? 1 : fps);

  int get bytes => [still, ...pages].fold(0, (sum, i) => sum + i.width * i.height * 4);

  void dispose() {
    still.dispose();
    for (final p in pages) {
      p.dispose();
    }
  }
}
