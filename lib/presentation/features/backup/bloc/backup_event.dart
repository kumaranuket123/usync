part of 'backup_bloc.dart';

sealed class BackupEvent {
  const BackupEvent();
}

final class BackupLooked extends BackupEvent {
  const BackupLooked(this.userId);
  final String userId;
}

final class BackupRequested extends BackupEvent {
  const BackupRequested({required this.userId, required this.coupleId, this.replace = false});
  final String userId, coupleId;
  /// The person confirmed overwriting a backup this phone has not restored.
  final bool replace;
}

final class BackupRestoreRequested extends BackupEvent {
  const BackupRestoreRequested({required this.userId, required this.coupleId});
  final String userId, coupleId;
}

final class BackupDeleteRequested extends BackupEvent {
  const BackupDeleteRequested(this.userId);
  final String userId;
}

final class BackupFrequencyChanged extends BackupEvent {
  const BackupFrequencyChanged(this.frequency);
  final BackupFrequency frequency;
}

final class BackupMediaToggled extends BackupEvent {
  const BackupMediaToggled(this.include);
  final bool include;
}

final class BackupMobileDataToggled extends BackupEvent {
  const BackupMobileDataToggled(this.allowed);
  final bool allowed;
}
