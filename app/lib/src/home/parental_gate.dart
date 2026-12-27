import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_kit/table_kit.dart';

/// Asks a grown-up before a purchase, a restore, a link out or deleting a profile (specs/meta.md, Rodičovská
/// brána). True when the right answer was given, false when the gate was left.
Future<bool> askParent(BuildContext context, {required Tuning tuning, required String locale, int? seed}) async {
  final ok = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      settings: const RouteSettings(name: '/gate'),
      pageBuilder: (ctx, _, _) => ParentalGateScreen(
        tuning: tuning,
        locale: locale,
        seed: seed ?? math.Random().nextInt(1 << 31),
        onDone: (ok) => Navigator.of(ctx).pop(ok),
      ),
    ),
  );
  return ok ?? false;
}

/// The gate: a times b written as words, a number pad, a few tries, then a wait.
class ParentalGateScreen extends StatefulWidget {
  const ParentalGateScreen({
    super.key,
    required this.tuning,
    required this.locale,
    required this.seed,
    required this.onDone,
  });

  final Tuning tuning;
  final String locale;
  final int seed;
  final ValueChanged<bool> onDone;

  @override
  State<ParentalGateScreen> createState() => _ParentalGateScreenState();
}

class _ParentalGateScreenState extends State<ParentalGateScreen> {
  late final ParentalGate _gate = ParentalGate(tuning: widget.tuning.meta.gate, seed: widget.seed);
  String _typed = '';
  Timer? _wake;

  @override
  void dispose() {
    _wake?.cancel();
    super.dispose();
  }

  String t(MessageKey k, [Map<String, Object> a = const {}]) => tr(widget.locale, k, a);

  String _word(int n) => t(MessageKey.values.byName('num$n'));

  void _key(String k) {
    if (_gate.waiting) return;
    setState(() {
      if (k == 'del') {
        if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
      } else if (_typed.length < 2) {
        _typed += k;
      }
    });
  }

  void _submit() {
    if (_typed.isEmpty || _gate.waiting) return;
    if (_gate.submit(int.parse(_typed))) {
      widget.onDone(true);
      return;
    }
    setState(() => _typed = '');
    if (_gate.waiting) {
      _wake?.cancel();
      _wake = Timer(Duration(seconds: widget.tuning.meta.gate.cooldownS), () {
        if (mounted) setState(_gate.endWait);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final button = widget.tuning.table.buttonDp;
    final waiting = _gate.waiting;
    Widget key(String k, {Glyph? glyph, VoidCallback? onTap}) => Padding(
      padding: const EdgeInsets.all(Tokens.spaceXs),
      child: glyph != null
          ? GlyphButton(key: ValueKey('gate-$k'), glyph: glyph, size: button * 1.2, strong: k == 'ok', onTap: onTap)
          : GestureDetector(
              key: ValueKey('gate-$k'),
              onTap: () => _key(k),
              child: Container(
                width: button * 1.2,
                height: button * 1.2,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(Tokens.colorUiButton)),
                child: Text(
                  k,
                  style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w700),
                ),
              ),
            ),
    );
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Tokens.spaceMd,
          pad.top + Tokens.spaceSm,
          Tokens.spaceMd,
          pad.bottom + Tokens.spaceMd,
        ),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: GlyphButton(
                key: const ValueKey('gate-leave'),
                glyph: Glyph.back,
                size: button,
                onTap: () => widget.onDone(false),
              ),
            ),
            const Spacer(),
            Text(
              t(MessageKey.gateTitle),
              style: const TextStyle(fontSize: Tokens.fontLg, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Text(
              waiting
                  ? t(MessageKey.gateWait)
                  : t(MessageKey.gateQuestion, {'a': _word(_gate.task.a), 'b': _word(_gate.task.b)}),
              key: const ValueKey('gate-question'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: Tokens.fontLg),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Text(
              _typed.isEmpty ? ' ' : _typed,
              key: const ValueKey('gate-typed'),
              style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final k in row) key(k)]),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                key('del', glyph: Glyph.undo, onTap: waiting ? null : () => _key('del')),
                key('0'),
                key('ok', glyph: Glyph.yes, onTap: waiting || _typed.isEmpty ? null : _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
