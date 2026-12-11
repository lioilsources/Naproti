import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

import 'avatar.dart';

/// The sticker album of one profile (specs/meta.md, Album): a sticker for every game finished in every world
/// (50 × 10) and the guides' medals for finished tutorials. It only shows; nothing can be bought or traded (R11).
class AlbumScreen extends StatefulWidget {
  const AlbumScreen({
    super.key,
    required this.tuning,
    required this.locale,
    required this.meta,
    required this.avatars,
    required this.onBack,
    this.guideArt = const {},
    this.profile,
  });

  final Tuning tuning;
  final String locale;
  final MetaState meta;
  final AvatarArt avatars;
  final VoidCallback onBack;
  final Map<GuideId, ui.Image> guideArt;

  /// The profile shown first; null = the first one.
  final int? profile;

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late int? _id = widget.profile ?? widget.meta.profiles.firstOrNull?.id;

  @override
  Widget build(BuildContext context) {
    final meta = widget.meta;
    final pad = MediaQuery.of(context).padding;
    final button = widget.tuning.table.buttonDp;
    final profile = _id == null ? null : meta.profile(_id!);
    final color = profileColor(profile?.color ?? 0);
    String t(MessageKey k) => tr(widget.locale, k);
    final medals = profile == null ? const <GameId>{} : meta.medals(profile.id);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(Tokens.spaceMd, pad.top + Tokens.spaceSm, Tokens.spaceMd, pad.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Semantics(
                  label: t(MessageKey.homeBack),
                  child: GlyphButton(
                    key: const ValueKey('back'),
                    glyph: Glyph.back,
                    size: button,
                    onTap: widget.onBack,
                  ),
                ),
                const SizedBox(width: Tokens.spaceMd),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final p in meta.profiles)
                          Padding(
                            padding: const EdgeInsets.only(right: Tokens.spaceSm),
                            child: GestureDetector(
                              key: ValueKey('album-${p.id}'),
                              onTap: () => setState(() => _id = p.id),
                              child: AvatarView(
                                size: button,
                                color: profileColor(p.color),
                                image: widget.avatars.images[p.avatar],
                                selected: p.id == _id,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.spaceMd),
            if (profile != null)
              Expanded(
                child: ListView(
                  children: [
                    Semantics(
                      label: t(MessageKey.albumMedals),
                      child: Wrap(
                        spacing: Tokens.spaceSm,
                        runSpacing: Tokens.spaceSm,
                        children: [
                          for (final g in GameId.values)
                            if (medals.contains(g))
                              GuideAvatar(
                                key: ValueKey('medal-${g.id}'),
                                guide: Guide.forGame(g).id,
                                size: button * 0.8,
                                art: widget.guideArt[Guide.forGame(g).id],
                              ),
                        ],
                      ),
                    ),
                    for (final w in WorldId.values) ...[
                      const SizedBox(height: Tokens.spaceMd),
                      Text(
                        '${t(MessageKey.values.byName('world${w.id[0].toUpperCase()}${w.id.substring(1)}'))}  '
                        '${GameId.values.where((g) => meta.hasSticker(profile.id, g, w)).length} / ${GameId.values.length}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: Tokens.spaceXs),
                      Wrap(
                        spacing: Tokens.spaceXs,
                        runSpacing: Tokens.spaceXs,
                        children: [
                          for (final g in GameId.values)
                            _Sticker(
                              key: ValueKey('sticker-${g.id}@${w.id}'),
                              size: button * 0.55,
                              color: meta.hasSticker(profile.id, g, w) ? color : null,
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: pad.bottom + Tokens.spaceMd),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One album slot: a star in the profile colour once collected, an empty outline before.
class _Sticker extends StatelessWidget {
  const _Sticker({super.key, required this.size, this.color});

  final double size;
  final Color? color;

  bool get collected => color != null;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Color(collected ? Tokens.colorUiApron : Tokens.colorUiBackground),
        borderRadius: BorderRadius.circular(Tokens.radiusSm),
        border: Border.all(color: const Color(Tokens.colorUiDisabled)),
      ),
      child: collected
          ? Padding(
              padding: EdgeInsets.all(size * 0.12),
              child: CustomPaint(painter: GlyphPainter(Glyph.star, color!)),
            )
          : null,
    ),
  );
}
