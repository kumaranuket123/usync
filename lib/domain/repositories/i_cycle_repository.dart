import '../entities/cycle.dart';

abstract interface class ICycleRepository {
  /// Logs an entry for [date] (a calendar day). Returns true when it reached the server, false when it
  /// was saved on the device to be sent once there is a connection. Only the couple's tracker may log,
  /// or their partner while the tracker allows it ([trackerId] is who tracks: when [userId] is someone
  /// else, the tracker is told about a period start or end).
  Future<bool> addLog(
    String coupleId,
    String userId,
    CycleLogType type,
    DateTime date, {
    String? trackerId,
    int? flow,
    List<String> symptoms,
    String? note,
  });

  /// Takes back an entry: the tracker can remove any, the partner only their own (entries are never edited).
  Future<void> deleteLog(String logId);

  /// The couple's cycle entries, newest first. Emits the copy saved on the device straight away, then
  /// live updates. Entries this phone cannot open yet (no couple key) are left out.
  Stream<List<CycleLog>> watchLogs(String coupleId);
}
