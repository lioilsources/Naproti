import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_kit/table_kit.dart';

import '../packs.dart';

/// The profile palette (design/tokens.json → color.profile); a profile's `color` indexes it (specs/meta.md).
const List<int> profileColors = [
  Tokens.colorProfileP0,
  Tokens.colorProfileP1,
  Tokens.colorProfileP2,
  Tokens.colorProfileP3,
  Tokens.colorProfileP4,
  Tokens.colorProfileP5,
];

Color profileColor(int index) => Color(profileColors[index % profileColors.length]);

/// Avatars to choose from: the Farma cast with its stills (bundled pack), so they exist offline from day one.
class AvatarArt {
  AvatarArt._(this._skin, this.ids, this.images);

  static Future<AvatarArt> load() async {
    final skin = await Skin.open(WorldId.farma.id, bundledPacks[WorldId.farma.id]);
    final ids = [for (final m in skin.pack.cast) m.id];
    final images = <String, ui.Image>{for (final id in ids) id: ?await skin.castPortrait(id)};
    return AvatarArt._(skin, ids, images);
  }

  /// No art (tests): avatars are plain colour discs.
  static final AvatarArt none = AvatarArt._(null, const [], const {});

  final Skin? _skin;
  final List<String> ids;
  final Map<String, ui.Image> images;

  void dispose() => _skin?.dispose();
}

/// A round avatar: the picture in a ring of the profile colour; a glyph instead of a picture for guest and guide.
class AvatarView extends StatelessWidget {
  const AvatarView({super.key, required this.size, required this.color, this.image, this.glyph, this.selected = false});

  final double size;
  final Color color;
  final ui.Image? image;
  final Glyph? glyph;
  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: selected ? Border.all(color: const Color(Tokens.colorUiAccent), width: size * 0.08) : null,
      ),
      child: Padding(
        padding: EdgeInsets.all(size * 0.1),
        child: ClipOval(
          child: ColoredBox(
            color: const Color(Tokens.colorUiApron),
            child: image != null
                ? RawImage(image: image, fit: BoxFit.cover, alignment: Alignment.topCenter)
                : glyph != null
                ? Padding(
                    padding: EdgeInsets.all(size * 0.16),
                    child: CustomPaint(painter: GlyphPainter(glyph!, const Color(Tokens.colorUiText))),
                  )
                : const SizedBox.expand(),
          ),
        ),
      ),
    ),
  );
}
