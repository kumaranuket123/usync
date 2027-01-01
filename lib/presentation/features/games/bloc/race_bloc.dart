import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/game_session.dart';
import '../../../../domain/games/delivery_race.dart';
import '../../../../domain/repositories/i_auth_repository.dart';
import '../../../../domain/repositories/i_couple_repository.dart';
import '../../../../domain/repositories/i_game_repository.dart';
import '../../../../domain/repositories/i_race_repository.dart';

sealed class RaceEvent {}

class RaceOpened extends RaceEvent {
  RaceOpened({required this.coupleId, required this.userId});
  final String coupleId, userId;
}

/// Creates the live game (the partner gets the "started a game" push).
class RaceInvited extends RaceEvent {}

/// Starts a round on both phones; this phone is the host.
class RaceLiveStarted extends RaceEvent {}

class RacePracticeStarted extends RaceEvent {}

/// The stick moved: a vector no longer than 1.
class RaceSteered extends RaceEvent {
  RaceSteered(this.x, this.y);
  final double x, y;
}

/// Time passed on the screen (sent by its ticker).
class RaceTicked extends RaceEvent {
  RaceTicked(this.delta);
  final Duration delta;
}

class RaceLeft extends RaceEvent {}

/// Another screen covers the race, or the app is in the background.
class RaceHidden extends RaceEvent {}

/// The race is what the player sees again.
class RaceShown extends RaceEvent {}

class RaceGameEnded extends RaceEvent {}

class _SessionChanged extends RaceEvent {
  _SessionChanged(this.session);
  final GameSession? session;
}

class _PartnerPresence extends RaceEvent {
  _PartnerPresence(this.here);
  final bool here;
}

class _MessageArrived extends RaceEvent {
  _MessageArrived(this.message);
  final RaceMessage message;
}

class _PartnerNamed extends RaceEvent {
  _PartnerNamed(this.name);
  final String name;
}

enum RacePhase { idle, countdown, riding, over }

class RaceState extends Equatable {
  const RaceState({
    this.loading = true,
    this.session,
    this.busy = false,
    this.error,
    this.partnerHere = false,
    this.partnerName = 'Your partner',
    this.userId = '',
    this.phase = RacePhase.idle,
    this.live = false,
    this.countdownMs = 0,
    this.round,
    this.step = 0,
    this.me,
    this.partner,
    this.parcel = const Parcel(),
    this.shield = 0,
    this.myWins = 0,
    this.partnerWins = 0,
  });

  final bool         loading;
  final GameSession? session;
  final bool         busy;
  final String?      error;
  final bool         partnerHere;
  final String       partnerName, userId;
  final RacePhase    phase;
  /// Against the partner, not practising.
  final bool         live;
  final int          countdownMs;
  final DeliveryRound? round;
  /// Steps ridden this round; the traffic is drawn from it.
  final int          step;
  final Rider?       me, partner;
  final Parcel       parcel;
  /// Steps during which the parcel cannot be stolen.
  final int          shield;
  final int          myWins, partnerWins;

  bool get gameActive => session?.isActive ?? false;
  bool get carrying => parcel.carrier == userId;
  bool get won => parcel.winner == userId;
  bool get inPlay => phase == RacePhase.countdown || phase == RacePhase.riding;
  /// The round was stopped before anybody delivered, because the partner went away.
  bool get abandoned => phase == RacePhase.over && parcel.winner == null;

  RaceState copyWith({
    bool? loading, GameSession? session, bool clearSession = false, bool? busy, String? error, bool? partnerHere,
    String? partnerName, String? userId, RacePhase? phase, bool? live, int? countdownMs, DeliveryRound? round,
    int? step, Rider? me, Rider? partner, Parcel? parcel, int? shield, int? myWins, int? partnerWins,
  }) =>
      RaceState(
        loading:     loading     ?? this.loading,
        session:     clearSession ? null : (session ?? this.session),
        busy:        busy        ?? this.busy,
        error:       error,
        partnerHere: partnerHere ?? this.partnerHere,
        partnerName: partnerName ?? this.partnerName,
        userId:      userId      ?? this.userId,
        phase:       phase       ?? this.phase,
        live:        live        ?? this.live,
        countdownMs: countdownMs ?? this.countdownMs,
        round:       round       ?? this.round,
        step:        step        ?? this.step,
        me:          me          ?? this.me,
        partner:     partner     ?? this.partner,
        parcel:      parcel      ?? this.parcel,
        shield:      shield      ?? this.shield,
        myWins:      myWins      ?? this.myWins,
        partnerWins: partnerWins ?? this.partnerWins,
      );

  @override
  List<Object?> get props => [
        loading, session, busy, error, partnerHere, partnerName, userId, phase, live, countdownMs, round, step,
        me, partner, parcel, shield, myWins, partnerWins,
      ];
}

class RaceBloc extends Bloc<RaceEvent, RaceState> {
  RaceBloc({
    required this.gameRepository,
    required this.raceRepository,
    required this.authRepository,
    required this.coupleRepository,
  }) : super(const RaceState()) {
    on<RaceOpened>(_onOpened);
    on<_SessionChanged>(_onSessionChanged);
    on<_PartnerPresence>(_onPresence);
    on<RaceHidden>((_, __) => _visible = false);
    on<RaceShown>(_onShown);
    on<_PartnerNamed>((e, emit) => emit(state.copyWith(partnerName: e.name)));
    on<_MessageArrived>(_onMessage);
    on<RaceInvited>(_onInvited);
    on<RaceLiveStarted>(_onLiveStarted);
    on<RacePracticeStarted>(_onPracticeStarted);
    on<RaceSteered>((e, _) {
      _stickX = e.x;
      _stickY = e.y;
    });
    on<RaceTicked>(_onTicked);
    on<RaceLeft>((_, emit) => emit(_idle(state)));
    on<RaceGameEnded>(_onGameEnded);
  }

  final IGameRepository   gameRepository;
  final IRaceRepository   raceRepository;
  final IAuthRepository   authRepository;
  final ICoupleRepository coupleRepository;

  static const countdown = 3000;
  /// How often (in steps) the partner is told where this scooter is.
  static const reportEvery = 12;
  static const shieldSteps = 120;
  /// A live round stops after this long without hearing from the partner.
  static const silenceMs = 5000;
  /// Steps a partner is carried on in their last direction while waiting for the next report.
  static const predictSteps = reportEvery * 2;
  static const _stepMs = raceStepSeconds * 1000;

  String _coupleId = '', _userId = '', _raceId = '';
  bool _host = false, _visible = true;
  /// What Presence said last. It can lag behind the partner's own "hello", so only a change counts.
  bool _presentBefore = false;
  double _accMs = 0, _stickX = 0, _stickY = 0;
  /// Where the partner should be by now, from their last report; their scooter glides there.
  Rider? _partnerTarget;
  double _partnerVx = 0, _partnerVy = 0, _myVx = 0, _myVy = 0, _silentMs = 0;
  int _seq = 0, _partnerSeq = 0, _ahead = 0;
  /// The partner has reported from this round, so a new start from them is not a double tap.
  bool _heard = false;
  StreamSubscription<List<GameSession>>? _sessions;
  StreamSubscription<RaceMessage>?       _messages;
  StreamSubscription<bool>?              _presence;

  Future<void> _onOpened(RaceOpened e, Emitter<RaceState> emit) async {
    _coupleId = e.coupleId; _userId = e.userId;
    _presentBefore = false;
    emit(state.copyWith(userId: _userId));
    await _sessions?.cancel();
    await _messages?.cancel();
    await _presence?.cancel();
    unawaited(_loadPartner());
    _sessions = gameRepository.watchSessions(_coupleId).listen(
      (all) {
        if (isClosed) return;
        final mine = all.where((s) => s.type == GameType.race).toList();
        add(_SessionChanged(mine.where((s) => s.isActive).firstOrNull ?? mine.firstOrNull));
      },
      onError: (_) {},
    );
    _messages = raceRepository.watch(_coupleId).listen(
      (m) { if (!isClosed && m.from != _userId) add(_MessageArrived(m)); },
      onError: (_) {},
    );
    _announce();
    _presence = raceRepository.watchPartnerHere(coupleId: _coupleId, userId: _userId).listen(
      (here) { if (!isClosed) add(_PartnerPresence(here)); },
      onError: (_) {},
    );
    _sayHello();
  }

  void _announce() {
    gameRepository.enterGame(coupleId: _coupleId, userId: _userId, type: GameType.race).catchError((_) {});
  }

  /// In case Presence is slow (the partner answers "here").
  void _sayHello() => _send(RaceMessage(type: RaceMessageType.hello, from: _userId));

  /// Whatever covered the race may have announced another screen: say again where this player is.
  void _onShown(RaceShown _, Emitter<RaceState> emit) {
    if (_visible) return;
    _visible = true;
    if (_coupleId.isEmpty) return;
    _announce();
    _sayHello();
  }

  void _onPresence(_PartnerPresence e, Emitter<RaceState> emit) {
    final before = _presentBefore;
    _presentBefore = e.here;
    if (e.here || before) emit(state.copyWith(partnerHere: e.here));
  }

  Future<void> _loadPartner() async {
    try {
      final couple  = await coupleRepository.getCouple(_coupleId);
      final partner = await authRepository.getUserById(couple.partnerIdFor(_userId));
      final name = partner?.username;
      if (!isClosed && name != null) add(_PartnerNamed(name));
    } catch (_) {} // only the name on screen; the default stays
  }

  void _send(RaceMessage m) {
    raceRepository.send(coupleId: _coupleId, message: m).catchError((_) {});
  }

  void _onSessionChanged(_SessionChanged e, Emitter<RaceState> emit) {
    final wasActive = state.gameActive;
    final fresh = e.session?.id != state.session?.id;
    var next = state.copyWith(loading: false, session: e.session, clearSession: e.session == null);
    if (fresh) next = next.copyWith(myWins: 0, partnerWins: 0);
    // The partner ended the game in the middle of a round.
    if (next.live && wasActive && !next.gameActive) next = _idle(next);
    emit(next);
  }

  Future<void> _onInvited(RaceInvited _, Emitter<RaceState> emit) async {
    if (state.busy) return;
    emit(state.copyWith(busy: true));
    try {
      await gameRepository.start(coupleId: _coupleId, userId: _userId, type: GameType.race, state: {});
      emit(state.copyWith(busy: false));
    } catch (_) {
      emit(state.copyWith(busy: false, error: 'Could not start the game. Check your connection.'));
    }
  }

  RaceState _idle(RaceState s) {
    _raceId = '';
    _stickX = _stickY = 0;
    return s.copyWith(phase: RacePhase.idle, live: false, parcel: const Parcel(), step: 0, shield: 0);
  }

  /// A new round, side by side at the start: the host on the left.
  RaceState _begin(RaceState s, int seed, {required bool live, required bool host}) {
    final round = DeliveryRound(seed);
    _host = host;
    _accMs = 0;
    Rider at(bool left) => Rider(x: round.start.x + (left ? -0.3 : 0.3), y: round.start.y);
    final other = at(!host);
    _partnerTarget = other;
    _partnerVx = _partnerVy = _myVx = _myVy = _silentMs = 0;
    _seq = _partnerSeq = _ahead = 0;
    _heard = false;
    return s.copyWith(
      phase: RacePhase.countdown, live: live, countdownMs: countdown, round: round, step: 0, shield: 0,
      parcel: const Parcel(), me: at(host), partner: other,
    );
  }

  void _onLiveStarted(RaceLiveStarted _, Emitter<RaceState> emit) {
    final waiting = state.phase == RacePhase.idle || state.phase == RacePhase.over;
    if (!waiting || !state.gameActive || !state.partnerHere) return;
    final seed = Random().nextInt(1 << 30);
    _raceId = '${DateTime.now().microsecondsSinceEpoch}-$seed';
    _send(RaceMessage(type: RaceMessageType.go, from: _userId, raceId: _raceId, seed: seed));
    emit(_begin(state, seed, live: true, host: true));
  }

  void _onPracticeStarted(RacePracticeStarted _, Emitter<RaceState> emit) {
    if (state.phase != RacePhase.idle && state.phase != RacePhase.over) return;
    _raceId = '';
    emit(_begin(state, Random().nextInt(1 << 30), live: false, host: true));
  }

  void _onTicked(RaceTicked e, Emitter<RaceState> emit) {
    final ms = e.delta.inMicroseconds / 1000;
    if (state.phase == RacePhase.countdown) {
      final left = state.countdownMs - min(ms, 100).round();
      emit(left > 0 ? state.copyWith(countdownMs: left) : state.copyWith(countdownMs: 0, phase: RacePhase.riding));
      return;
    }
    if (state.phase != RacePhase.riding) return;
    if (state.live) {
      _silentMs += min(ms, 100);
      if (_silentMs >= silenceMs) {
        _dropRound();
        emit(_abandoned(state));
        return;
      }
    }
    // A long pause (app in the background) must not fast-forward the round.
    _accMs = min(_accMs + ms, 100);
    var next = state;
    // Frames of about one step would otherwise give none, then two: allow one that is a hair short.
    while (_accMs >= _stepMs - 1 && next.phase == RacePhase.riding) {
      _accMs -= _stepMs;
      next = _oneStep(next);
    }
    emit(next);
  }

  RaceState _abandoned(RaceState s) => s.copyWith(phase: RacePhase.over, parcel: const Parcel(), shield: 0);

  /// Tells the partner this round is off (not that this phone left the screen).
  void _dropRound() => _send(RaceMessage(type: RaceMessageType.bye, from: _userId, raceId: _raceId));

  RaceState _oneStep(RaceState s) {
    final round = s.round!;
    var me = s.me!.advance(_stickX, _stickY, loaded: s.carrying);
    final step = s.step + 1;
    if (me.safe == 0 && round.cars(step).any((c) => me.distanceTo(c.x, c.y) < 0.46)) me = me.stunned(60);
    _myVx = me.x - s.me!.x;
    _myVy = me.y - s.me!.y;
    final partner = s.live ? _follow(s.partner!) : s.partner!;
    var next = s.copyWith(step: step, me: me, partner: partner, shield: max(0, s.shield - 1));

    final claim = _claim(next);
    if (claim != null && _host) next = _withParcel(next, next.parcel.apply(claim, _userId, next.parcel.rev, shielded: next.shield > 0));
    final changed = next.parcel.rev != s.parcel.rev;
    if (s.live && (changed || claim != null && !_host && step % 4 == 0 || step % reportEvery == 0)) {
      _report(next, _host ? null : claim);
    }
    return next;
  }

  /// The partner's scooter one step on: carried in their last direction, easing onto where that puts them.
  Rider _follow(Rider shown) {
    var target = _partnerTarget;
    if (target == null) return shown;
    var vx = 0.0, vy = 0.0;
    if (_ahead < predictSteps && Town.isFree(target.x + _partnerVx, target.y + _partnerVy, Rider.radius)) {
      _ahead++;
      vx = _partnerVx;
      vy = _partnerVy;
      target = _partnerTarget = Rider(x: target.x + vx, y: target.y + vy, heading: target.heading);
    }
    final x = shown.x + vx, y = shown.y + vy;
    return Rider(x: x + (target.x - x) * 0.15, y: y + (target.y - y) * 0.15, heading: target.heading);
  }

  /// What this rider is doing to the parcel right now, as seen on this screen.
  ParcelClaim? _claim(RaceState s) {
    final round = s.round!, me = s.me!;
    if (me.stun > 0) return null;
    if (s.parcel.carrier == null) {
      return me.distanceTo(round.kitchen.x, round.kitchen.y) < 0.65 ? ParcelClaim.pickUp : null;
    }
    if (s.carrying) return me.distanceTo(round.house.x, round.house.y) < 0.65 ? ParcelClaim.deliver : null;
    final other = s.partner!;
    return s.shield == 0 && me.distanceTo(other.x, other.y) < 0.55 ? ParcelClaim.steal : null;
  }

  /// Takes on a new parcel: the shield, the stall of a rider who was robbed, and the win.
  RaceState _withParcel(RaceState s, Parcel parcel) {
    if (parcel.rev == s.parcel.rev) return s;
    var next = s.copyWith(parcel: parcel);
    if (parcel.winner != null) {
      final mine = parcel.winner == _userId;
      return next.copyWith(
        phase: RacePhase.over,
        myWins: s.live && mine ? s.myWins + 1 : s.myWins,
        partnerWins: s.live && !mine ? s.partnerWins + 1 : s.partnerWins,
      );
    }
    if (s.parcel.carrier != parcel.carrier) {
      next = next.copyWith(shield: shieldSteps);
      if (s.carrying) next = next.copyWith(me: next.me!.stunned(45));
    }
    return next;
  }

  void _report(RaceState s, ParcelClaim? claim) => _send(RaceMessage(
        type: RaceMessageType.ride, from: _userId, raceId: _raceId,
        x: s.me!.x, y: s.me!.y, heading: s.me!.heading,
        parcel: _host ? s.parcel : null, claim: claim, claimRev: s.parcel.rev,
        seq: ++_seq, vx: _myVx, vy: _myVy,
      ));

  void _onMessage(_MessageArrived e, Emitter<RaceState> emit) {
    final m = e.message;
    switch (m.type) {
      case RaceMessageType.hello:
        _send(RaceMessage(type: RaceMessageType.here, from: _userId));
        emit(state.copyWith(partnerHere: true));
      case RaceMessageType.here:
        emit(state.copyWith(partnerHere: true));
      case RaceMessageType.bye:
        // Without a round: they left the screen. With one: they stopped that round.
        final gone = m.raceId.isEmpty;
        final stops = state.live && state.inPlay && (gone || m.raceId == _raceId);
        final next = stops ? _abandoned(state) : state;
        emit(gone ? next.copyWith(partnerHere: false) : next);
      case RaceMessageType.go:
        if (m.raceId.isEmpty || m.raceId == _raceId) return;
        // Both pressed start at once: both phones keep the same one of the two. Once the partner has
        // been heard in this round, a new start means they came back and replaces it.
        if (state.live && state.inPlay && _host && !_heard && m.raceId.compareTo(_raceId) < 0) return;
        // Nobody is looking: do not start a round that would wait here and play later.
        if (!_visible) {
          _send(RaceMessage(type: RaceMessageType.bye, from: _userId, raceId: m.raceId));
          return;
        }
        _raceId = m.raceId;
        emit(_begin(state.copyWith(partnerHere: true), m.seed, live: true, host: false));
      case RaceMessageType.ride:
        if (!state.live || m.raceId != _raceId) return;
        // They are still riding a round that was stopped here (they missed being told).
        if (state.abandoned) {
          _dropRound();
          return;
        }
        _heard = true;
        _silentMs = 0;
        if (m.seq > _partnerSeq) {
          _partnerSeq = m.seq;
          _partnerTarget = Rider(x: m.x, y: m.y, heading: m.heading);
          _partnerVx = m.vx;
          _partnerVy = m.vy;
          _ahead = 0;
        }
        if (_host) {
          // The host's answer to what the other rider says they did.
          if (m.claim != null && state.phase == RacePhase.riding) {
            final parcel = state.parcel.apply(m.claim!, m.from, m.claimRev, shielded: state.shield > 0);
            if (parcel.rev != state.parcel.rev) {
              final next = _withParcel(state, parcel);
              _report(next, null);
              emit(next);
            }
          }
          // The round is over here but the other phone has not heard: say it again.
          if (state.phase == RacePhase.over) _report(state, null);
        } else if (m.parcel != null && m.parcel!.rev > state.parcel.rev) {
          emit(_withParcel(state, m.parcel!));
        }
    }
  }

  Future<void> _onGameEnded(RaceGameEnded _, Emitter<RaceState> emit) async {
    final s = state.session;
    if (s == null || !s.isActive) return;
    try {
      await gameRepository.finish(s.id);
    } catch (_) {
      emit(state.copyWith(error: 'Could not end the game. Check your connection.'));
    }
  }

  @override
  Future<void> close() async {
    if (_coupleId.isNotEmpty) {
      _send(RaceMessage(type: RaceMessageType.bye, from: _userId));
      gameRepository.leaveGame(coupleId: _coupleId, userId: _userId).catchError((_) {});
    }
    await _presence?.cancel();
    await _sessions?.cancel();
    await _messages?.cancel();
    return super.close();
  }
}
