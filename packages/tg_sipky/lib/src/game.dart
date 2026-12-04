import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_gen/shared_gen.dart';
import 'package:table_api/table_api.dart';
import 'package:table_kit/table_kit.dart';

import 'rules.dart';
import 'table_rules.dart';

part 'board.dart';

/// Šipky 101 at the table (specs/games/sipky.md v2): the board turns to the thrower, who flicks up from their edge;
/// the guide counts each turn's sum in both aprons.
class SipkyGame extends StatefulWidget {
  const SipkyGame({super.key, required this.setup, required this.onExit, this.onState});

  final TableSetup setup;
  final VoidCallback onExit;
  final void Function(SipkyV2State state)? onState;

  @override
  State<SipkyGame> createState() => _SipkyGameState();
}

/// A line the guide says in both aprons.
typedef _Say = ({MessageKey key, Map<String, Object> args});

class _SipkyGameState extends State<SipkyGame> with TickerProviderStateMixin, TableShell<SipkyGame> {
  @override
  TableSetup get setup => widget.setup;
  @override
  VoidCallback get onExit => widget.onExit;
  @override
  TableResult? get rulesResult => _rules.result(_st);
  TableSetup get _s => widget.setup;
  TuningGamesSipky get _g => _s.tuning.games.sipky;
  TuningTable get _t => tableTuning;
  String get _loc => locale;

  final _rules = SipkyTable();
  late SipkyV2State _st;
  late final AnimationController _court;
  late final Ticker _ticker;
  final _frame = ValueNotifier<double>(0);

  /// The finger aiming now (court coordinates).
  ({int pointer, Offset down, Offset at})? _aim;

  /// The dart in the air.
  ({Hit hit, Seat by, double t0})? _flight;

  /// Darts stuck in the board and whose they are (rules seat); kept after the turn ends while the guide counts.
  List<Hit> _shown = const [];
  Seat _shownSeat = Seat.a;
  _Say? _say;
  Timer? _flightTimer, _holdTimer, _hintTimer;
  ({SipkyV2Action action, MessageKey key, Seat seat})? _hint;
  final _ai = Prng(1); // the darts AI is deterministic (spec "AI")

  @override
  void initState() {
    super.initState();
    initShell();
    _court = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _t.rotateCourtMs),
    );
    _ticker = createTicker((d) => _frame.value = d.inMicroseconds / 1e6)..start();
    _start(first: true);
  }

  @override
  void newGame() => _start(first: false);

  void _start({required bool first}) {
    resetShell(first: first);
    final guide = _s.mode == SeatMode.solo ? rulesOf(Seat.b) : null;
    int scatter(Seat s) => s == guide ? _g.aiScatter[(_s.aiLevel - 1).clamp(0, 4)] : _g.playerScatter;
    _st = _rules.start(SipkyV2Config.fromTuning(_g, scatterA: scatter(Seat.a), scatterB: scatter(Seat.b)), roundSeed);
    for (final t in [_flightTimer, _holdTimer, _hintTimer]) {
      t?.cancel();
    }
    _holdTimer = null;
    _aim = null;
    _flight = null;
    _shown = const [];
    _say = null;
    _hint = null;
    _court.value = _courtFor(phys(Seat.a));
    widget.onState?.call(_st);
  }

  @override
  void dispose() {
    disposeShell();
    for (final t in [_flightTimer, _holdTimer, _hintTimer]) {
      t?.cancel();
    }
    _ticker.dispose();
    _court.dispose();
    _frame.dispose();
    super.dispose();
  }

  Seat? get _physToMove => _rules.toMove(_st) == null ? null : phys(_st.turn);

  /// The board turns to the thrower only when two people sit face to face (4.5: solo and loutky stay upright).
  double _courtFor(Seat p) => _s.mode == SeatMode.naproti && p == Seat.b ? 1 : 0;
  bool get _busy => _flight != null || _holdTimer != null || _court.isAnimating;

  @override
  void afterMove() {
    if (!mounted || _busy || finishIfOver(_st.over)) return;
    if (clock.elapsed.inSeconds >= _g.timeCapS) {
      _apply(const SipkyV2Action.timeout());
      return;
    }
    final mover = _physToMove!;
    swingAndGuide(
      mover,
      () => _busy ? null : _physToMove,
      () => _apply(_rules.aiAction(_st, rulesOf(mover), _s.aiLevel, _ai)),
      also: [_court.animateTo(_courtFor(mover)).orCancel.catchError((_) {})],
    );
  }

  void _apply(SipkyV2Action a) {
    final prev = _st;
    _st = _rules.apply(prev, a);
    widget.onState?.call(_st);
    _hint = null;
    _aim = null;
    if (a.by == null) {
      afterMove();
      return;
    }
    final seat = a.by!;
    setState(() => _flight = (hit: _st.lastHit, by: seat, t0: _frame.value));
    _flightTimer = Timer(Duration(milliseconds: _g.flightMs), () => _landed(prev, seat));
  }

  /// The dart sticks; the guide counts. A finished turn stays on the board for `sum_ms`, then the board turns.
  void _landed(SipkyV2State prev, Seat seat) {
    if (!mounted) return;
    final hit = _st.lastHit;
    final turnDone = _st.over || _st.turn != prev.turn;
    final bust = prev.left(seat) - hit.points < 0;
    final darts = [...prev.hits, hit];
    _s.sound.play(hit.points == 0 ? 'flip' : (hit.mult >= 2 ? 'capture' : 'place'));
    final sum = darts.fold<int>(0, (s, h) => s + h.points);
    final left = _st.left(seat);
    final _Say say = bust
        ? (key: MessageKey.sipkyBust, args: {'left': left})
        : !turnDone && SipkyTable.oneDartFinish(left)
        ? (key: MessageKey.sipkyFinish, args: {'left': left})
        : (key: MessageKey.sipkySum, args: {'darts': darts.map((h) => h.points).join(' + '), 'sum': sum, 'left': left});
    setState(() {
      _flight = null;
      _shown = darts;
      _shownSeat = seat;
      _say = say;
    });
    if (turnDone) {
      guideSpeak(say.key);
      _holdTimer = Timer(Duration(milliseconds: _g.sumMs), () {
        if (!mounted) return;
        setState(() {
          _holdTimer = null;
          _shown = const [];
        });
        afterMove();
      });
    } else {
      afterMove();
    }
  }

  /// Board units of the aim, with the crosshair's sway (UI only, the rules add their own scatter).
  (int, int) _aimPoint(_Board b) {
    final a = _aim!;
    final p = b.toBoard(b.centre + (a.at - a.down) + Offset(0, b.reach(_g.flickReachPct)));
    final w = _wobble;
    return ((p.dx + w.dx).round(), (p.dy + w.dy).round());
  }

  Offset get _wobble {
    final t = _frame.value * 2 * math.pi * _g.wobbleHz;
    return Offset(_g.playerWobble * math.sin(t), _g.playerWobble * math.sin(t * 1.37 + 1.1));
  }

  void _onTable(SeatPointer p, _Board b) {
    if (!playing || _busy || isGuide(p.seat)) return;
    final at = b.court(p.local);
    switch (p.phase) {
      case PointerPhase.down:
        if (_aim == null && b.inZone(at, _g.throwZone)) setState(() => _aim = (pointer: p.pointer, down: at, at: at));
      case PointerPhase.move:
        if (_aim?.pointer == p.pointer) setState(() => _aim = (pointer: p.pointer, down: _aim!.down, at: at));
      case PointerPhase.up:
        final a = _aim;
        if (a == null || a.pointer != p.pointer) return;
        _aim = (pointer: p.pointer, down: a.down, at: at);
        if (a.down.dy - at.dy < b.reach(_g.flickMinPct)) {
          setState(() => _aim = null);
          return;
        }
        final (x, y) = _aimPoint(b);
        _apply(SipkyV2Action(_st.turn, x, y));
      case PointerPhase.cancel:
        if (_aim?.pointer == p.pointer) setState(() => _aim = null);
    }
  }

  void _askHint(Seat p) {
    if (_busy || !takeHint(p, _physToMove)) return;
    final seat = rulesOf(p);
    final a = _rules.aiAction(_st, seat, _s.tuning.ai.hintLevel, _ai);
    final key = hintKey(_rules.explain(_st, a));
    _hintTimer?.cancel();
    setState(() => _hint = (action: a, key: key, seat: p));
    guideSpeak(key);
    _hintTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _hint = null) : null);
  }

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
            aspect: 0.72,
            puppets: _s.mode == SeatMode.loutky,
          );
          final size = layout.table.size;
          seesaw.maxDeg = _s.noSwing
              ? 0
              : TableProjection.safeDeg(
                  size,
                  size.height / 18,
                  deg: _t.tilt.deg,
                  camera: _t.tilt.camera,
                  minDp: _t.cellMinTiltedDp * 0.5,
                );
          return shellStack(
            layout: layout,
            table: AnimatedBuilder(
              animation: Listenable.merge([seesaw, _frame, _court]),
              builder: (context, _) => CustomPaint(size: size, painter: _BoardPainter(this, _boardOf(size))),
            ),
            apron: _apron,
            router: SeatPointerRouter(
              layout: layout,
              touch: () => touchFor(_physToMove, busy: _busy || seesaw.swinging),
              onTable: (p) => _onTable(p, _boardOf(size)),
            ),
          );
        },
      ),
    );
  }

  _Board _boardOf(Size size) => _Board(
    size,
    projection: TableProjection(size, deg: seesaw.deg, camera: _t.tilt.camera),
    angle: _court.value * math.pi,
  );

  Widget _apron(Seat p) {
    final rulesSeat = rulesOf(p);
    final toMove = phase == TablePhase.play && _physToMove == p;
    final say = _say == null ? null : tr(_loc, _say!.key, _say!.args);
    final hint = _hint != null && _hint!.seat == p ? tr(_loc, _hint!.key) : null;
    final notice = hint ?? say ?? (toMove && !isGuide(p) ? tr(_loc, MessageKey.sipkyFlick) : null);
    return Apron(
      turned: _s.mode == SeatMode.naproti && p == Seat.b,
      buttonDp: _t.buttonDp,
      data: ApronData(
        seat: p,
        team: rulesSeat == Seat.a ? 0 : 1,
        score: '${_st.left(rulesSeat)}',
        toMove: toMove,
        notice: notice,
        guide: isGuide(p),
        hand: _DartChips(
          points: [if (_shownSeat == rulesSeat) ..._shown.map((h) => h.points)],
          size: _t.buttonDp * 0.62,
          team: rulesSeat == Seat.a ? 0 : 1,
        ),
        hintsLeft: hintBadge(p),
        onHint: toMove ? () => _askHint(p) : null,
        onPause: phase == TablePhase.play ? () => setPaused(true) : null,
      ),
    );
  }
}

/// Three dart slots in the apron: the points of each dart of the turn, big digits for non-readers.
class _DartChips extends StatelessWidget {
  const _DartChips({required this.points, required this.size, required this.team});

  final List<int> points;
  final double size;
  final int team;

  @override
  // The hand slot can be narrow on a phone: the chips shrink to fit it.
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: _row());

  Widget _row() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: const EdgeInsets.only(left: Tokens.spaceSm / 2),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(
                i < points.length ? (team == 0 ? Tokens.colorTeamA : Tokens.colorTeamB) : Tokens.colorUiButton,
              ),
            ),
            child: i < points.length
                ? Text(
                    '${points[i]}',
                    style: TextStyle(
                      color: Color(team == 0 ? Tokens.colorUiBackground : Tokens.colorUiText),
                      fontSize: size * 0.42,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : null,
          ),
        ),
    ],
  );
}
