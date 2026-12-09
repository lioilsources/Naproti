import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:card_kit/card_kit.dart';
import 'package:figure_kit/figure_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:skin_kit/skin_kit.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'layout.dart';
import 'rules.dart';
import 'tutorial.dart';

part 'table_view.dart';

/// Černý Petr at the table (specs/games/petr.md): each hand lies face down in a strip at its owner's edge
/// (hold to peek, shuffle button), the hand being drawn from lies face down in the middle for a blind pick.
class PetrGame extends StatefulWidget {
  const PetrGame({super.key, required this.setup, required this.onExit, this.onState, this.skin});

  final TableSetup setup;
  final VoidCallback onExit;

  /// The world's art (table, the characters on the cards, Black Peter); null draws everything by code (L0).
  final Skin? skin;

  /// Called after every state change (tests and the Gallery).
  final void Function(PetrState state)? onState;

  @override
  State<PetrGame> createState() => _PetrGameState();
}

class _PetrGameState extends State<PetrGame> with TickerProviderStateMixin, TableShell<PetrGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningTable get _t => tableTuning;
  TuningGamesPetr get _g => _s.tuning.games.petr;
  String get _loc => locale;

  final _rules = PetrRules();
  late PetrState _st;
  final _tiles = TilePainter();
  late final Map<Seat, Prng> _ai = {for (final s in Seat.values) s: seatAiPrng(_s.seed, s)};

  ({int card, String text, Seat seat})? _hint;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    initShell();
    _start(first: true);
    _loadSkin();
  }

  PetrArt _art = PetrArt();

  /// The art loaded from the world pack (tests check it).
  @visibleForTesting
  PetrArt get art => _art;

  Future<void> _loadSkin() async {
    final skin = widget.skin;
    if (skin == null) return;
    skin.beginScene();
    final art = await loadPetrArt(skin);
    if (mounted) setState(() => _art = art);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    _st = _rules.init({'pairs': _g.pairs, 'aiAvoidPct': _g.aiAvoidPct, 'aiShuffleLevel': _g.aiShuffleLevel}, roundSeed);
    resetShell(first: first);
    _hint = null;
    if (_s.tutorial && !_tutorialSeen) {
      // The guide's lesson first (8.1): fixed hands over the real rules, seat A at the bottom, no draw.
      _tut = TutorialRun(tutorials['petr']!, PetrTutorial(_rules, _st.config), _st);
      tutorialActive = true;
      _st = _tut!.state;
      flip = false;
      phase = TablePhase.play;
      _tutorialStep();
    }
    widget.onState?.call(_st);
  }

  TutorialRun<PetrState, PetrAction>? _tut;
  bool _tutorialSeen = false;

  /// A demo is about to play, or the player's move is done: input waits for the next step.
  bool _tutBusy = false;

  /// Plays the guide's demo move of the current step, if any.
  void _tutorialStep() {
    final tut = _tut;
    if (tut == null || !tut.hasDemo) return;
    final step = tut.index;
    _tutBusy = true;
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted || _tut != tut || tut.index != step) return;
      _tutBusy = false;
      _s.sound.play('flip');
      tut.playDemo();
      setState(() => _st = tut.state);
      widget.onState?.call(_st);
    });
  }

  void _tutorialNext() {
    final tut = _tut;
    if (tut == null) return;
    if (tut.done) {
      _endTutorial();
      return;
    }
    _tutBusy = false;
    setState(() {
      tut.next();
      if (!tut.done) _st = tut.state;
    });
    widget.onState?.call(_st);
    _tutorialStep();
  }

  void _endTutorial() {
    setState(() {
      tutorialEnded(completed: _tut?.done ?? false);
      _tut = null;
      _tutorialSeen = true;
      _start(first: true);
    });
  }

  /// The player's move: in the tutorial it must be the step's move (a wrong try changes nothing), else the game's.
  void _act(PetrAction a) {
    final tut = _tut;
    if (tut == null) return _apply(a);
    if (!tut.waitsForPlayer || _tutBusy || a.by != Seat.a || !tut.tryMove(a)) return;
    _tutBusy = true;
    final prev = _st;
    _s.sound.play(tut.state.discards(Seat.a).length > prev.discards(Seat.a).length ? 'capture' : 'flip');
    setState(() => _st = tut.state);
    widget.onState?.call(_st);
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted && _tut == tut) _tutorialNext();
    });
  }

  /// Middle cards that glow in a tutorial step with `highlight: legal`: the draws it expects.
  Set<int> get _glowDraws {
    final tut = _tut;
    if (tut == null || !tut.waitsForPlayer || _tutBusy || tut.step.highlight != 'legal') return const {};
    return {
      for (final a in tut.adapter.legal(_st))
        if (a.op == PetrOp.draw && tut.adapter.matches(tut.step.expect, a, _st)) a.card,
    };
  }

  @override
  void dispose() {
    disposeShell();
    _hintTimer?.cancel();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// The hand strip of physical seat [p] is turned to its owner (seat B face to face).
  bool _turned(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b;

  @override
  void afterMove() {
    if (!mounted || _tut != null || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const PetrAction.timeout());
      return;
    }
    final mover = _physToMove!;
    final holder = mover.other;
    // The guide reshuffles a hand whose Peter the player knows about before the player draws.
    if (isGuide(holder) && _rules.aiWantsShuffle(_st, rulesOf(holder), _s.aiLevel)) {
      _apply(PetrAction.shuffle(rulesOf(holder)));
      return;
    }
    swingAndGuide(mover, () => _physToMove, () {
      final seat = rulesOf(mover);
      _apply(_rules.aiAction(_st, seat, _s.aiLevel, _ai[seat]!));
    });
  }

  void _apply(PetrAction a) {
    final prev = _st;
    final next = _rules.apply(prev, a);
    final events = _rules.events(prev, a, next);
    shellEvents(events);
    setState(() {
      _st = next;
      if (a.op != PetrOp.shuffle) _hint = null;
      for (final e in events) {
        switch (e.type) {
          case GameEventType.moved:
            _s.sound.play('flip');
          case GameEventType.matched:
            _s.sound.play('capture');
          default:
        }
      }
    });
    widget.onState?.call(_st);
    afterMove();
  }

  void _shuffle(Seat p) {
    final seat = rulesOf(p);
    if (!playing || isGuide(p) || !_rules.canShuffle(_st, seat)) return;
    _act(PetrAction.shuffle(seat));
  }

  void _onTable(SeatPointer p, PetrLayout lay) {
    if (p.phase != PointerPhase.down) return;
    final local = p.local - lay.middle.topLeft;
    if (!(Offset.zero & lay.mid).contains(local)) return;
    final board = _projection(lay).toBoard(local);
    final n = _st.hand(_st.holder).length;
    final i = lay.fanAt(board, n, reversed: _turned(phys(_st.holder)));
    if (i == null) return;
    _act(PetrAction.draw(_st.turn, i));
  }

  void _askHint(Seat p) {
    if (_tut != null || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, seatAiPrng(_s.seed ^ _st.draws, seat));
    _hintTimer?.cancel();
    final reason = hintKey(_rules.explain(_st, a));
    setState(() => _hint = (card: a.card, text: tr(_loc, reason), seat: p));
    guideSpeak(reason);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

  TableProjection _projection(PetrLayout lay) => TableProjection(lay.mid, deg: seesaw.deg, camera: _t.tilt.camera);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(Tokens.colorUiBackground),
      child: LayoutBuilder(
        builder: (context, c) {
          final layout = TableLayout.compute(
            c.biggest,
            topInset: mq.padding.top,
            bottomInset: mq.padding.bottom,
            apronMin: _t.apronMinDp,
            square: false,
            aspect: _g.tableAspect,
            puppets: _s.mode == SeatMode.loutky,
          );
          final lay = PetrLayout(
            layout.table.size,
            stripShare: _g.stripShare,
            fanShare: _g.fanShare,
            cardAspect: _t.peek.cardAspect,
          );
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  lay.mid,
                  lay.fanCardW,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp,
                );
          return shellStack(
            layout: layout,
            table: _table(lay),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: seesaw.swinging),
              onTable: (p) => _onTable(p, lay),
            ),
          );
        },
      ),
    );
  }

  Widget _table(PetrLayout lay) => Stack(
    children: [
      Positioned.fromRect(
        rect: lay.middle,
        child: AnimatedBuilder(
          animation: seesaw,
          builder: (context, _) => CustomPaint(size: lay.mid, painter: _MiddlePainter(this, lay, _projection(lay))),
        ),
      ),
      for (final p in Seat.values) Positioned.fromRect(rect: lay.strip(p), child: _strip(p)),
    ],
  );

  /// The face-down hand of physical seat [p] (PeekHand) and its shuffle button, turned to its owner.
  Widget _strip(Seat p) {
    final seat = rulesOf(p);
    // Only what the owner may see (specs/table.md 4.4).
    final mine = ((_rules.view(_st, seat)['hands'] as Map)[seat.id] as List).cast<int>();
    final canShuffle = playing && !isGuide(p) && _rules.canShuffle(_st, seat);
    Widget body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.spaceSm),
      child: Row(
        children: [
          Expanded(
            child: PeekHand(
              seat: p,
              mode: _s.mode,
              tuning: _t.peek,
              count: mine.length,
              paintFace: (c, r, i) => paintPetrCard(_tiles, c, r, mine[i], art: _art),
              paintBack: (c, r, _) => _tiles.back(c, r),
              enabled: phase == TablePhase.play && !paused,
            ),
          ),
          if (!isGuide(p)) ...[
            const SizedBox(width: Tokens.spaceSm),
            _ShuffleButton(size: _t.buttonDp, onTap: canShuffle ? () => _shuffle(p) : null),
          ],
        ],
      ),
    );
    if (_turned(p)) body = RotatedBox(quarterTurns: 2, child: body);
    return body;
  }

  Widget _apron(Seat p) {
    final tut = _tut;
    if (tut != null && p == Seat.b) {
      return ColoredBox(
        color: const Color(Tokens.colorUiApron),
        child: GuideSay(
          say: tut.done ? MessageKey.tutorialDone : tut.step.say,
          locale: locale,
          sound: _s.sound,
          buttonDp: _t.buttonDp,
          onNext: !tut.waitsForPlayer ? _tutorialNext : null,
          onSkip: _endTutorial,
        ),
      );
    }
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    String? notice;
    if (_hint != null && _hint!.seat == p) {
      notice = _hint!.text;
    } else if (toMove) {
      notice = tr(_loc, MessageKey.petrDraw);
    } else if (phase == TablePhase.play && !isGuide(p) && _rules.canShuffle(_st, rulesSeat)) {
      notice = tr(_loc, MessageKey.petrWait);
    }
    return Apron(
      turned: _turned(p),
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.discards(rulesSeat).length}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// A card face: a pair picture (card_kit tile), or Black Peter in a dark frame (Sloty: `heavy` of team B).
/// With [art] the pictures come from the world pack (character portraits, Black Peter's figure).
void paintPetrCard(TilePainter tiles, Canvas canvas, Rect r, int card, {PetrArt? art}) {
  if (card != petrPeter) {
    tiles.face(canvas, r, tilePicture(card), sheet: art?.pictures[card]);
    return;
  }
  final rr = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.12));
  canvas.drawRRect(rr, Paint()..color = const Color(Tokens.colorPetrPeter));
  final cell = math.min(r.width, r.height) * 0.9;
  final peter = art?.peter;
  if (peter != null) {
    // The figure stands on the bottom of the card, scaled to fit inside the frame.
    final h = math.min(r.height * 0.86, r.width * 0.84 * peter.height / peter.width);
    final w = h * peter.width / peter.height;
    paintCover(canvas, peter, Rect.fromLTWH(r.center.dx - w / 2, r.bottom - h - r.height * 0.06, w, h), keepTop: true);
  } else {
    canvas.save();
    canvas.translate(r.center.dx - cell / 2, r.bottom - cell - r.height * 0.06);
    paintL0(canvas, cell, 1, Role.heavy);
    canvas.restore();
  }
  canvas.drawRRect(
    rr,
    Paint()
      ..color = const Color(Tokens.colorPetrPeterEdge)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r.width * 0.06,
  );
}

/// The world art Černý Petr uses (specs/pack.md slots); whatever is missing stays drawn by code.
class PetrArt {
  ui.Image? table;

  /// Live pictures of the pair cards by picture id (`tilePicture`): the characters' portraits.
  final Map<int, SpriteSheet> pictures = {};

  /// Black Peter: the figure of team B's `heavy` (Sloty).
  ui.Image? peter;

  /// How many pack images are in use.
  int get count => [table, peter].whereType<ui.Image>().length + pictures.length;
}

/// Loads Černý Petr's art from [skin]; images are decoded once here, never per frame.
Future<PetrArt> loadPetrArt(Skin skin) async {
  final art = PetrArt()..table = await skin.image('board.table');
  for (var id = 0; id < 18; id++) {
    if (id == petrPeter) continue;
    final pic = tilePicture(id);
    if (pic is! CharacterPicture) continue;
    final sheet = await skin.portrait(pic.team, pic.role);
    if (sheet != null) art.pictures[id] = sheet;
  }
  art.peter = (await skin.figure(1, Role.heavy))?.still;
  return art;
}
