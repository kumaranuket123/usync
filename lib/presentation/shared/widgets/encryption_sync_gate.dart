import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';

import '../../../core/services/chat_inbox_sync.dart';
import '../../../data/repositories/legacy_content_sealer.dart';
import '../../../domain/repositories/i_auth_repository.dart';
import '../../../domain/repositories/i_backup_repository.dart';
import '../../../domain/repositories/i_chat_repository.dart';
import '../../../domain/repositories/i_encryption_repository.dart';
import '../../../domain/repositories/i_notification_repository.dart';

/// Keeps this phone's encryption keys in step with the server while the main screens are open:
/// once when they open and again each time the app comes back to the foreground. It shows nothing.
class EncryptionSyncGate extends StatefulWidget {
  const EncryptionSyncGate({super.key, required this.child});
  final Widget child;

  @override
  State<EncryptionSyncGate> createState() => _EncryptionSyncGateState();
}

class _EncryptionSyncGateState extends State<EncryptionSyncGate> with WidgetsBindingObserver {
  DateTime _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Every time the app comes back, before (and regardless of) the key sync below: messages that arrived
    // while it slept are fetched at once instead of waiting for a dead connection to notice.
    unawaited(ChatInboxSync.pullNow(refreshStream: true));
    if (DateTime.now().difference(_lastSync) > const Duration(seconds: 20)) _sync();
  }

  Future<void> _sync() async {
    _lastSync = DateTime.now();
    if (!GetIt.I.isRegistered<IEncryptionRepository>()) return;
    await GetIt.I<IEncryptionRepository>().sync(); // never throws; the result is read where it is shown
    // With the keys in step, chat messages that could not be opened are tried again, and a collecting
    // stream that ended while the app was away is restarted.
    if (GetIt.I.isRegistered<IChatRepository>()) await GetIt.I<IChatRepository>().recheckInbox().catchError((_) {});
    // With the keys in step, notifications waiting on the server are saved on this phone.
    if (GetIt.I.isRegistered<INotificationRepository>()) await GetIt.I<INotificationRepository>().collect(); // never throws
    // With the keys in step, content written before encryption is sealed (only this person's own rows).
    if (GetIt.I.isRegistered<LegacyContentSealer>()) await GetIt.I<LegacyContentSealer>().runIfDue(); // never throws
    await _backUpIfDue();
  }

  Future<void> _backUpIfDue() async {
    if (!GetIt.I.isRegistered<IBackupRepository>() || !GetIt.I.isRegistered<IAuthRepository>()) return;
    final user = await GetIt.I<IAuthRepository>().getCurrentUser().catchError((_) => null);
    final coupleId = user?.coupleId;
    if (user == null || coupleId == null) return;
    await GetIt.I<IBackupRepository>().runIfDue(userId: user.id, coupleId: coupleId); // never throws
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
