# Feature: Chat backup

WhatsApp-style backup of the private chat to the user's own Google Drive. The chat lives only on the phones (see [chat.md](chat.md)), so this is what brings it back on a new or reinstalled phone. Everything else the couple shares is already stored (sealed) on the server.

## Screen: Chat backup (`/backup`)
Opened from Settings → Storage, or "Restore your chat backup" on an empty chat.
- **Back up now**, **Restore from Google Drive**, **Check Google Drive** (shows date, message count, size), **Delete backup**.
- **Automatic**: Only when I tap (default) / Daily / Weekly / Monthly. There is no background job: it runs when the app opens or returns (`EncryptionSyncGate`) and a backup is due. Wi-Fi only unless mobile data is switched on.
- **Include photos and voice notes** (on by default).

## Storage
Drive's hidden app-data folder (scope `drive.appdata`: the app sees nothing else in Drive).
- `chat-<userId>.enc`: all messages as JSON, sealed with the couple key (`ContentCipher.sealBytes`, table `chat_backup`, row = user id). Plain file properties: message count and whether media is included. Google can also see the file names (user id, message ids, key id), sizes and times.
- `media-<userId>-<key id>-<messageId>.enc`: one sealed file per photo / voice note, uploaded once. The key id (short hash of the couple key) makes a changed key upload them again. Files no longer referenced are removed by the next backup.

## Rules
- Messages with a vanish timer and messages not sent yet are left out.
- A deleted message leaves the backup at the next backup, not before (Drive may also keep earlier revisions of a replaced file for a time).
- A reply keeps its quote only when the quoted message is in the backup too, so a vanishing (or deleted) message's text never gets in through a reply.
- **Never overwrite by accident**: if Drive holds a backup this install has not made or restored, a manual backup asks first and the automatic one skips. The same happens when the chat holds less than half as many messages as the backup. A skipped automatic backup shows as paused on the screen. An empty chat is never backed up, and a backup or restore stops if the chat on the phone changes hands meanwhile.
- **Restore** adds only messages this phone does not have (deletions are remembered for 15 days; "Clear chat", sign-out or a reinstall forgets them, so restoring can bring deleted messages back); partner messages come back as read. It needs the couple key (recovery phrase or partner approval) and the same connection: a backup from another couple is refused.
- A photo or voice note that cannot be fetched is skipped and reported; restoring again retries it.
- Sign-out keeps the Drive backup and resets the backup settings on the phone. Account deletion removes it if Drive access is still granted. Disconnecting leaves the file in Drive, where it can no longer be opened once the couple key is gone.

## Setup (Google Cloud, same project as sign-in)
Enable the **Google Drive API** and add the scope `https://www.googleapis.com/auth/drive.appdata` to the OAuth consent screen. Without this, connecting Drive fails.

## Code
- `lib/domain/repositories/i_backup_repository.dart`, `lib/data/repositories/backup_repository.dart`, `lib/data/datasources/remote/drive_backup_source.dart`
- `lib/presentation/features/backup/` (`BackupBloc`, `BackupScreen`)
- Test: `test/data/backup_repository_test.dart`
