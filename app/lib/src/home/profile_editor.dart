import 'package:flutter/widgets.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

import 'avatar.dart';

/// Makes or edits a profile without typing (specs/meta.md, Profily): pick an avatar and a colour.
class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    super.key,
    required this.tuning,
    required this.locale,
    required this.avatars,
    required this.onSave,
    required this.onCancel,
    this.profile,
    this.onDelete,
  });

  final Tuning tuning;
  final String locale;
  final AvatarArt avatars;
  final Profile? profile;
  final void Function(String avatar, int color) onSave;
  final VoidCallback onCancel;

  /// Null for a new profile.
  final VoidCallback? onDelete;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late String _avatar = widget.profile?.avatar ?? (widget.avatars.ids.isEmpty ? '' : widget.avatars.ids.first);
  late int _color = widget.profile?.color ?? 0;
  bool _confirmDelete = false;

  @override
  Widget build(BuildContext context) {
    final dp = widget.tuning.meta.avatarDp.toDouble();
    final button = widget.tuning.table.buttonDp.toDouble();
    final pad = MediaQuery.of(context).padding;
    String t(MessageKey k) => tr(widget.locale, k);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Tokens.spaceMd,
          pad.top + Tokens.spaceMd,
          Tokens.spaceMd,
          pad.bottom + Tokens.spaceMd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Semantics(
                label: t(widget.profile == null ? MessageKey.homeAdd : MessageKey.homeEdit),
                child: AvatarView(size: dp * 1.5, color: profileColor(_color), image: widget.avatars.images[_avatar]),
              ),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Tokens.spaceSm,
              children: [
                for (var i = 0; i < profileColors.length; i++)
                  GestureDetector(
                    key: ValueKey('color-$i'),
                    onTap: () => setState(() => _color = i),
                    child: AvatarView(size: button, color: profileColor(i), selected: i == _color),
                  ),
              ],
            ),
            const SizedBox(height: Tokens.spaceMd),
            Expanded(
              child: GridView.extent(
                maxCrossAxisExtent: dp,
                mainAxisSpacing: Tokens.spaceSm,
                crossAxisSpacing: Tokens.spaceSm,
                children: [
                  for (final id in widget.avatars.ids)
                    GestureDetector(
                      key: ValueKey('avatar-$id'),
                      onTap: () => setState(() => _avatar = id),
                      child: AvatarView(
                        size: dp,
                        color: profileColor(_color),
                        image: widget.avatars.images[id],
                        selected: id == _avatar,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: _confirmDelete
                  ? [
                      // Deleting drops the album too: ask once more. M7-S7 puts the parental gate here.
                      Semantics(
                        label: t(MessageKey.homeDelete),
                        child: GlyphButton(
                          key: const ValueKey('delete-yes'),
                          glyph: Glyph.yes,
                          size: button,
                          strong: true,
                          onTap: widget.onDelete,
                        ),
                      ),
                      GlyphButton(glyph: Glyph.no, size: button, onTap: () => setState(() => _confirmDelete = false)),
                    ]
                  : [
                      Semantics(
                        label: t(MessageKey.homeBack),
                        child: GlyphButton(glyph: Glyph.back, size: button, onTap: widget.onCancel),
                      ),
                      if (widget.onDelete != null)
                        Semantics(
                          label: t(MessageKey.homeDelete),
                          child: GlyphButton(
                            key: const ValueKey('delete'),
                            glyph: Glyph.no,
                            size: button,
                            onTap: () => setState(() => _confirmDelete = true),
                          ),
                        ),
                      Semantics(
                        label: t(widget.profile == null ? MessageKey.homeAdd : MessageKey.homeEdit),
                        child: GlyphButton(
                          key: const ValueKey('save'),
                          glyph: Glyph.yes,
                          size: button,
                          strong: true,
                          onTap: () => widget.onSave(_avatar, _color),
                        ),
                      ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}
