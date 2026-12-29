/// Chat backup to the user's own Google Drive, WhatsApp style. The chat history lives only on the phone,
/// so this is what brings it back on a new or reinstalled phone. Everything is sealed with the couple key
/// before it leaves: neither Google nor we can read it. Messages with a vanish timer are never backed up.
library;

/// How often a backup runs by itself (when the app is opened).
enum BackupFrequency {
  off('Only when I tap'),
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly');

  const BackupFrequency(this.label);
  final String label;

  Duration? get every => switch (this) {
        off     => null,
        daily   => const Duration(days: 1),
        weekly  => const Duration(days: 7),
        monthly => const Duration(days: 30),
      };
}

class BackupSettings {
  const BackupSettings({required this.frequency, required this.includeMedia, required this.mobileData, this.lastBackupAt, this.paused = false});
  final BackupFrequency frequency;
  final bool includeMedia;
  /// Whether an automatic backup may use mobile data.
  final bool mobileData;
  /// The last backup this install made or restored.
  final DateTime? lastBackupAt;
  /// The automatic backup held back because it would have replaced a backup: the person has to decide.
  final bool paused;
}

/// The backup found in the user's Drive.
class BackupInfo {
  const BackupInfo({required this.createdAt, required this.messages, required this.bytes, required this.includesMedia});
  final DateTime createdAt;
  final int messages;
  final int bytes;
  final bool includesMedia;
}

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Writing now would lose what is in Drive: this phone never made or restored that backup, or ([shrinks])
/// it holds less than half as many messages.
class BackupWouldReplace extends BackupException {
  const BackupWouldReplace(this.existing, {this.shrinks = false}) : super('This would replace the backup in Google Drive.');
  final BackupInfo existing;
  final bool shrinks;
}

class RestoreResult {
  const RestoreResult({required this.added, this.mediaFailed = 0});
  final int added;
  /// Photos and voice notes that could not be fetched; restoring again retries them.
  final int mediaFailed;
}

typedef BackupProgress = void Function(int done, int total);

abstract interface class IBackupRepository {
  BackupSettings get settings;
  Future<void> setFrequency(BackupFrequency frequency);
  Future<void> setIncludeMedia(bool include);
  Future<void> setMobileData(bool allowed);

  /// The backup in Drive, or null. May show Google's permission screen.
  Future<BackupInfo?> find({required String userId});

  /// Backs the chat up now. Throws [BackupWouldReplace] unless [replace] is true, and [BackupException]
  /// with a message for the person.
  Future<BackupInfo> backUp({required String userId, required String coupleId, bool replace = false, BackupProgress? onProgress});

  /// Adds the backed-up messages (and missing photos and voice notes) that are not on this phone.
  Future<RestoreResult> restore({required String userId, required String coupleId, BackupProgress? onProgress});

  /// Removes this account's backup from Drive.
  Future<void> delete({required String userId});

  /// The automatic backup, if one is due. Never shows anything and never throws.
  Future<void> runIfDue({required String userId, required String coupleId});
}
