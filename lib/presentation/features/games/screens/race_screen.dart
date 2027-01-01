import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';

import '../../../../core/services/race_sound.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../core/utils/haptic_util.dart';
import '../../../shared/widgets/glow_button.dart';
import '../../../shared/widgets/loading_dots.dart';
import '../../../shared/widgets/neon_back_button.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/race_bloc.dart';
import 'race_painter.dart';

class RaceScreen extends StatelessWidget {
  const RaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthBloc>().state;
    final user = auth is Authenticated ? auth.user : null;
    return BlocProvider(
      create: (_) => GetIt.I<RaceBloc>()
        ..add(RaceOpened(coupleId: user?.coupleId ?? '', userId: user?.id ?? '')),
      child: BlocListener<RaceBloc, RaceState>(
        listenWhen: (_, b) => b.error != null,
        listener: (context, state) =>
            ScaffoldMessenger.of(context).showSnackBar(appSnackBar(content: Text(state.error!))),
        child: const _Body(),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _sound = RaceSound();
  bool _revving = false, _inFront = true, _onTop = true;

  /// The race is what the player sees: the app is open and nothing covers this screen.
  bool get _visible => _inFront && _onTop;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    final bloc = context.read<RaceBloc>();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      final delta = elapsed - _last;
      _last = elapsed;
      if (_visible && bloc.state.phase != RacePhase.idle) bloc.add(RaceTicked(delta));
    })..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inFront = state == AppLifecycleState.resumed;
    _visibilityChanged();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on the route, so this runs again when another screen covers or uncovers the race.
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (onTop == _onTop) return;
    _onTop = onTop;
    _visibilityChanged();
  }

  /// Out of sight the ride pauses: no steps, no sound, and the stick lets go.
  void _visibilityChanged() {
    final bloc = context.read<RaceBloc>();
    if (!_visible) {
      _revving = false;
      bloc.add(RaceSteered(0, 0));
    }
    bloc.add(_visible ? RaceShown() : RaceHidden());
    _engine(bloc.state);
  }

  void _cue(RaceCue cue) {
    if (_visible) _sound.play(cue);
  }

  void _engine(RaceState s) => _sound.engine(
        on: _visible && s.inPlay,
        revving: _revving && s.phase == RacePhase.riding && (s.me?.stun ?? 0) == 0,
      );

  void _onSteering(bool moving) {
    _revving = moving;
    _engine(context.read<RaceBloc>().state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sound.dispose();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) => a.phase != b.phase || (a.me?.stun ?? 0) > 0 != (b.me?.stun ?? 0) > 0,
          listener: (_, state) => _engine(state),
        ),
        // 3, 2, 1, go.
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) =>
              b.phase == RacePhase.countdown &&
              (a.phase != RacePhase.countdown || (a.countdownMs / 1000).ceil() != (b.countdownMs / 1000).ceil()),
          listener: (_, __) => _cue(RaceCue.beep),
        ),
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) => a.phase == RacePhase.countdown && b.phase == RacePhase.riding,
          listener: (_, __) => _cue(RaceCue.go),
        ),
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) => b.phase == RacePhase.riding && a.parcel.carrier != b.parcel.carrier && b.parcel.carrier != null,
          listener: (_, state) =>
              _cue(state.parcel.rev == 1 && state.carrying ? RaceCue.pickup : RaceCue.steal),
        ),
        // Traffic (a stall that is not from being robbed).
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) =>
              (a.me?.stun ?? 0) == 0 && (b.me?.stun ?? 0) > 0 && a.parcel.carrier == b.parcel.carrier,
          listener: (_, __) {
            _cue(RaceCue.crash);
            _cue(RaceCue.horn);
          },
        ),
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) => a.phase != RacePhase.over && b.phase == RacePhase.over && b.parcel.winner != null,
          listener: (_, state) => _cue(state.won ? RaceCue.win : RaceCue.lose),
        ),
        // Crashed, robbed or robbing.
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) =>
              (a.me?.stun ?? 0) == 0 && (b.me?.stun ?? 0) > 0 || a.parcel.carrier != b.parcel.carrier && b.parcel.carrier != null,
          listener: (_, __) => HapticUtil.medium(),
        ),
        BlocListener<RaceBloc, RaceState>(
          listenWhen: (a, b) => a.phase != RacePhase.over && b.phase == RacePhase.over && b.parcel.winner != null,
          listener: (_, __) => HapticUtil.heavy(),
        ),
      ],
      child: Scaffold(
        backgroundColor: AppColors.bg1,
        body: SafeArea(
          // While riding, the parts that move rebuild by themselves (see _Ride).
          child: BlocBuilder<RaceBloc, RaceState>(
            buildWhen: (a, b) => a.loading != b.loading || a.phase == RacePhase.idle || b.phase == RacePhase.idle,
            builder: (context, state) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
                  child: Row(
                    children: [
                      const NeonBackButton(),
                      const SizedBox(width: 14),
                      Expanded(child: Text('Delivery race', style: AppTextStyles.h2.copyWith(fontSize: 22))),
                      IconButton(
                        tooltip: _sound.muted ? 'Turn sound on' : 'Turn sound off',
                        icon: Icon(_sound.muted ? Icons.volume_off : Icons.volume_up, color: AppColors.textMuted),
                        onPressed: () {
                          setState(() => _sound.muted = !_sound.muted);
                          _engine(context.read<RaceBloc>().state);
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: state.loading
                      ? const Center(child: LoadingDots())
                      : state.phase == RacePhase.idle
                          ? _Lobby(state: state)
                          : _Ride(onSteering: _onSteering),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Lobby extends StatelessWidget {
  const _Lobby({required this.state});
  final RaceState state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<RaceBloc>();
    final name = state.partnerName;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        const Center(child: Text('🛵', style: TextStyle(fontSize: 64))),
        const SizedBox(height: 12),
        Text('One parcel, two riders', style: AppTextStyles.h3, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          'Grab the parcel at the kitchen 🍳 and take it to the house 🏠. Ride into $name to steal it. '
          'First delivery wins. Drag anywhere to steer, and mind the traffic.',
          style: AppTextStyles.bodyMuted,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        if (!state.gameActive)
          GlowButton(label: 'Invite to a race', isLoading: state.busy, onTap: () => bloc.add(RaceInvited()))
        else if (state.partnerHere)
          GlowButton(label: 'Start', onTap: () => bloc.add(RaceLiveStarted()))
        else
          Text('Waiting for $name to open the game…', style: AppTextStyles.h4, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: () => bloc.add(RacePracticeStarted()), child: const Text('Practise alone')),
        if (state.gameActive)
          TextButton(
            onPressed: () => bloc.add(RaceGameEnded()),
            child: const Text('End game', style: TextStyle(color: AppColors.textMuted)),
          ),
      ],
    );
  }
}

class _Ride extends StatefulWidget {
  const _Ride({required this.onSteering});
  final ValueChanged<bool> onSteering;

  @override
  State<_Ride> createState() => _RideState();
}

class _RideState extends State<_Ride> {
  /// Drag distance (px) that means full speed.
  static const _reach = 40.0;
  Offset? _origin, _finger;

  void _steer(Offset? finger) {
    final origin = _origin;
    var v = finger == null || origin == null ? Offset.zero : (finger - origin) / _reach;
    if (v.distance > 1) v = v / v.distance;
    if (v.distance < 0.2) v = Offset.zero;
    context.read<RaceBloc>().add(RaceSteered(v.dx, v.dy));
    widget.onSteering(v != Offset.zero);
    setState(() => _finger = finger);
  }

  String _status(RaceState s) {
    final name = s.partnerName;
    if (s.abandoned) return 'Round stopped';
    if (s.live && !s.partnerHere) return '$name left the race';
    if (s.parcel.carrier == null) return 'Grab the parcel at the kitchen 🍳';
    if (s.carrying) return s.shield > 0 ? 'Got it! Go to the house 🏠' : 'Deliver it, and do not get caught';
    return s.shield > 0 ? '$name has the parcel…' : '$name has it: ride into them!';
  }

  /// What the countdown and the end card show; they are rebuilt only when this changes.
  static Object _shown(RaceState s) =>
      (s.phase, (s.countdownMs / 1000).ceil(), s.partnerHere, s.partnerName, s.parcel.winner, s.live);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: BlocSelector<RaceBloc, RaceState, (String, String)>(
            selector: (s) =>
                (_status(s), s.live ? 'You ${s.myWins} : ${s.partnerWins} ${s.partnerName}' : 'Practice'),
            builder: (_, text) => Column(
              children: [
                Text(text.$1, style: AppTextStyles.h4, textAlign: TextAlign.center),
                Text(text.$2, style: AppTextStyles.label),
              ],
            ),
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Town map. Drag to steer your scooter.',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (d) {
                      _origin = d.localPosition;
                      _steer(d.localPosition);
                    },
                    onPanUpdate: (d) => _steer(d.localPosition),
                    onPanEnd: (_) => _steer(null),
                    onPanCancel: () => _steer(null),
                    child: RepaintBoundary(
                      child: BlocBuilder<RaceBloc, RaceState>(
                        builder: (_, s) => CustomPaint(
                          painter: TownPainter(s, stickOrigin: _finger == null ? null : _origin, finger: _finger),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: BlocBuilder<RaceBloc, RaceState>(
                  buildWhen: (a, b) => _shown(a) != _shown(b),
                  builder: _overlay,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The countdown, or the card that ends a round. Empty space lets drags through to the map.
  Widget _overlay(BuildContext context, RaceState s) {
    if (s.phase == RacePhase.countdown) {
      return IgnorePointer(
        child: Center(
          child: Text('${(s.countdownMs / 1000).ceil()}', style: AppTextStyles.h2.copyWith(fontSize: 96)),
        ),
      );
    }
    if (s.phase != RacePhase.over) return const SizedBox.shrink();
    final bloc = context.read<RaceBloc>();
    return Center(
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.bg1.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.abandoned
                  ? '${s.partnerName} ${s.partnerHere ? 'stepped away' : 'left the race'}'
                  : !s.won
                      ? '${s.partnerName} delivered first'
                      : s.live ? 'Delivered! You win 🏆' : 'Delivered in ${(s.step / 60).toStringAsFixed(1)} s',
              style: AppTextStyles.h3,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (!s.live || s.partnerHere)
              GlowButton(
                label: 'Ride again',
                onTap: () => bloc.add(s.live ? RaceLiveStarted() : RacePracticeStarted()),
              ),
            TextButton(
              onPressed: () => bloc.add(RaceLeft()),
              child: const Text('Back', style: TextStyle(color: AppColors.textMuted)),
            ),
          ],
        ),
      ),
    );
  }
}
