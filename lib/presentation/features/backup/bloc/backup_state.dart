part of 'backup_bloc.dart';

class BackupState extends Equatable {
  const BackupState({required this.settings, this.busy, this.found, this.looked = false, this.replace, this.shrinks = false, this.notice, this.notices = 0});

  final BackupSettings settings;
  /// What is being done right now, or null.
  final String? busy;
  final BackupInfo? found;
  /// Whether Drive has been asked, so "no backup" can be told apart from "not checked".
  final bool looked;
  /// Set when backing up would overwrite this backup and the person has to confirm.
  final BackupInfo? replace;
  /// Why: true when the new backup is much smaller than [replace].
  final bool shrinks;
  final String? notice;
  /// Counts notices, so the same sentence twice is shown twice.
  final int notices;

  BackupState copyWith({
    BackupSettings? settings,
    String? busy,
    bool clearBusy = false,
    BackupInfo? found,
    bool clearFound = false,
    bool? looked,
    BackupInfo? replace,
    bool clearReplace = false,
    bool? shrinks,
    String? notice,
  }) =>
      BackupState(
        settings: settings ?? this.settings,
        busy: clearBusy ? null : busy ?? this.busy,
        found: clearFound ? null : found ?? this.found,
        looked: looked ?? this.looked,
        replace: clearReplace ? null : replace ?? this.replace,
        shrinks: shrinks ?? this.shrinks,
        notice: notice ?? this.notice,
        notices: notice == null ? notices : notices + 1,
      );

  @override
  List<Object?> get props => [
        settings.frequency, settings.includeMedia, settings.mobileData, settings.lastBackupAt, settings.paused, shrinks,
        busy, found, looked, replace, notices,
      ];
}
