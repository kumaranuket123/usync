import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../domain/repositories/i_auth_repository.dart';
import '../../domain/repositories/i_chat_repository.dart';
import '../utils/rerun_queue.dart';

/// Gets the chat messages the server holds for this phone, right now. A message is only collected when the
/// phone asks for it (the server is a mailbox), and the live connection that normally brings it can be
/// asleep or dead after the app was in the background. So whenever something says "a message may be
/// waiting" (a chat notification arrives or is tapped, the app comes back, the chat opens) this asks the
/// server directly instead of waiting for that connection to notice.
abstract final class ChatInboxSync {
  static final _queue = RerunQueue(_pull);

  /// [refreshStream] also replaces the live connection with a fresh one: right for the app coming back or a
  /// tapped notification, not needed for every push that arrives while the app is open.
  /// A call made while a pull is running is followed by one more pull. Never throws.
  static Future<void> pullNow({bool refreshStream = false}) => _queue.run(refresh: refreshStream);

  static Future<void> _pull(bool refreshStream) async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;
      if (!GetIt.I.isRegistered<IChatRepository>()) return;
      final user = await GetIt.I<IAuthRepository>().getCurrentUser();
      final coupleId = user?.coupleId;
      if (user == null || coupleId == null) return;
      final chat = GetIt.I<IChatRepository>();
      await chat.startInbox(coupleId: coupleId, userId: user.id); // a no-op when it is already started
      if (refreshStream) await chat.recheckInbox();
      await chat.collectNow();
    } catch (_) {
      // Best effort: the live connection and the retry timers still bring the messages.
    }
  }
}
