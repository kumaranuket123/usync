import '../../../../domain/entities/chat_message.dart';
import 'chat_bloc.dart';

/// Did a message from the partner just arrive? True only for a message that is new and the newest one in
/// the chat: not the first load of the history, not an older page scrolled in, and not your own sends.
bool partnerMessageArrived(ChatState before, ChatState after) {
  if (before.loading || after.loading) return false;
  final known = {for (final m in before.messages) m.id};
  final newest = before.messages.isEmpty
      ? null
      : before.messages.map((m) => m.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
  return after.messages.any((ChatMessage m) =>
      m.senderId != null &&
      m.senderId != after.userId &&
      !known.contains(m.id) &&
      (newest == null || m.createdAt.isAfter(newest)));
}
