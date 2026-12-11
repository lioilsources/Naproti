import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

import 'shop.dart';

/// The purchase page behind the parental gate (specs/meta.md, Odemčení): what the purchase gives, the price
/// from the store, buy and restore. Once everything is unlocked it says thanks; back returns home.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, required this.tuning, required this.locale, required this.shop, required this.onBack});

  final Tuning tuning;
  final String locale;
  final Shop shop;
  final VoidCallback onBack;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  Shop get _shop => widget.shop;

  @override
  void initState() {
    super.initState();
    _shop.addListener(_changed);
    if (!_shop.owned) _shop.load();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _shop.removeListener(_changed);
    super.dispose();
  }

  String t(MessageKey k, [Map<String, Object> a = const {}]) => tr(widget.locale, k, a);

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final button = widget.tuning.table.buttonDp;
    final s = _shop;
    final note = s.owned
        ? t(MessageKey.shopOwned)
        : switch (s.status) {
            ShopStatus.unavailable => t(MessageKey.shopUnavailable),
            ShopStatus.failed => t(MessageKey.shopFailed),
            ShopStatus.pending => t(MessageKey.shopPending),
            _ => '',
          };
    final canBuy = !s.owned && s.price != null && (s.status == ShopStatus.ready || s.status == ShopStatus.failed);
    final canRestore = !s.owned && s.status != ShopStatus.busy && s.status != ShopStatus.loading;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Tokens.spaceLg,
          pad.top + Tokens.spaceSm,
          Tokens.spaceLg,
          pad.bottom + Tokens.spaceLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: GlyphButton(
                key: const ValueKey('shop-back'),
                glyph: Glyph.back,
                size: button,
                onTap: widget.onBack,
              ),
            ),
            const Spacer(),
            Text(
              t(MessageKey.shopTitle),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Text(t(MessageKey.shopBody), textAlign: TextAlign.center),
            const SizedBox(height: Tokens.spaceLg),
            Text(note, key: const ValueKey('shop-note'), textAlign: TextAlign.center),
            const Spacer(),
            _Button(
              key: const ValueKey('shop-buy'),
              label: t(MessageKey.shopBuy, {'price': s.price ?? '…'}),
              strong: true,
              onTap: canBuy ? s.buy : null,
            ),
            const SizedBox(height: Tokens.spaceSm),
            _Button(
              key: const ValueKey('shop-restore'),
              label: t(MessageKey.shopRestore),
              onTap: canRestore ? s.restore : null,
            ),
          ],
        ),
      ),
    );
  }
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
