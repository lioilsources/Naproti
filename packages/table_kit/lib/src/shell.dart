import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';

import 'geometry.dart';
import 'overlays.dart';
import 'pointer.dart';
import 'seesaw.dart';
import 'setup.dart';

enum TablePhase { draw, play, result }

/// The game frame every turn-based game shares (specs/table.md 4.5, 4.7): the starting-seat draw, physical vs
/// rules seats, pause on app hide, give up, hints per seat, the guide's think time, result and rematch.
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

  void initShell() {
    final t = tableTuning.tilt;
    seesaw = SeesawController(this, maxDeg: 0, swingMs: t.swingMs, bounce: t.bounce);
    _life = AppLifecycleListener(onHide: () => setPaused(true));
  }

  void disposeShell() {
    guideTimer?.cancel();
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
    clock.stop();
    guideTimer?.cancel();
    seesaw.swingTo(null);
    setup.sound.play('win');
    setState(() => phase = TablePhase.result);
    return true;
  }

  /// The guide says [key] (a hint, a comment, 8.2–8.5): the recorded line, else babble in the guide's voice.
  void guideSpeak(MessageKey key) => setup.sound.speak(key.key, setup.tuning.sound.voices.guide);

  /// A figure babbles (7.4): [figure] makes the sentence its own, [round] and the clock vary it between chats.
  void figureBabble(String voice, Object figure) =>
      setup.sound.babble(voice, Object.hash(setup.seed, figure, round, clock.elapsedMilliseconds ~/ 1000));

  /// Uses one hint of [physSeat]; false when none is left or it is not its turn.
  bool takeHint(Seat physSeat, Seat? physToMove) {
    if (physToMove != physSeat || (hints[physSeat] ?? 0) <= 0) return false;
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
    return Stack(
      children: [
        Positioned.fromRect(rect: layout.table, child: table),
        Positioned.fromRect(rect: layout.apronB, child: apron(Seat.b)),
        Positioned.fromRect(rect: layout.apronA, child: apron(Seat.a)),
        Positioned.fill(child: router),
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
    );
  }

  Widget _result() {
    final r = rulesResult;
    final winner = resignedWinner ?? (r?.winner == null ? null : phys(r!.winner!));
    return ResultOverlay(
      locale: locale,
      buttonDp: tableTuning.buttonDp,
      winner: winner,
      puppets: setup.mode != SeatMode.naproti,
      stars: setup.mode == SeatMode.solo && !flip && resignedWinner == null ? r?.stars : null,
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
