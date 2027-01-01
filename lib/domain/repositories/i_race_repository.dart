import '../games/delivery_race.dart';

abstract interface class IRaceRepository {
  /// Sends [message] to the partner; they get it at once if they are in the game. Nothing is stored.
  Future<void> send({required String coupleId, required RaceMessage message});

  /// What the partner sends. Malformed messages are skipped.
  Stream<RaceMessage> watch(String coupleId);

  /// Whether the partner has the race screen open. Emits the current answer first, then changes.
  Stream<bool> watchPartnerHere({required String coupleId, required String userId});
}
