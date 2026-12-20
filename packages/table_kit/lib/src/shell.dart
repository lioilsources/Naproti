import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:guide_kit/guide_kit.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'geometry.dart';
import 'guide_say.dart';
import 'overlays.dart';
import 'pointer.dart';
import 'seesaw.dart';
import 'setup.dart';

enum TablePhase { draw, play, result }

/// The game frame every game shares (specs/table.md 4.5, 4.7): the starting-seat draw, physical vs rules seats,
/// pause on app hide, give up, hints per seat, the guide's think time, result and rematch; the game's guide with
/// its voice, portrait and comments (specs/guides.md); the generic part of "Fér hra" (unlimited hints, undo
/// without confirmation, specs/table.md "Fér hra").
///
/// A game state mixes it in after `TickerProviderStateMixin`, calls [initShell], [resetShell] and [disposeShell],
/// and implements [afterMove] (swing, guide, end) with the helpers below.
mixin TableShell<W extends StatefulWidget> on State<W>, TickerProvider {
  TableSetup get setup;
  VoidCallback get onExit;

  /// The result once the rules ended the game; null while it runs.
  TableResult? get rulesResult;

  /// Called by the rematch button: start a new game with [round] already advanced.
  void newGame();

  /// After a move or the draw: end the game, or swing to the seat to move and let the guide play.
  void afterMove();

  TuningTable get tableTuning => setup.tuning.table;
  String get locale => setup.locale;

  TablePhase phase = TablePhase.draw;
  bool paused = false;

  /// True when the drawn starter is the top player: rules seat A sits at the top (4.7).
  bool flip = false;
  int round = 0;
  Seat? resignedWinner;
  final Map<Seat, int> hints = {};
  final Stopwatch clock = Stopwatch();
  late final SeesawController seesaw;
  late final AppLifecycleListener _life;
  Timer? guideTimer;

  /// The game being played ([TableSetup.game]); a game may override it with its own id.
  GameId? get gameId => setup.game;

  /// The game's guide by its engine (5.1); Sova when the game is unknown.
  Guide get guide => gameId == null ? const Guide(GuideId.sova) : Guide.forGame(gameId!);

  /// The guide's babble voice (`tuning.yaml` → `guides.voices`).
  String get guideVoice => guide.voice(setup.tuning);

  /// Picks the guide's comments (8.3); off without [gameId] or with the comments setting off.
  late final GuideCommentator commentator;

  /// The comment shown right now, or null.
  MessageKey? guideComment;
  Timer? _commentTimer;
  final Stopwatch _talk = Stopwatch();
  bool _tutorial = false;

  void initShell() {
    final t = tableTuning.tilt;
    seesaw = SeesawController(this, maxDeg: 0, swingMs: t.swingMs, bounce: t.bounce);
    _life = AppLifecycleListener(onHide: () => setPaused(true));
    commentator = GuideCommentator(
      guide: guide,
      game: gameId,
      tuning: setup.tuning.guides,
      seed: setup.seed,
      enabled: setup.comments && gameId != null,
    );
    _talk.start();
  }

  void disposeShell() {
    guideTimer?.cancel();
    _commentTimer?.cancel();
    _life.dispose();
    seesaw.dispose();
  }

  /// The seed of this round; the draw is decided by it, a rematch lets the other seat start.
  int get roundSeed => setup.seed + round;

  void resetShell({required bool first}) {
    flip = first ? Prng(roundSeed).nextInt(2) == 1 : !flip;
    phase = TablePhase.draw;
    paused = false;
    resignedWinner = null;
    guideTimer?.cancel();
    commentator.reset(roundSeed);
    _commentTimer?.cancel();
    guideComment = null;
    for (final s in Seat.values) {
      hints[s] = tableTuning.hintsPerGame;
    }
    clock
      ..reset()
      ..stop();
    seesaw.swingTo(null, animate: false);
  }

  Seat phys(Seat rulesSeat) => flip ? rulesSeat.other : rulesSeat;
  Seat rulesOf(Seat physSeat) => flip ? physSeat.other : physSeat;
  bool isGuide(Seat physSeat) => setup.mode == SeatMode.solo && physSeat == Seat.b;
  bool get playing => phase == TablePhase.play && !paused;

  /// Touch for the physical seat to move, or nobody (draw, pause, result, guide, [busy]).
  TableTouch touchFor(Seat? physToMove, {bool busy = false}) {
    if (!playing || busy || physToMove == null || isGuide(physToMove)) return const TurnTouch(null);
    return TurnTouch(physToMove);
  }

  void setPaused(bool p) {
    if (phase != TablePhase.play || paused == p) return;
    setState(() => paused = p);
    if (p) {
      clock.stop();
      guideTimer?.cancel();
      seesaw.swingTo(null);
    } else {
      clock.start();
      afterMove();
    }
  }

  void startPlay() {
    setState(() => phase = TablePhase.play);
    clock.start();
    afterMove();
  }

  /// Ends the game when [over] or someone gave up; true when it did.
  bool finishIfOver(bool over) {
    if (!over && resignedWinner == null) return false;
    final first = phase != TablePhase.result;
    clock.stop();
    guideTimer?.cancel();
    seesaw.swingTo(null);
    setup.sound.play('win');
    setState(() => phase = TablePhase.result);
    if (first) setup.onFinished?.call(physicalWinner);
    return true;
  }

  /// The physical seat that won (a resign included), null for a draw.
  Seat? get physicalWinner {
    final r = rulesResult;
    return resignedWinner ?? (r?.winner == null ? null : phys(r!.winner!));
  }

  /// The guide says [key] (a hint, a comment, 8.2–8.5): the recorded line, else babble in the guide's voice.
  void guideSpeak(MessageKey key) => setup.sound.speak(key.key, guideVoice);

  /// True while the game runs its tutorial (8.1): the guide teaches and does not comment. The game sets it when
  /// the tutorial starts and clears it when it ends or is skipped.
  bool get tutorialActive => _tutorial;
  set tutorialActive(bool on) {
    _tutorial = on;
    commentator.silent = on;
    if (on) {
      _commentTimer?.cancel();
      guideComment = null;
    }
  }

  /// The game's tutorial is over: comments may come again; [completed] (not skipped) earns the medal.
  void tutorialEnded({required bool completed}) {
    tutorialActive = false;
    if (completed) setup.onTutorialDone?.call();
  }

  /// Seconds the guide has been at the table (the comment gap runs on it, also across rounds).
  double get talkNowS => _talk.elapsedMilliseconds / 1000;

  /// Events of one rules step (`rules.events(prev, action, next)`): the guide may comment on them (8.3). In solo
  /// a game the guide wins is commented as the player's loss.
  void shellEvents(List<GameEvent> events) {
    final key = commentator.onEvents(events, talkNowS, guideSeat: setup.mode == SeatMode.solo ? rulesOf(Seat.b) : null);
    if (key != null) _showComment(key);
  }

  /// A comment line from elsewhere (the Director's `guideLine`, a game's special moment) under the same limit as
  /// [shellEvents]; true when it was said.
  bool guideCommentLine(MessageKey key) {
    final said = commentator.line(key, talkNowS);
    if (said != null) _showComment(said);
    return said != null;
  }

  void _showComment(MessageKey key) {
    guideSpeak(key);
    _commentTimer?.cancel();
    if (mounted) setState(() => guideComment = key);
    _commentTimer = Timer(Duration(milliseconds: setup.tuning.guides.showMs), () {
      if (mounted) setState(() => guideComment = null);
    });
  }

  /// How much [physSeat] is helped over the other seat, 0–3 ("Fér hra", 8.4).
  int handicapEdge(Seat physSeat) => setup.handicap.edge(physSeat);

  /// The 8.4 row the game follows; null without [gameId].
  HandicapKind? get handicapKind => gameId == null ? null : handicapKindOf(gameId!);

  /// Fér hra: the helped seat has unlimited hints.
  bool unlimitedHints(Seat physSeat) {
    final from = setup.tuning.handicap.unlimitedHintsFrom;
    return from > 0 && handicapEdge(physSeat) >= from;
  }

  /// Fér hra: the helped seat undoes without the opponent's confirmation.
  bool freeUndo(Seat physSeat) {
    final from = setup.tuning.handicap.freeUndoFrom;
    return from > 0 && handicapEdge(physSeat) >= from;
  }

  /// The badge of the hint button: hints left, or null when unlimited.
  int? hintBadge(Seat physSeat) => unlimitedHints(physSeat) ? null : hints[physSeat];

  /// Whether an undo asked by [physAsker] waits for the opponent's yes (4.3): only face to face, not with Fér hra.
  bool undoNeedsConfirm(Seat physAsker) =>
      setup.mode == SeatMode.naproti && tableTuning.undo.confirm && !freeUndo(physAsker);

  /// A figure babbles (7.4): [figure] makes the sentence its own, [round] and the clock vary it between chats.
  void figureBabble(String voice, Object figure) =>
      setup.sound.babble(voice, Object.hash(setup.seed, figure, round, clock.elapsedMilliseconds ~/ 1000));

  /// Uses one hint of [physSeat]; false when none is left or it is not its turn.
  bool takeHint(Seat physSeat, Seat? physToMove) => physToMove == physSeat && spendHint(physSeat);

  /// Whether [physSeat] may still ask for a hint (Fér hra: always).
  bool hasHint(Seat physSeat) => unlimitedHints(physSeat) || (hints[physSeat] ?? 0) > 0;

  /// Uses one hint of [physSeat] without a turn check (simultaneous games); false when none is left.
  bool spendHint(Seat physSeat) {
    if (unlimitedHints(physSeat)) return true;
    if ((hints[physSeat] ?? 0) <= 0) return false;
    hints[physSeat] = hints[physSeat]! - 1;
    return true;
  }

  /// Swings to [mover] (also waiting for [also]) and, when the guide sits there, calls [guide] after
  /// the think time if [mover] is still to move.
  void swingAndGuide(
    Seat mover,
    Seat? Function() physToMove,
    void Function() guide, {
    List<Future<void>> also = const [],
  }) {
    if (!setup.noSwing && seesaw.maxDeg > 0) setup.sound.play('seesaw');
    Future.wait([seesaw.swingTo(setup.noSwing ? null : mover), ...also]).then((_) {
      if (!mounted || !playing || !isGuide(mover)) return;
      guideTimer?.cancel();
      guideTimer = Timer(Duration(milliseconds: setup.tuning.ai.thinkMs), () {
        if (mounted && playing && physToMove() == mover) guide();
      });
    });
  }

  /// The table, both aprons and the touch router, with the draw, pause and result overlays on top.
  Widget shellStack({
    required TableLayout layout,
    required Widget table,
    required Widget Function(Seat physSeat) apron,
    required Widget router,
  }) {
    final t = tableTuning;
    final comment = guideComment == null ? null : tr(locale, guideComment!);
    Widget bubble(Seat side) {
      final r = layout.table;
      final child = Center(
        child: GuideCommentBubble(
          text: comment!,
          turned: side == Seat.b && setup.mode == SeatMode.naproti,
          buttonDp: t.buttonDp,
        ),
      );
      return side == Seat.b
          ? Positioned(left: r.left, width: r.width, top: r.top, child: child)
          : Positioned(left: r.left, width: r.width, bottom: layout.size.height - r.bottom, child: child);
    }

    return GuideScope(
      guide: guide,
      voice: guideVoice,
      art: setup.guideArt[guide.id],
      child: Stack(
        children: [
          Positioned.fromRect(rect: layout.table, child: table),
          Positioned.fromRect(rect: layout.apronB, child: apron(Seat.b)),
          Positioned.fromRect(rect: layout.apronA, child: apron(Seat.a)),
          Positioned.fill(child: router),
          // The guide's comment (8.3): at the guide's edge in solo, at both edges face to face.
          if (comment != null && setup.mode != SeatMode.loutky) bubble(Seat.b),
          if (comment != null && setup.mode != SeatMode.solo) bubble(Seat.a),
          if (phase == TablePhase.draw)
            Positioned.fill(
              child: DrawOverlay(start: phys(Seat.a), ms: t.draw.arrowMs, onDone: startPlay, locale: locale),
            ),
          if (paused)
            Positioned.fill(
              child: PauseOverlay(
                locale: locale,
                buttonDp: t.buttonDp,
                puppets: setup.mode != SeatMode.naproti,
                onResume: () => setPaused(false),
                onRules: setup.onRules,
                onGiveUp: (seat) {
                  setState(() {
                    paused = false;
                    resignedWinner = seat.other;
                  });
                  afterMove();
                },
              ),
            ),
          if (phase == TablePhase.result) Positioned.fill(child: _result()),
        ],
      ),
    );
  }

  Widget _result() {
    final r = rulesResult;
    final winner = physicalWinner;
    return ResultOverlay(
      locale: locale,
      buttonDp: tableTuning.buttonDp,
      winner: winner,
      puppets: setup.mode != SeatMode.naproti,
      stars: setup.mode == SeatMode.solo && !flip && resignedWinner == null && setup.handicap.isNone ? r?.stars : null,
      onRematch: () => setState(() {
        round++;
        newGame();
      }),
      onOther: onExit,
    );
  }
}

/// The message key of a hint reason (8.2).
MessageKey hintKey(HintReason r) => switch (r) {
  HintReason.capture => MessageKey.hintCapture,
  HintReason.block => MessageKey.hintBlock,
  HintReason.threat => MessageKey.hintThreat,
  HintReason.safe => MessageKey.hintSafe,
  HintReason.develop => MessageKey.hintDevelop,
  HintReason.score => MessageKey.hintScore,
  HintReason.risk => MessageKey.hintRisk,
  HintReason.generic => MessageKey.hintGeneric,
};
