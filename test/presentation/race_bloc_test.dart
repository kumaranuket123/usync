import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/entities/game_session.dart';
import 'package:usync/domain/games/delivery_race.dart';
import 'package:usync/domain/repositories/i_auth_repository.dart';
import 'package:usync/domain/repositories/i_couple_repository.dart';
import 'package:usync/domain/repositories/i_game_repository.dart';
import 'package:usync/domain/repositories/i_race_repository.dart';
import 'package:usync/presentation/features/games/bloc/race_bloc.dart';

class _FakeGames implements IGameRepository {
  final changes = StreamController<List<GameSession>>.broadcast();
  int entered = 0;

  @override
  Stream<List<GameSession>> watchSessions(String coupleId) => changes.stream;
  @override
  Future<void> enterGame({required String coupleId, required String userId, required GameType type}) async => entered++;
  @override
  Future<void> leaveGame({required String coupleId, required String userId}) async {}
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

class _FakeRaces implements IRaceRepository {
  final incoming = StreamController<RaceMessage>.broadcast();
  final sent = <RaceMessage>[];
  final presence = StreamController<bool>.broadcast();

  @override
  Future<void> send({required String coupleId, required RaceMessage message}) async => sent.add(message);
  @override
  Stream<RaceMessage> watch(String coupleId) => incoming.stream;
  @override
  Stream<bool> watchPartnerHere({required String coupleId, required String userId}) async* {
    yield true;
    yield* presence.stream;
  }
}

class _FakeAuth implements IAuthRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

class _FakeCouple implements ICoupleRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  late _FakeGames games;
  late _FakeRaces races;
  late RaceBloc bloc;

  setUp(() async {
    games = _FakeGames();
    races = _FakeRaces();
    bloc = RaceBloc(gameRepository: games, raceRepository: races, authRepository: _FakeAuth(), coupleRepository: _FakeCouple());
    bloc.add(RaceOpened(coupleId: 'c', userId: 'me'));
    await pump();
  });
  tearDown(() => bloc.close());

  Future<void> tick([int times = 1]) async {
    for (var i = 0; i < times; i++) {
      bloc.add(RaceTicked(const Duration(milliseconds: 100)));
    }
    await pump();
  }

  Future<RaceMessage> host() async {
    games.changes.add([
      GameSession(id: 'g', coupleId: 'c', type: GameType.race, isActive: true, state: const {}, version: 0, updatedAt: DateTime(2026)),
    ]);
    await pump();
    bloc.add(RaceLiveStarted());
    await pump();
    return races.sent.lastWhere((m) => m.type == RaceMessageType.go);
  }

  test('the stick moves your scooter once the countdown is over', () async {
    bloc.add(RacePracticeStarted());
    bloc.add(RaceSteered(0, -1));
    await pump();
    final start = bloc.state.me!;
    await tick(10);
    expect(bloc.state.me, same(start));
    await tick(30);
    expect(bloc.state.phase, RacePhase.riding);
    expect(bloc.state.step, greaterThan(0));
  });

  test('the host grants the partner a pick up, a delivery, and counts their win', () async {
    final go = await host();
    await tick(31);
    Future<void> claim(ParcelClaim c, int rev) async {
      races.incoming.add(RaceMessage(type: RaceMessageType.ride, from: 'partner', raceId: go.raceId, claim: c, claimRev: rev));
      await pump();
    }

    await claim(ParcelClaim.pickUp, 0);
    expect(bloc.state.parcel.carrier, 'partner');
    expect(races.sent.last.parcel!.rev, 1);
    await claim(ParcelClaim.deliver, 1);
    expect(bloc.state.phase, RacePhase.over);
    expect((bloc.state.myWins, bloc.state.partnerWins), (0, 1));
  });

  test("the other phone follows the host's parcel and ignores an old round", () async {
    races.incoming.add(const RaceMessage(type: RaceMessageType.go, from: 'partner', raceId: 'r', seed: 5));
    await pump();
    expect(bloc.state.round!.seed, 5);
    for (final (race, winner) in [('old', 'partner'), ('r', 'me')]) {
      races.incoming.add(RaceMessage(
        type: RaceMessageType.ride, from: 'partner', raceId: race,
        parcel: Parcel(carrier: winner, winner: winner, rev: 2),
      ));
    }
    await pump();
    expect((bloc.state.myWins, bloc.state.partnerWins), (1, 0));
  });

  RaceMessage ride(String raceId, {int seq = 1, double x = 1, double y = 1, double vx = 0}) =>
      RaceMessage(type: RaceMessageType.ride, from: 'partner', raceId: raceId, seq: seq, x: x, y: y, vx: vx);

  Future<void> receive(RaceMessage m) async {
    races.incoming.add(m);
    await pump();
  }

  test('the round stops when the partner leaves the screen', () async {
    await host();
    await tick(31);
    await receive(const RaceMessage(type: RaceMessageType.bye, from: 'partner'));
    expect(bloc.state.abandoned, isTrue);
    expect(bloc.state.partnerHere, isFalse);
    expect((bloc.state.myWins, bloc.state.partnerWins), (0, 0));
  });

  test('the round stops after the partner goes quiet, and they are told', () async {
    final go = await host();
    await tick(31);
    await tick(40);
    await receive(ride(go.raceId));
    await tick(40);
    expect(bloc.state.phase, RacePhase.riding);
    await tick(11);
    expect(bloc.state.abandoned, isTrue);
    expect((races.sent.last.type, races.sent.last.raceId), (RaceMessageType.bye, go.raceId));
    // They missed it and are still riding: they are told again.
    races.sent.clear();
    await receive(ride(go.raceId, seq: 2));
    expect(races.sent.single.type, RaceMessageType.bye);
  });

  test('a partner who came back can start a new round over a running one', () async {
    final go = await host();
    await tick(31);
    await receive(ride(go.raceId));
    await receive(const RaceMessage(type: RaceMessageType.go, from: 'partner', raceId: '0', seed: 9));
    expect(bloc.state.round!.seed, 9);
    expect(bloc.state.phase, RacePhase.countdown);
  });

  test('when both press start at once the later round wins', () async {
    await host();
    await receive(const RaceMessage(type: RaceMessageType.go, from: 'partner', raceId: '0', seed: 9));
    expect(bloc.state.round!.seed, isNot(9));
  });

  test("the partner keeps moving between reports and a late report is not used", () async {
    final go = await host();
    await tick(31);
    final start = bloc.state.round!.start;
    await receive(ride(go.raceId, seq: 2, x: start.x, y: start.y, vx: 0.05));
    await tick();
    final moved = bloc.state.partner!.x;
    expect(moved, greaterThan(start.x));
    await receive(ride(go.raceId, seq: 1, x: 0.3, y: start.y));
    await tick();
    expect(bloc.state.partner!.x, greaterThanOrEqualTo(moved));
  });

  test('a start received while the race is out of sight is turned down', () async {
    bloc.add(RaceHidden());
    await receive(const RaceMessage(type: RaceMessageType.go, from: 'partner', raceId: 'r', seed: 5));
    expect(bloc.state.phase, RacePhase.idle);
    expect((races.sent.last.type, races.sent.last.raceId), (RaceMessageType.bye, 'r'));
  });

  test('coming back to the race announces it again', () async {
    final before = games.entered;
    bloc.add(RaceHidden());
    bloc.add(RaceShown());
    await pump();
    expect(games.entered, before + 1);
    expect(races.sent.last.type, RaceMessageType.hello);
  });

  test("an old Presence answer does not undo the partner's hello", () async {
    races.presence.add(false);
    await pump();
    expect(bloc.state.partnerHere, isFalse);
    await receive(const RaceMessage(type: RaceMessageType.hello, from: 'partner'));
    races.presence.add(false);
    await pump();
    expect(bloc.state.partnerHere, isTrue);
  });
}
