import '../../domain/games/delivery_race.dart';
import '../../domain/repositories/i_race_repository.dart';
import '../datasources/remote/couple_channel_source.dart';

class RaceRepository implements IRaceRepository {
  RaceRepository({required this.channelSource});

  final CoupleChannelSource channelSource;

  /// The screen name announced on Presence (see `GameRepository.enterGame`).
  static const screen = 'game_race';

  @override
  Future<void> send({required String coupleId, required RaceMessage message}) =>
      channelSource.open(coupleId).send(CoupleChannel.race, message.toJson());

  @override
  Stream<RaceMessage> watch(String coupleId) => channelSource
      .open(coupleId)
      .on(CoupleChannel.race)
      .map(RaceMessage.fromJson)
      .where((m) => m != null)
      .cast<RaceMessage>();

  @override
  Stream<bool> watchPartnerHere({required String coupleId, required String userId}) async* {
    final channel = channelSource.open(coupleId);
    bool here() => channel.presenceScreens.entries.any((e) => e.key != userId && e.value == screen);
    yield here();
    yield* channel.onlineUsers.stream.map((_) => here());
  }
}
