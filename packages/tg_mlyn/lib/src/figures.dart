part of 'game.dart';

/// The stones as figures for one frame: placing hops in, a slide walks, a taken stone fades after the landing.
extension on _MlynGameState {
  List<FigureInstance> _figures(MlynView view) {
    final now = _frame.value;
    final anim = _anim;
    final board = _game.shownBoard;
    final mover = _physToMove;
    final wobbleT = now - _swingT0;
    final wobble = wobbleT < 0.8 ? 0.08 * math.sin(wobbleT * 18) * (0.8 - wobbleT) : 0.0;
    final t = anim == null ? 2.0 : (now - anim.t0) / _MlynGameState._segS;
    FigureInstance figure(int p, Seat rulesSeat, {Offset? at, double hop = 0, double alpha = 1}) {
      final pos = at ?? view.center(p);
      final owner = phys(rulesSeat);
      final facing = _s.tiltFigures == TiltFigures.turn && mover != null
          ? SeatTransform.angleFor(mover)
          : SeatTransform.angleFor(owner);
      final waves = anim == null && mover == owner && wobbleT < 1.2 && p == board.indexOf(rulesSeat.id);
      final cue = _cues.at(p, now);
      final scale = view.projection.depthScale(view.physical(pos));
      return FigureInstance(
        team: rulesSeat == Seat.a ? 0 : 1,
        role: Role.pawn,
        feet: view.screen(pos) + Offset(0, view.cell * 0.32 * scale),
        scale: scale,
        facing: facing,
        phase: p / 24,
        hop: waves ? (wobbleT / 0.6) % 1 : hop,
        wobble: wobble,
        alpha: alpha,
        clip: cue.clip,
        clipT: cue.clipT,
        bubble: cue.bubble,
        bubbleT: cue.bubbleT,
      );
    }

    final out = <FigureInstance>[];
    for (var i = 0; i < 24; i++) {
      final ch = board[i];
      if (ch == '.') continue;
      final seat = ch == 'a' ? Seat.a : Seat.b;
      final a = anim?.action;
      if (a != null && a.by != null && i == a.to && !anim!.shown && t < 1) {
        final f = t.clamp(0.0, 1.0);
        out.add(
          a.places
              ? figure(i, seat, hop: 1 - f, alpha: f)
              : figure(i, seat, at: Offset.lerp(view.center(a.from), view.center(a.to), f), hop: f),
        );
      } else {
        out.add(figure(i, seat));
      }
    }
    final a = anim?.action;
    if (anim != null && a != null && a.by != null && a.remove >= 0 && t < 2) {
      // The taken stone stays until the mover has landed, then fades away.
      out.add(figure(a.remove, a.by!.other, alpha: (2 - t).clamp(0.0, 1.0)));
    }
    return out;
  }
}
