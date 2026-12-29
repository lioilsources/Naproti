import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

import 'packs.dart';
import 'pass.dart';
import 'shop.dart';

/// The shop (specs/meta.md, Odemčení): everything at the top, the Ol1n Pass under it, then the categories of games with a row of
/// previews each, then the worlds; restore, rating and the statistics switch at the bottom. Prices come from the store. [focus] scrolls to the
/// pack of the locked game or world that opened the page.
class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    required this.tuning,
    required this.locale,
    required this.shop,
    required this.onBack,
    this.focus,
    this.guideArt = const {},
    this.onRate,
  });

  final Tuning tuning;
  final String locale;
  final Shop shop;
  final VoidCallback onBack;

  /// "Rate the app": the app puts its parental gate in front and opens the store page; null hides the row.
  final VoidCallback? onRate;
  final String? focus;
  final Map<GuideId, ui.Image> guideArt;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

/// Preview pictures from the MacBook (Prompts/01-SHOP_PREVIEWS_HANDOFF.md); missing ones are drawn.
String gamePreview(GameId g) => 'assets/shop/games/${g.id}.webp';
String worldPreview(WorldId w) => 'assets/shop/worlds/${w.id}.webp';

Color guideColor(GuideId g) => Color(switch (g) {
  GuideId.sova => Tokens.colorGuideSovaBg,
  GuideId.lisak => Tokens.colorGuideLisakBg,
  GuideId.zajic => Tokens.colorGuideZajicBg,
  GuideId.bobr => Tokens.colorGuideBobrBg,
  GuideId.veverka => Tokens.colorGuideVeverkaBg,
});

class _ShopScreenState extends State<ShopScreen> {
  final Map<String, GlobalKey> _keys = {for (final p in shopPacks) p: GlobalKey()};

  Shop get _shop => widget.shop;

  @override
  void initState() {
    super.initState();
    _shop.addListener(_changed);
    _shop.load();
    final focus = _keys[widget.focus];
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = focus.currentContext;
        if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: 0.1);
      });
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _shop.removeListener(_changed);
    super.dispose();
  }

  String t(MessageKey k, [Map<String, Object> a = const {}]) => tr(widget.locale, k, a);

  String _name(GameId g) => t(MessageKey.values.byName('game${_cap(g.id)}'));

  /// Buy button of [pack], or "yours" once bought.
  Widget _buy(String pack, {bool strong = false}) {
    if (_shop.unlocks.owns(pack)) {
      return _Chip(key: ValueKey('have-$pack'), label: t(MessageKey.shopHave));
    }
    final busy = _shop.buying != null && _shop.buying == (pack == allPack ? _shop.unlocks.allProduct : productOf(pack));
    return _Button(
      key: ValueKey('buy-$pack'),
      label: busy ? '…' : t(MessageKey.shopBuy, {'price': _shop.priceOf(pack) ?? '…'}),
      strong: strong,
      onTap: _shop.canBuy(pack) ? () => _shop.buy(pack, from: widget.focus != null ? 'locked' : 'shop') : null,
    );
  }

  /// The Ol1n Pass (Prompts/02-PASS_PLAN.md): the offer, or who owns it and where else it opens. Hidden in a
  /// build without the Pass or before the store answers.
  Widget _pass() {
    final p = _shop.pass;
    if (p == null) return const SizedBox.shrink();
    final state = p.state.value;
    final catalog = p.catalog;
    final names = [
      for (final a in catalog?.appsWithPass ?? const [])
        if (a.slug != passSlug) a.name,
    ];
    if (_shop.hasPass) {
      return _Card(
        key: const ValueKey('pass-owned'),
        color: const Color(Tokens.colorUiApronActive),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(MessageKey.shopPassOwned),
              style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
            ),
            if (names.isNotEmpty) ...[
              const SizedBox(height: Tokens.spaceXs),
              Text('${t(MessageKey.shopPassOwnedApps)} ${names.join(' · ')}'),
            ],
          ],
        ),
      );
    }
    final offer = PassOffer.of(state, catalog);
    if (offer == null) return const SizedBox.shrink();
    return _Card(
      key: const ValueKey('pass-offer'),
      color: const Color(Tokens.colorUiApron),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t(MessageKey.shopPassTitle),
            style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Tokens.spaceXs),
          Text(t(MessageKey.shopPassBody)),
          if (offer.apps.isNotEmpty) ...[
            const SizedBox(height: Tokens.spaceSm),
            Text(t(MessageKey.shopPassApps), style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final a in offer.apps)
              Text(
                a.unlocks.isEmpty ? a.name : '${a.name} · ${a.unlocks.join(' · ')}',
                key: ValueKey('pass-app-${a.slug}'),
              ),
          ],
          if (offer.valueUsd != null) ...[
            const SizedBox(height: Tokens.spaceSm),
            Text(
              t(MessageKey.shopPassValue, {'value': offer.valueUsd!, 'price': offer.priceUsd!}),
              key: const ValueKey('pass-value'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(Tokens.colorUiTextMuted)),
            ),
          ],
          const SizedBox(height: Tokens.spaceSm),
          _Button(
            key: const ValueKey('buy-pass'),
            label: _shop.passBusy ? '…' : t(MessageKey.shopPassBuy, {'price': offer.price}),
            onTap: _shop.canBuyPass ? _shop.buyPass : null,
          ),
        ],
      ),
    );
  }

  /// Under the pack of a locked game or world: the Pass as the second choice, after the pack itself.
  Widget _passAlso(String pack) {
    final p = _shop.pass;
    if (p == null || pack != widget.focus || _shop.unlocks.owns(pack)) return const SizedBox.shrink();
    final offer = PassOffer.of(p.state.value, p.catalog);
    if (offer == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Tokens.spaceSm),
      child: _Button(
        key: ValueKey('pass-also-$pack'),
        label: t(MessageKey.shopPassOr, {'price': offer.price}),
        onTap: _shop.canBuyPass ? _shop.buyPass : null,
      ),
    );
  }

  Widget _all() {
    final s = _shop;
    final price = s.priceOf(allPack);
    final full = s.allFullPrice;
    return _Card(
      color: const Color(Tokens.colorUiApronActive),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t(MessageKey.shopAllTitle),
            style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Tokens.spaceXs),
          Text(t(MessageKey.shopAllBody)),
          const SizedBox(height: Tokens.spaceSm),
          SizedBox(
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in GuideId.values)
                  Padding(
                    padding: const EdgeInsets.only(right: Tokens.spaceXs),
                    child: GuideAvatar(guide: g, size: 64, art: widget.guideArt[g]),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Tokens.spaceSm),
          if (!s.unlocks.full && full != null && price != null && full != price)
            Text(
              full,
              key: const ValueKey('all-full-price'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(Tokens.colorUiTextMuted), decoration: TextDecoration.lineThrough),
            ),
          _buy(allPack, strong: true),
        ],
      ),
    );
  }

  Widget _category(GuideId guide) {
    final pack = categoryPack[guide]!;
    final games = gamesOf(guide);
    return _Card(
      key: _keys[pack],
      color: guideColor(guide),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GuideAvatar(guide: guide, size: 56, art: widget.guideArt[guide]),
              const SizedBox(width: Tokens.spaceSm),
              Expanded(
                child: Text(
                  t(MessageKey.values.byName('shopPack${_cap(pack)}')),
                  style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: Tokens.spaceSm),
          SizedBox(
            height: _GamePreview.height,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in games)
                  Padding(
                    padding: const EdgeInsets.only(right: Tokens.spaceSm),
                    child: _GamePreview(
                      key: ValueKey('preview-${g.id.id}'),
                      game: g.id,
                      name: _name(g.id),
                      free: g.free ? t(MessageKey.shopFree) : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Tokens.spaceSm),
          _buy(pack),
          _passAlso(pack),
        ],
      ),
    );
  }

  Widget _world(WorldId w) {
    final pack = worldPack(w);
    return _Card(
      key: _keys[pack],
      color: const Color(Tokens.colorUiApron),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: _Preview(
              asset: worldPreview(w),
              fallback: Center(
                child: Text(
                  t(MessageKey.values.byName('world${_cap(w.id)}')),
                  style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          const SizedBox(height: Tokens.spaceSm),
          Text(
            t(MessageKey.values.byName('world${_cap(w.id)}')),
            style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
          ),
          Text(t(MessageKey.shopWorldBody), style: const TextStyle(color: Color(Tokens.colorUiTextMuted))),
          const SizedBox(height: Tokens.spaceSm),
          _buy(pack),
          _passAlso(pack),
        ],
      ),
    );
  }

  Widget _heading(MessageKey k) => Padding(
    padding: const EdgeInsets.only(top: Tokens.spaceLg, bottom: Tokens.spaceSm),
    child: Text(
      t(k),
      style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final s = _shop;
    final note = switch (s.status) {
      ShopStatus.unavailable => t(MessageKey.shopUnavailable),
      ShopStatus.failed => t(MessageKey.shopFailed),
      ShopStatus.pending => t(MessageKey.shopPending),
      _ => s.unlocks.full && !s.hasPass ? t(MessageKey.shopOwned) : '',
    };
    final canRestore = s.status != ShopStatus.busy && s.status != ShopStatus.loading;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(Tokens.spaceMd, pad.top + Tokens.spaceSm, Tokens.spaceMd, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GlyphButton(
                  key: const ValueKey('shop-back'),
                  glyph: Glyph.back,
                  size: widget.tuning.table.buttonDp,
                  onTap: widget.onBack,
                ),
                const SizedBox(width: Tokens.spaceSm),
                Expanded(
                  child: Text(
                    t(MessageKey.shopTitle),
                    style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            if (note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Tokens.spaceXs),
                child: Text(note, key: const ValueKey('shop-note'), textAlign: TextAlign.center),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(top: Tokens.spaceSm, bottom: pad.bottom + Tokens.spaceLg),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _all(),
                        _pass(),
                        _heading(MessageKey.shopGames),
                        for (final g in GuideId.values) _category(g),
                        _heading(MessageKey.shopWorlds),
                        for (final w in paidWorlds) _world(w),
                        const SizedBox(height: Tokens.spaceMd),
                        _Button(
                          key: const ValueKey('shop-restore'),
                          label: t(MessageKey.shopRestore),
                          onTap: canRestore ? s.restore : null,
                        ),
                        if (widget.onRate != null) ...[
                          const SizedBox(height: Tokens.spaceSm),
                          _Button(
                            key: const ValueKey('shop-rate'),
                            label: t(MessageKey.shopRate),
                            onTap: widget.onRate,
                          ),
                        ],
                        // Anonymous statistics (docs/telemetry.md): shown only in a build that can send.
                        // Off wipes the queue at once.
                        if (Telemetry.isConfigured) ...[
                          const SizedBox(height: Tokens.spaceSm),
                          Semantics(
                            toggled: Telemetry.isEnabled,
                            child: _Button(
                              key: const ValueKey('shop-stats'),
                              label: t(Telemetry.isEnabled ? MessageKey.shopStatsOn : MessageKey.shopStatsOff),
                              onTap: () async {
                                await Telemetry.setEnabled(!Telemetry.isEnabled);
                                _changed();
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: Tokens.spaceXs),
                            child: Text(
                              t(MessageKey.shopStatsHint),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: Tokens.fontSm, color: Color(Tokens.colorUiTextMuted)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _cap(String id) => id.split('_').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join();

class _Card extends StatelessWidget {
  const _Card({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: Tokens.spaceMd),
    padding: const EdgeInsets.all(Tokens.spaceMd),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Tokens.radiusMd)),
    child: child,
  );
}

/// A bundled picture, or [fallback] while the MacBook has not delivered it.
class _Preview extends StatelessWidget {
  const _Preview({required this.asset, required this.fallback});

  final String asset;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Tokens.radiusMd),
    child: ColoredBox(
      color: const Color(Tokens.colorUiScrim),
      child: Image.asset(asset, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
    ),
  );
}

class _GamePreview extends StatelessWidget {
  const _GamePreview({super.key, required this.game, required this.name, this.free});

  static const double width = 112, height = 196;

  final GameId game;
  final String name;
  final String? free;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Preview(
                asset: gamePreview(game),
                fallback: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Tokens.spaceXs),
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              if (free != null)
                Positioned(
                  top: Tokens.spaceXs,
                  left: Tokens.spaceXs,
                  child: _Chip(label: free!),
                ),
            ],
          ),
        ),
        const SizedBox(height: Tokens.spaceXs),
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceSm, vertical: Tokens.spaceXs),
    decoration: BoxDecoration(
      color: const Color(Tokens.colorUiAccent),
      borderRadius: BorderRadius.circular(Tokens.radiusMd),
    ),
    child: Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w700, color: Color(Tokens.colorUiBackground)),
    ),
  );
}

class _Button extends StatelessWidget {
  const _Button({super.key, required this.label, required this.onTap, this.strong = false});

  final String label;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceMd, vertical: Tokens.spaceSm),
        decoration: BoxDecoration(
          color: Color(!on ? Tokens.colorUiDisabled : (strong ? Tokens.colorUiButtonStrong : Tokens.colorUiButton)),
          borderRadius: BorderRadius.circular(Tokens.radiusMd),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: Color(strong && on ? Tokens.colorUiBackground : Tokens.colorUiText),
          ),
        ),
      ),
    );
  }
}
