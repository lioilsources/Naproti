import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:sound_kit/sound_kit.dart';
import 'package:table_api/table_api.dart' show Seat;
import 'package:table_kit/table_kit.dart';
import 'package:tg_blechy/tg_blechy.dart' show BlechyGame;
import 'package:tg_bowling/tg_bowling.dart' show BowlingGame;
import 'package:tg_cara/tg_cara.dart' show CaraGame;
import 'package:tg_clovece/tg_clovece.dart' show CloveceGame;
import 'package:tg_ctyri/tg_ctyri.dart';
import 'package:tg_dama/tg_dama.dart';
import 'package:tg_desetitisic/tg_desetitisic.dart' show DesetitisicGame;
import 'package:tg_domino/tg_domino.dart' show DominoGame;
import 'package:tg_had/tg_had.dart' show HadGame;
import 'package:tg_halma/tg_halma.dart' show HalmaGame;
import 'package:tg_hokej/tg_hokej.dart';
import 'package:tg_kdodriv/tg_kdodriv.dart' show KdodrivGame;
import 'package:tg_knofliky/tg_knofliky.dart' show KnoflikyGame;
import 'package:tg_kostky/tg_kostky.dart';
import 'package:tg_krabicka/tg_krabicka.dart' show KrabickaGame;
import 'package:tg_krtek/tg_krtek.dart' show KrtekGame;
import 'package:tg_kulecnik/tg_kulecnik.dart' show KulecnikGame;
import 'package:tg_kulicky/tg_kulicky.dart' show KulickyGame;
import 'package:tg_kvarteto/tg_kvarteto.dart' show KvartetoGame;
import 'package:tg_machacek/tg_machacek.dart' show MachacekGame;
import 'package:tg_mankala/tg_mankala.dart' show MankalaGame;
import 'package:tg_minigolf/tg_minigolf.dart' show MinigolfGame;
import 'package:tg_mlyn/tg_mlyn.dart' show MlynGame;
import 'package:tg_ovecky/tg_ovecky.dart';
import 'package:tg_petanque/tg_petanque.dart' show PetanqueGame;
import 'package:tg_petr/tg_petr.dart' show PetrGame;
import 'package:tg_pexeso/tg_pexeso.dart';
import 'package:tg_pinkani/tg_pinkani.dart' show PinkaniGame;
import 'package:tg_piskvorky/tg_piskvorky.dart';
import 'package:tg_placacka/tg_placacka.dart' show PlacackaGame;
import 'package:tg_plechovky/tg_plechovky.dart' show PlechovkyGame;
import 'package:tg_postreh/tg_postreh.dart' show PostrehGame;
import 'package:tg_posuvne/tg_posuvne.dart' show PosuvneGame;
import 'package:tg_prase/tg_prase.dart' show PraseGame;
import 'package:tg_prebijena/tg_prebijena.dart' show PrebijenaGame;
import 'package:tg_pretahovana/tg_pretahovana.dart' show PretahovanaGame;
import 'package:tg_prsi/tg_prsi.dart' show PrsiGame;
import 'package:tg_reversi/tg_reversi.dart';
import 'package:tg_rybky/tg_rybky.dart' show RybkyGame;
import 'package:tg_rychlik/tg_rychlik.dart' show RychlikGame;
import 'package:tg_sachy/tg_sachy.dart' show SachyGame;
import 'package:tg_sipky/tg_sipky.dart' show SipkyGame;
import 'package:tg_sirky/tg_sirky.dart';
import 'package:tg_sneci/tg_sneci.dart' show SneciGame;
import 'package:tg_soupana/tg_soupana.dart' show SoupanaGame;
import 'package:tg_tecky/tg_tecky.dart' show TeckyGame;
import 'package:tg_trefa/tg_trefa.dart' show TrefaGame;
import 'package:tg_vrhcaby/tg_vrhcaby.dart' show VrhcabyGame;
import 'package:tg_zajic/tg_zajic.dart' show ZajicGame;
import 'package:tg_zebriky/tg_zebriky.dart' show ZebrikyGame;

import 'audio.dart';
import 'bench.dart';
import 'credits.dart';
import 'rules.dart';
import 'fair_chip.dart';
import 'packs.dart';

/// Games the app can launch; the rest of the catalog shows grey in the Gallery (NAPROTI_PLAN 12).
final Map<GameId, Widget Function(TableSetup setup, VoidCallback onExit, Skin skin)> playableGames = {
  GameId.dama: (setup, onExit, skin) => DamaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.pexeso: (setup, onExit, skin) => PexesoGame(setup: setup, onExit: onExit, skin: skin),
  GameId.kostky: (setup, onExit, skin) => KostkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.ovecky: (setup, onExit, skin) => OveckyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.hokej: (setup, onExit, skin) => HokejGame(setup: setup, onExit: onExit, skin: skin),
  GameId.ctyri: (setup, onExit, skin) => CtyriGame(setup: setup, onExit: onExit, skin: skin),
  GameId.reversi: (setup, onExit, skin) => ReversiGame(setup: setup, onExit: onExit, skin: skin),
  GameId.mlyn: (setup, onExit, skin) => MlynGame(setup: setup, onExit: onExit, skin: skin),
  GameId.piskvorky: (setup, onExit, skin) => PiskvorkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.sirky: (setup, onExit, skin) => SirkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.mankala: (setup, onExit, skin) => MankalaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.halma: (setup, onExit, skin) => HalmaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.clovece: (setup, onExit, skin) => CloveceGame(setup: setup, onExit: onExit, skin: skin),
  GameId.zebriky: (setup, onExit, skin) => ZebrikyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.sneci: (setup, onExit, skin) => SneciGame(setup: setup, onExit: onExit, skin: skin),
  GameId.sachy: (setup, onExit, skin) => SachyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.tecky: (setup, onExit, skin) => TeckyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.vrhcaby: (setup, onExit, skin) => VrhcabyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.zajic: (setup, onExit, skin) => ZajicGame(setup: setup, onExit: onExit, skin: skin),
  GameId.prebijena: (setup, onExit, skin) => PrebijenaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.desetitisic: (setup, onExit, skin) => DesetitisicGame(setup: setup, onExit: onExit, skin: skin),
  GameId.prase: (setup, onExit, skin) => PraseGame(setup: setup, onExit: onExit, skin: skin),
  GameId.placacka: (setup, onExit, skin) => PlacackaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.postreh: (setup, onExit, skin) => PostrehGame(setup: setup, onExit: onExit, skin: skin),
  GameId.pretahovana: (setup, onExit, skin) => PretahovanaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.posuvne: (setup, onExit, skin) => PosuvneGame(setup: setup, onExit: onExit, skin: skin),
  GameId.trefa: (setup, onExit, skin) => TrefaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.krabicka: (setup, onExit, skin) => KrabickaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.rychlik: (setup, onExit, skin) => RychlikGame(setup: setup, onExit: onExit, skin: skin),
  GameId.petr: (setup, onExit, skin) => PetrGame(setup: setup, onExit: onExit, skin: skin),
  GameId.prsi: (setup, onExit, skin) => PrsiGame(setup: setup, onExit: onExit, skin: skin),
  GameId.kvarteto: (setup, onExit, skin) => KvartetoGame(setup: setup, onExit: onExit, skin: skin),
  GameId.machacek: (setup, onExit, skin) => MachacekGame(setup: setup, onExit: onExit, skin: skin),
  GameId.domino: (setup, onExit, skin) => DominoGame(setup: setup, onExit: onExit, skin: skin),
  GameId.kulicky: (setup, onExit, skin) => KulickyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.cara: (setup, onExit, skin) => CaraGame(setup: setup, onExit: onExit, skin: skin),
  GameId.kulecnik: (setup, onExit, skin) => KulecnikGame(setup: setup, onExit: onExit, skin: skin),
  GameId.krtek: (setup, onExit, skin) => KrtekGame(setup: setup, onExit: onExit, skin: skin),
  GameId.sipky: (setup, onExit, skin) => SipkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.minigolf: (setup, onExit, skin) => MinigolfGame(setup: setup, onExit: onExit, skin: skin),
  GameId.had: (setup, onExit, skin) => HadGame(setup: setup, onExit: onExit, skin: skin),
  GameId.bowling: (setup, onExit, skin) => BowlingGame(setup: setup, onExit: onExit, skin: skin),
  GameId.pinkani: (setup, onExit, skin) => PinkaniGame(setup: setup, onExit: onExit, skin: skin),
  GameId.soupana: (setup, onExit, skin) => SoupanaGame(setup: setup, onExit: onExit, skin: skin),
  GameId.blechy: (setup, onExit, skin) => BlechyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.knofliky: (setup, onExit, skin) => KnoflikyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.kdodriv: (setup, onExit, skin) => KdodrivGame(setup: setup, onExit: onExit, skin: skin),
  GameId.plechovky: (setup, onExit, skin) => PlechovkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.rybky: (setup, onExit, skin) => RybkyGame(setup: setup, onExit: onExit, skin: skin),
  GameId.petanque: (setup, onExit, skin) => PetanqueGame(setup: setup, onExit: onExit, skin: skin),
};

/// A world's pack: bundled with the app (`assets/packs/<world>/`), else downloaded into [store] (specs/pack.md);
/// a world without one is L0.
Future<Skin> openSkin(WorldId world, Tuning tuning, [PackStore? store]) async =>
    Skin.open(world.id, store != null ? await store.sourceFor(world.id) : bundledPacks[world.id], tuning: tuning);

/// The guides' stills from pack-guides when it is bundled (`assets/packs/guides/`, specs/pack.md); empty = L0.
Future<Map<GuideId, ui.Image>> loadGuideArt(Skin guides) async => {
  for (final g in GuideId.values) g: ?await guides.guidePortrait(g),
};

/// Debug list of every catalog game with world, seat mode, seed, AI level and seesaw variant.
class Gallery extends StatefulWidget {
  const Gallery({super.key, required this.tuning, required this.locale, this.sound = const SilentSound()});

  final Tuning tuning;
  final String locale;
  final TableSound sound;

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  SeatMode _mode = SeatMode.naproti;
  WorldId _world = WorldId.farma;
  int _seed = 1, _level = 3;
  TiltFigures _tilt = TiltFigures.owner;
  bool _noSwing = false;
  bool _tutorial = false;
  bool _comments = true;
  bool _rules = false;
  Handicap _handicap = Handicap.none;
  late final WorldSkins _skins = WorldSkins(
    (id) => openSkin(WorldId.values.firstWhere((w) => w.id == id), widget.tuning, _store),
  );
  Skin? _guides;
  Map<GuideId, ui.Image> _guideArt = const {};

  /// Downloaded worlds (specs/pack.md → Stahování); null until opened or when the app support dir is unavailable.
  PackStore? _store;
  Set<String> _installed = const {};

  /// The world being downloaded and its progress 0–1; games do not start meanwhile (R10).
  WorldId? _busy;
  double _progress = 0;
  WorldId? _failed;

  @override
  void initState() {
    super.initState();
    _openStore();
  }

  Future<void> _openStore() async {
    try {
      final store = await openPackStore(widget.tuning);
      final installed = (await store.installed()).keys.toSet();
      if (mounted) {
        setState(() {
          _store = store;
          _installed = installed;
        });
      }
    } on Object {
      // no app support dir (e.g. tests): bundled worlds only, the rest is L0
    }
  }

  Future<void> _download(WorldId world) async {
    final store = _store;
    if (store == null || _busy != null) return;
    setState(() {
      _busy = world;
      _progress = 0;
      _failed = null;
    });
    try {
      await for (final p in store.install(world.id)) {
        if (mounted) setState(() => _progress = p);
      }
      _skins.forget(world.id);
      _installed = (await store.installed()).keys.toSet();
    } on Object {
      _failed = world;
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _remove(WorldId world) async {
    final store = _store;
    if (store == null || _busy != null) return;
    _skins.forget(world.id);
    await store.remove(world.id);
    final installed = (await store.installed()).keys.toSet();
    if (mounted) setState(() => _installed = installed);
  }

  /// The download or remove chip of the chosen world; none for bundled worlds and worlds without a release.
  Widget? _packChip() {
    final store = _store;
    if (store == null || store.isBundled(_world.id)) return null;
    if (_installed.contains(_world.id)) {
      return _Chip(label: t(MessageKey.galleryRemoveWorld), on: false, onTap: () => _remove(_world));
    }
    if (!store.canDownload(_world.id)) return null;
    final busy = _busy == _world;
    return _Chip(
      label: busy
          ? t(MessageKey.galleryDownloading, {'n': (_progress * 100).floor()})
          : t(_failed == _world ? MessageKey.galleryDownloadFailed : MessageKey.galleryDownload),
      glyph: Glyph.download,
      on: busy,
      onTap: () => _download(_world),
    );
  }

  @override
  void dispose() {
    _skins.dispose();
    _guides?.dispose();
    super.dispose();
  }

  String t(MessageKey k, [Map<String, Object> a = const {}]) => tr(widget.locale, k, a);

  TableSetup get _setup => TableSetup(
    tuning: widget.tuning,
    locale: widget.locale,
    mode: _mode,
    seed: _seed,
    aiLevel: _level,
    world: _world,
    tiltFigures: _tilt,
    noSwing: _noSwing || MediaQuery.of(context).disableAnimations,
    tutorial: _tutorial,
    sound: widget.sound,
    handicap: _handicap,
    comments: _comments,
    guideArt: _guideArt,
  );

  void _open(Widget Function(BuildContext) page) =>
      Navigator.of(context).push(PageRouteBuilder<void>(pageBuilder: (context, _, _) => page(context)));

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: Padding(
        padding: EdgeInsets.fromLTRB(Tokens.spaceMd, pad.top + Tokens.spaceMd, Tokens.spaceMd, pad.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(MessageKey.galleryTitle),
              style: const TextStyle(fontSize: Tokens.fontXl, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Tokens.spaceSm),
            Wrap(
              spacing: Tokens.spaceSm,
              runSpacing: Tokens.spaceSm,
              children: [
                for (final m in SeatMode.values)
                  _Chip(
                    label: t(switch (m) {
                      SeatMode.naproti => MessageKey.seatsNaproti,
                      SeatMode.solo => MessageKey.seatsSolo,
                      SeatMode.loutky => MessageKey.seatsLoutky,
                    }),
                    on: _mode == m,
                    onTap: () => setState(() => _mode = m),
                  ),
                _Chip(
                  label: '${t(MessageKey.galleryWorld)}: ${t(MessageKey.values.byName('world${_cap(_world.id)}'))}',
                  on: true,
                  onTap: () => setState(() => _world = WorldId.values[(_world.index + 1) % WorldId.values.length]),
                ),
                ?_packChip(),
                _Chip(label: '${t(MessageKey.gallerySeed)}: $_seed', on: true, onTap: () => setState(() => _seed++)),
                _Chip(
                  label: '${t(MessageKey.galleryLevel)}: $_level',
                  on: true,
                  onTap: () => setState(() => _level = _level % 5 + 1),
                ),
                _Chip(
                  label: t(_tilt == TiltFigures.owner ? MessageKey.galleryTiltOwner : MessageKey.galleryTiltTurn),
                  on: true,
                  onTap: () => setState(() => _tilt = TiltFigures.values[(_tilt.index + 1) % 2]),
                ),
                _Chip(
                  label: t(MessageKey.galleryNoSwing),
                  on: _noSwing,
                  onTap: () => setState(() => _noSwing = !_noSwing),
                ),
                _Chip(
                  label: t(MessageKey.galleryTutorial),
                  on: _tutorial,
                  onTap: () => setState(() => _tutorial = !_tutorial),
                ),
                _Chip(label: t(MessageKey.galleryRules), on: _rules, onTap: () => setState(() => _rules = !_rules)),
                _Chip(
                  label: t(MessageKey.galleryComments),
                  glyph: Glyph.talk,
                  on: _comments,
                  onTap: () => setState(() => _comments = !_comments),
                ),
                // Fér hra per seat (8.4): the arrow points at the seat, the dots are its level 0–3.
                for (final seat in Seat.values)
                  FairChip(
                    seat: seat,
                    level: _handicap.of(seat),
                    levels: widget.tuning.handicap.levels,
                    onTap: () => setState(
                      () => _handicap = _handicap.withLevel(
                        seat,
                        (_handicap.of(seat) + 1) % (widget.tuning.handicap.levels + 1),
                      ),
                    ),
                  ),
                _Chip(
                  label: t(MessageKey.galleryBench),
                  on: true,
                  onTap: () => _open((_) => BenchScreen(setup: _setup)),
                ),
                _Chip(
                  label: t(MessageKey.galleryCredits),
                  on: true,
                  onTap: () =>
                      _open((ctx) => CreditsScreen(locale: widget.locale, onBack: () => Navigator.of(ctx).pop())),
                ),
              ],
            ),
            const SizedBox(height: Tokens.spaceMd),
            Expanded(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: Tokens.spaceSm,
                crossAxisSpacing: Tokens.spaceSm,
                childAspectRatio: 1.2,
                children: [
                  for (final g in gameCatalog.values)
                    _GameTile(
                      name: t(MessageKey.values.byName('game${_cap(g.id.id)}')),
                      meta: g,
                      onTap: _rules
                          ? () => _open(
                              (ctx) =>
                                  RulesScreen(game: g.id, locale: widget.locale, onBack: () => Navigator.of(ctx).pop()),
                            )
                          : playableGames.containsKey(g.id)
                          ? () async {
                              if (_busy != null) return;
                              if (_guides == null) {
                                _guides = await Skin.open(
                                  'guides',
                                  AssetPackSource('assets/packs/guides'),
                                  tuning: widget.tuning,
                                );
                                _guideArt = await loadGuideArt(_guides!);
                              }
                              if (!mounted) return;
                              final setup = _setup.copyWith(game: g.id);
                              final skin = await _skins.of(_world.id);
                              await useWorldSounds(widget.sound, skin);
                              if (!mounted) return;
                              _open((ctx) => playableGames[g.id]!(setup, () => Navigator.of(ctx).pop(), skin));
                            }
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _cap(String id) => id[0].toUpperCase() + id.substring(1);

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap, this.glyph});

  final String label;
  final bool on;
  final VoidCallback onTap;
  final Glyph? glyph;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceMd, vertical: Tokens.spaceSm),
      decoration: BoxDecoration(
        color: Color(on ? Tokens.colorUiApronActive : Tokens.colorUiButton),
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
      ),
      child: glyph == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 24,
                  child: CustomPaint(painter: GlyphPainter(glyph!, const Color(Tokens.colorUiText))),
                ),
                const SizedBox(width: Tokens.spaceSm),
                Text(label),
              ],
            ),
    ),
  );
}

class _GameTile extends StatelessWidget {
  const _GameTile({required this.name, required this.meta, this.onTap});

  final String name;
  final GameMeta meta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(Tokens.spaceSm),
      decoration: BoxDecoration(
        color: Color(onTap != null ? Tokens.colorUiApron : Tokens.colorGalleryMissing),
        borderRadius: BorderRadius.circular(Tokens.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(onTap != null ? Tokens.colorUiText : Tokens.colorUiTextMuted),
              ),
            ),
          ),
          const Spacer(),
          Text(
            maxLines: 1,
            overflow: TextOverflow.clip,
            '${meta.engine.id} · ${meta.turns.name.toUpperCase()} · ${meta.minAge}+',
            style: const TextStyle(fontSize: Tokens.fontSm, color: Color(Tokens.colorUiTextMuted)),
          ),
        ],
      ),
    ),
  );
}
