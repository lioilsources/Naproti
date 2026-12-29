import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:meta_kit/meta_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart' show Seat;
import 'package:table_kit/table_kit.dart';

import '../gallery.dart' show playableGames;
import '../launcher.dart';
import '../liveops.dart';
import '../rules.dart';
import '../shop/packs.dart';
import '../telemetry.dart';
import 'album.dart';
import 'avatar.dart';
import 'parental_gate.dart';
import 'profile_editor.dart';
import 'tournament_view.dart';

/// Who sits at one side of the table (specs/meta.md, Profily): a profile, a guest or the guide (AI, seat B only).
sealed class Player {
  const Player();
}

class ProfilePlayer extends Player {
  const ProfilePlayer(this.id);
  final int id;
  @override
  bool operator ==(Object other) => other is ProfilePlayer && other.id == id;
  @override
  int get hashCode => id;
}

class GuestPlayer extends Player {
  const GuestPlayer();
}

class GuidePlayer extends Player {
  const GuidePlayer();
}

enum _Step { players, category, game, world, tournament, standings }

/// The children's way into a game (specs/meta.md, Domov): who plays → kind of game → game → world → table.
/// Works without reading: avatars, guides, glyphs; texts are for the parent and screen readers.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tuning,
    required this.locale,
    required this.meta,
    required this.launcher,
    this.avatars,
    this.onGallery,
    this.random,
    this.onUnlock,
    this.hasPass,
  });

  final Tuning tuning;
  final String locale;
  final MetaStore meta;
  final GameLauncher launcher;

  /// Avatar pictures; null loads them from the bundled Farma pack.
  final AvatarArt? avatars;

  /// Opens the debug Galerie after holding the top corner (`meta.gallery_hold_ms`).
  final VoidCallback? onGallery;

  /// Seeds of new games; tests pass a fixed one.
  final math.Random? random;

  /// Opens the shop (specs/meta.md, Odemčení) at the pack of a locked game or world, or at the top for null;
  /// null = no store.
  final Future<void> Function(BuildContext context, String? pack)? onUnlock;

  /// The Ol1n Pass is owned: every pack is open (Prompts/02-PASS_PLAN.md); null in a build without the Pass.
  final ValueListenable<bool>? hasPass;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  _Step _step = _Step.players;

  /// The step last reported as a screen (docs/telemetry.md).
  _Step _reported = _Step.players;
  Player? _a, _b;
  EngineId? _engine;
  GameId? _game;

  /// The running tournament (specs/meta.md, Turnaj) and its choice.
  Tournament? _tour;
  final Set<EngineId> _tourKinds = {};
  late int _tourLength = widget.tuning.meta.tournamentLengths.first;
  AvatarArt _avatars = AvatarArt.none;
  late final math.Random _random = widget.random ?? math.Random();

  MetaState get _meta => widget.meta.state;
  String t(MessageKey k, [Map<String, Object> a = const {}]) => tr(widget.locale, k, a);
  double get _button => widget.tuning.table.buttonDp;
  double get _dp => widget.tuning.meta.avatarDp.toDouble();

  @override
  void initState() {
    super.initState();
    widget.launcher.addListener(_changed);
    widget.hasPass?.addListener(_changed);
    widget.launcher.ensureGuides();
    if (widget.avatars != null) {
      _avatars = widget.avatars!;
    } else {
      AvatarArt.load().then((a) {
        if (mounted) {
          setState(() => _avatars = a);
        } else {
          a.dispose();
        }
      });
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    widget.launcher.removeListener(_changed);
    widget.hasPass?.removeListener(_changed);
    if (widget.avatars == null) _avatars.dispose();
    super.dispose();
  }

  /// Pushes a page; [name] is its route name, reported as a screen (`screenRoutes`).
  Future<void> _push(String name, Widget Function(BuildContext) page) => Navigator.of(context).push(
    PageRouteBuilder<void>(
      settings: RouteSettings(name: name),
      pageBuilder: (context, _, _) => page(context),
    ),
  );

  // ---------- players

  void _pick(Player p) => setState(() {
    if (_a == null) {
      if (p is! GuidePlayer) _a = p;
    } else if (_b == null && (p != _a || p is GuestPlayer)) {
      _b = p;
    }
  });

  void _editProfile([Profile? profile]) => _push(
    '/profile',
    (ctx) => ProfileEditor(
      tuning: widget.tuning,
      locale: widget.locale,
      avatars: _avatars,
      profile: profile,
      onCancel: () => Navigator.of(ctx).pop(),
      onSave: (avatar, color) async {
        if (profile == null) Telemetry.feature('profile_add');
        await widget.meta.update(
          (s) => profile == null
              ? s.addProfile(avatar, color)
              : s.updateProfile(profile.copyWith(avatar: avatar, color: color)),
        );
        if (ctx.mounted) Navigator.of(ctx).pop();
        _changed();
      },
      onDelete: profile == null
          ? null
          : () async {
              if (!await askParent(ctx, tuning: widget.tuning, locale: widget.locale, seed: _random.nextInt(1 << 31))) {
                return;
              }
              await widget.meta.update((s) => s.removeProfile(profile.id));
              if (_a == ProfilePlayer(profile.id)) _a = null;
              if (_b == ProfilePlayer(profile.id)) _b = null;
              if (ctx.mounted) Navigator.of(ctx).pop();
              _changed();
            },
    ),
  );

  Widget _playerAvatar(Player? p, double size, {bool selected = false}) => switch (p) {
    ProfilePlayer(:final id) => AvatarView(
      size: size,
      color: profileColor(_meta.profile(id)?.color ?? 0),
      image: _avatars.images[_meta.profile(id)?.avatar],
      selected: selected,
    ),
    GuestPlayer() => AvatarView(size: size, color: const Color(Tokens.colorUiButton), glyph: Glyph.guest),
    GuidePlayer() => AvatarView(size: size, color: const Color(Tokens.colorUiButton), glyph: Glyph.robot),
    null => AvatarView(size: size, color: const Color(Tokens.colorUiDisabled)),
  };

  Widget _players() {
    final taken = {_a, _b};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: Tokens.spaceMd,
              runSpacing: Tokens.spaceMd,
              children: [
                for (final p in _meta.profiles)
                  _Tap(
                    key: ValueKey('profile-${p.id}'),
                    label: t(MessageKey.homePlayers),
                    onTap: () => _pick(ProfilePlayer(p.id)),
                    onLongPress: () => _editProfile(p),
                    child: _playerAvatar(ProfilePlayer(p.id), _dp, selected: taken.contains(ProfilePlayer(p.id))),
                  ),
                _Tap(
                  key: const ValueKey('guest'),
                  label: t(MessageKey.homeGuest),
                  onTap: () => _pick(const GuestPlayer()),
                  child: _playerAvatar(const GuestPlayer(), _dp),
                ),
                if (_a != null && _b == null)
                  _Tap(
                    key: const ValueKey('guide'),
                    label: t(MessageKey.homeAi),
                    onTap: () => _pick(const GuidePlayer()),
                    child: _playerAvatar(const GuidePlayer(), _dp),
                  ),
                if (!_meta.full)
                  _Tap(
                    key: const ValueKey('add'),
                    label: t(MessageKey.homeAdd),
                    onTap: _editProfile,
                    child: AvatarView(size: _dp, color: const Color(Tokens.colorUiButton), glyph: Glyph.plus),
                  ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            if (_meta.profiles.isNotEmpty)
              Semantics(
                label: t(MessageKey.homeAlbum),
                child: GlyphButton(key: const ValueKey('album'), glyph: Glyph.star, size: _button, onTap: _openAlbum),
              ),
            Semantics(
              label: t(MessageKey.homePlay),
              child: GlyphButton(
                key: const ValueKey('next'),
                glyph: Glyph.play,
                size: _button * 1.4,
                strong: true,
                onTap: _a != null && _b != null ? () => setState(() => _step = _Step.category) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- category, game, world

  Widget _grid(List<Widget> tiles) => GridView.extent(
    maxCrossAxisExtent: _dp * 1.8,
    mainAxisSpacing: Tokens.spaceSm,
    crossAxisSpacing: Tokens.spaceSm,
    children: tiles,
  );

  Widget _categories() => _grid([
    for (final e in _engines)
      _Tile(
        key: ValueKey('engine-${e.id}'),
        label: t(MessageKey.values.byName('engine${_cap(e.id)}')),
        onTap: () => setState(() {
          _engine = e;
          _step = _Step.game;
        }),
        picture: GuideAvatar(guide: engineGuide[e]!, size: _dp, art: widget.launcher.guideArt[engineGuide[e]!]),
      ),
    _Tile(
      key: const ValueKey('tournament'),
      label: t(MessageKey.homeTournament),
      glyph: Glyph.cup,
      onTap: () => setState(() => _step = _Step.tournament),
    ),
    // Also with everything bought: restore, rating and the statistics switch live there.
    if (widget.onUnlock != null)
      _Tile(key: const ValueKey('shop'), label: t(MessageKey.shopOpen), glyph: Glyph.bag, onTap: _openShop),
  ]);

  List<EngineId> get _engines => [
    for (final e in EngineId.values)
      if (gameCatalog.values.any((g) => g.engine == e && playableGames.containsKey(g.id))) e,
  ];

  void _startTournament() => setState(() {
    Telemetry.feature('tournament');
    _tour = Tournament.draw(
      seed: _random.nextInt(1 << 31),
      pool: _tourPool,
      length: _tourLength,
      tuning: widget.tuning.meta,
    );
    _step = _Step.standings;
  });

  /// Free games and worlds play without a purchase, bought packs open the rest (specs/meta.md, Odemčení).
  Unlocks get _unlocks =>
      Unlocks(full: _meta.unlocked, packs: _meta.packs, pass: widget.hasPass?.value ?? false);
  bool _gameOpen(GameId g) => _unlocks.game(g);
  bool _worldOpen(WorldId w) => _unlocks.world(w);

  List<GameId> get _tourPool => [
    for (final g in gameCatalog.values)
      if (_tourKinds.contains(g.engine) && playableGames.containsKey(g.id) && _gameOpen(g.id)) g.id,
  ];

  /// A locked game or world opens the shop at its pack; the shop itself from the categories opens at the top.
  Future<void> _openShop([String? pack]) async {
    if (pack != null) Telemetry.lockedTap(pack);
    await widget.onUnlock?.call(context, pack);
    if (mounted) setState(() {});
  }

  /// The Galerie plays every game, locked ones too: grown-ups only.
  Future<void> _openGallery() async {
    if (await askParent(context, tuning: widget.tuning, locale: widget.locale, seed: _random.nextInt(1 << 31))) {
      widget.onGallery?.call();
    }
  }

  Widget _seatAvatar(String seat, double size) => _playerAvatar(seat == 'a' ? _a : _b, size);

  Widget _games() => _grid([
    for (final g in gameCatalog.values)
      if (g.engine == _engine && playableGames.containsKey(g.id))
        _Tile(
          key: ValueKey('game-${g.id.id}'),
          label: t(MessageKey.values.byName('game${_cap(g.id.id)}')),
          caption: '${g.minAge}+',
          locked: !_gameOpen(g.id),
          onTap: !_gameOpen(g.id)
              ? () => _openShop(Unlocks.packFor(game: g.id))
              : () => setState(() {
                  _game = g.id;
                  _step = _Step.world;
                }),
        ),
  ]);

  Widget _worlds() {
    final l = widget.launcher;
    return _grid([
      for (final w in WorldId.values)
        _Tile(
          key: ValueKey('world-${w.id}'),
          label: t(MessageKey.values.byName('world${_cap(w.id)}')),
          caption: l.busy == w ? '${(l.progress * 100).floor()} %' : null,
          selected: _meta.lastWorld == w,
          glyph: _worldOpen(w) && l.canDownload(w) ? Glyph.download : null,
          locked: !_worldOpen(w),
          onTap: l.busy != null
              ? null
              : !_worldOpen(w)
              ? () => _openShop(Unlocks.packFor(world: w))
              : l.canDownload(w)
              ? () => l.download(w)
              : () => _play(w),
        ),
    ]);
  }

  Future<void> _play(WorldId world) async {
    final game = _game;
    if (game == null) return;
    await widget.meta.update((s) => s.lastWorld = world);
    await _launch(game, world);
  }

  /// The rule cards of the chosen game; from there the guide's lesson starts again, medal or not, in the last world.
  void _openRules() {
    final game = _game;
    if (game == null) return;
    Telemetry.feature('rules');
    _push(
      '/rules',
      (ctx) => RulesScreen(
        game: game,
        locale: widget.locale,
        onBack: () => Navigator.of(ctx).pop(),
        onLesson: () {
          Telemetry.feature('lesson');
          Navigator.of(ctx).pop();
          _launch(game, _meta.lastWorld ?? WorldId.farma, lesson: true);
        },
      ),
    );
  }

  /// A tournament game plays in the last chosen world.
  Future<void> _playTournament() async {
    final game = _tour?.current;
    if (game == null) return;
    await _launch(game, _meta.lastWorld ?? WorldId.farma, tournament: _tour);
  }

  Future<void> _launch(GameId game, WorldId world, {Tournament? tournament, bool lesson = false}) async {
    final skin = await widget.launcher.prepare(world);
    if (!mounted) return;
    final seats = {'a': _profileOf(_a), 'b': _profileOf(_b)};
    final learners = [for (final id in seats.values) ?id];
    final vsGuide = _b is GuidePlayer;
    final tutorial = lesson || learners.isEmpty || learners.any((id) => !_meta.medals(id).contains(game));
    final setup = TableSetup(
      tuning: widget.tuning,
      locale: widget.locale,
      mode: vsGuide ? SeatMode.solo : SeatMode.naproti,
      seed: _random.nextInt(1 << 31),
      aiLevel: widget.tuning.meta.aiLevel,
      world: world,
      game: game,
      sound: widget.launcher.sound,
      noSwing: MediaQuery.of(context).disableAnimations,
      guideArt: widget.launcher.guideArt,
      // The guide teaches a game until every profile at the table has its medal (guests always learn).
      tutorial: tutorial,
      onFinished: (winner) {
        if (tournament != null && tournament.current == game) {
          tournament.record(winner?.name ?? 'draw');
          if (mounted) setState(() {});
        }
        widget.meta.update((s) => s.recordGame(game: game, world: world, seats: seats, winner: winner?.name ?? 'draw'));
        naprotiTelemetry.gameFinished(winner?.name, vsGuide: vsGuide);
        gameFinished();
      },
      onTutorialDone: () => widget.meta.update((s) {
        for (final id in learners) {
          s.recordTutorial(id, game);
        }
      }),
      // The cards face the player who asked.
      onRules: (seat) {
        Telemetry.feature('rules_in_game');
        _push(
          '/rules',
          (ctx) => RotatedBox(
            quarterTurns: seat == Seat.b && _b is! GuidePlayer ? 2 : 0,
            child: RulesScreen(game: game, locale: widget.locale, onBack: () => Navigator.of(ctx).pop()),
          ),
        );
      },
    );
    naprotiTelemetry.tableOpened(
      game: game,
      world: world,
      vsGuide: vsGuide,
      from: lesson ? GameFrom.lesson : (tournament != null ? GameFrom.tournament : GameFrom.home),
      tutorial: tutorial,
      profiles: learners.length,
    );
    // No network while the game is on the table (R9); the statistics wait in the queue.
    await naprotiTelemetry.holdWhile(
      _push(gameRoute, (ctx) => playableGames[game]!(setup, () => Navigator.of(ctx).pop(), skin)),
    );
    naprotiTelemetry.tableClosed();
  }

  static int? _profileOf(Player? p) => p is ProfilePlayer ? p.id : null;

  void _openAlbum() {
    Telemetry.feature('album');
    _push(
      '/album',
      (ctx) => AlbumScreen(
        tuning: widget.tuning,
        locale: widget.locale,
        meta: _meta,
        avatars: _avatars,
        guideArt: widget.launcher.guideArt,
        profile: _profileOf(_a),
        onBack: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  void _free(int seat) => setState(() {
    if (seat == 0) _a = _b is GuidePlayer ? null : _b;
    _b = null;
  });

  void _back() => setState(() {
    if (_step == _Step.tournament || _step == _Step.standings) {
      _tour = null;
      _step = _Step.category;
    } else {
      _step = _Step.values[_step.index - 1];
    }
  });

  /// Home steps are screens too (docs/telemetry.md); only the step on top is reported.
  void _reportStep() {
    if (_step == _reported || ModalRoute.of(context)?.isCurrent == false) return;
    _reported = _step;
    naprotiTelemetry.homeStep(homeSteps[_step.index]);
  }

  @override
  Widget build(BuildContext context) {
    _reportStep();
    final pad = MediaQuery.of(context).padding;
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _button,
              child: Row(
                children: [
                  if (_step != _Step.players)
                    Semantics(
                      label: t(MessageKey.homeBack),
                      child: GlyphButton(key: const ValueKey('back'), glyph: Glyph.back, size: _button, onTap: _back),
                    ),
                  const Spacer(),
                  // The two at the table; tapping one frees the seat.
                  for (final (i, p) in [_a, _b].indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceXs),
                      child: GestureDetector(
                        key: ValueKey('seat-$i'),
                        onTap: _step == _Step.players ? () => _free(i) : null,
                        child: _playerAvatar(p, _button),
                      ),
                    ),
                  const Spacer(),
                  _Hold(
                    duration: Duration(milliseconds: widget.tuning.meta.galleryHoldMs),
                    onHold: widget.onGallery == null ? null : _openGallery,
                    child: _step == _Step.world
                        ? Semantics(
                            label: t(MessageKey.homeRules),
                            button: true,
                            child: GlyphButton(
                              key: const ValueKey('rules'),
                              glyph: Glyph.help,
                              size: _button,
                              onTap: _openRules,
                            ),
                          )
                        : SizedBox.square(dimension: _button),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Tokens.spaceMd),
            Expanded(
              child: switch (_step) {
                _Step.players => _players(),
                _Step.category => _categories(),
                _Step.game => _games(),
                _Step.world => _worlds(),
                _Step.tournament => TournamentSetupView(
                  tuning: widget.tuning,
                  locale: widget.locale,
                  engines: _engines,
                  kinds: _tourKinds,
                  length: _tourLength,
                  guideArt: widget.launcher.guideArt,
                  onKind: (e) => setState(() => _tourKinds.contains(e) ? _tourKinds.remove(e) : _tourKinds.add(e)),
                  onLength: (n) => setState(() => _tourLength = n),
                  onStart: _tourPool.isEmpty ? null : _startTournament,
                ),
                _Step.standings => StandingsView(
                  tuning: widget.tuning,
                  locale: widget.locale,
                  tournament: _tour!,
                  seatAvatar: _seatAvatar,
                  onNext: _playTournament,
                  onDone: () => setState(() {
                    _tour = null;
                    _step = _Step.category;
                  }),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

String _cap(String id) => id[0].toUpperCase() + id.substring(1);

/// A tappable thing with a label for screen readers.
class _Tap extends StatelessWidget {
  const _Tap({super.key, required this.label, required this.onTap, required this.child, this.onLongPress});

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(onTap: onTap, onLongPress: onLongPress, child: child),
  );
}

/// A big tile: picture (or glyph) and a name the parent can read.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.label,
    required this.onTap,
    this.picture,
    this.caption,
    this.glyph,
    this.selected = false,
    this.locked = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget? picture;
  final String? caption;
  final Glyph? glyph;
  final bool selected;

  /// Not in the free part: a lock in the corner, the tap opens the shop at its pack.
  final bool locked;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(Tokens.spaceSm),
        decoration: BoxDecoration(
          color: Color(selected ? Tokens.colorUiApronActive : Tokens.colorUiApron),
          borderRadius: BorderRadius.circular(Tokens.radiusLg),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  if (locked)
                    Positioned(
                      key: const ValueKey('lock'),
                      right: 0,
                      top: 0,
                      width: Tokens.fontXl,
                      height: Tokens.fontXl,
                      child: const CustomPaint(painter: GlyphPainter(Glyph.lock, Color(Tokens.colorUiTextMuted))),
                    ),
                  Center(
                    child:
                        picture ??
                        (glyph != null
                            ? FractionallySizedBox(
                                widthFactor: 0.4,
                                heightFactor: 0.6,
                                child: CustomPaint(painter: GlyphPainter(glyph!, const Color(Tokens.colorUiText))),
                              )
                            : const SizedBox.shrink()),
                  ),
                ],
              ),
            ),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (caption != null)
              Text(
                caption!,
                style: const TextStyle(fontSize: Tokens.fontSm, color: Color(Tokens.colorUiTextMuted)),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Calls [onHold] after a long hold; children cannot open it by a quick tap (the Galerie is for grown-ups).
class _Hold extends StatelessWidget {
  const _Hold({required this.duration, required this.onHold, required this.child});

  final Duration duration;
  final VoidCallback? onHold;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    key: const ValueKey('gallery-hold'),
    behavior: HitTestBehavior.opaque,
    gestures: {
      LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
        () => LongPressGestureRecognizer(duration: duration),
        (r) => r.onLongPress = onHold,
      ),
    },
    child: child,
  );
}
