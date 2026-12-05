part of 'cycle_bloc.dart';

sealed class CycleEvent { const CycleEvent(); }

final class CycleOpened extends CycleEvent {
  const CycleOpened({required this.coupleId, required this.userId});
  final String coupleId, userId;
}

final class CycleSnapshotChanged extends CycleEvent {
  const CycleSnapshotChanged(this.snapshot);
  final CycleSnapshot snapshot;
}

/// "I'll track my cycle" (the user becomes the tracker) or, with [on] false, switch tracking off.
final class CycleTrackingSet extends CycleEvent {
  const CycleTrackingSet({required this.on});
  final bool on;
}

/// The tracker lets their partner add entries for them ([on]), or stops that.
final class CyclePartnerLoggingSet extends CycleEvent {
  const CyclePartnerLoggingSet({required this.on});
  final bool on;
}

final class CycleLogAdded extends CycleEvent {
  const CycleLogAdded(this.type, this.date, {this.flow, this.symptoms = const [], this.note});
  final CycleLogType type;
  final DateTime date;
  final int? flow;
  final List<String> symptoms;
  final String? note;
}

final class CycleLogDeleted extends CycleEvent {
  const CycleLogDeleted(this.id);
  final String id;
}

/// The one-off message was shown.
final class CycleNoticeShown extends CycleEvent {
  const CycleNoticeShown();
}
