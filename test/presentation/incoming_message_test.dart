import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/entities/chat_message.dart';
import 'package:usync/presentation/features/chat/bloc/chat_bloc.dart';
import 'package:usync/presentation/features/chat/bloc/incoming_message.dart';

ChatMessage msg(String id, String? sender, int minute) => ChatMessage(
      id: id, coupleId: 'c', senderId: sender, kind: ChatKind.text, createdAt: DateTime(2026, 1, 1, 10, minute), text: id);

ChatState state(List<ChatMessage> messages, {bool loading = false}) =>
    ChatState(loading: loading, messages: messages, userId: 'me');

void main() {
  final mine   = msg('a', 'me', 1);
  final theirs = msg('b', 'her', 2);

  test('a new message from the partner makes the sound', () {
    expect(partnerMessageArrived(state([mine]), state([mine, theirs])), isTrue);
    expect(partnerMessageArrived(state(const []), state([theirs])), isTrue);
  });

  test('your own messages never do', () {
    expect(partnerMessageArrived(state(const []), state([mine])), isFalse);
  });

  test('loading the history does not', () {
    expect(partnerMessageArrived(state(const [], loading: true), state([mine, theirs])), isFalse);
  });

  test('an older page scrolled in does not', () {
    final older = msg('old', 'her', 0);
    expect(partnerMessageArrived(state([mine, theirs]), state([older, mine, theirs])), isFalse);
  });

  test('nothing new, or a message disappearing, does not', () {
    expect(partnerMessageArrived(state([mine, theirs]), state([mine, theirs])), isFalse);
    expect(partnerMessageArrived(state([mine, theirs]), state([mine])), isFalse);
  });
}
