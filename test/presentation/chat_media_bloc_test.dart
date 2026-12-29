import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/entities/chat_message.dart';
import 'package:usync/domain/repositories/i_chat_repository.dart';
import 'package:usync/presentation/features/chat/bloc/chat_media_bloc.dart';

class _FakeChat implements IChatRepository {
  final history = StreamController<List<ChatMessage>>.broadcast();
  final seen = <String>[];

  @override
  Future<void> startInbox({required String coupleId, required String userId}) async {}
  @override
  Future<void> collectNow() async {}
  @override
  Future<void> purgeExpired() async {}
  @override
  Stream<List<ChatMessage>> watchHistory() => history.stream;
  @override
  Future<void> markSeen(List<String> ids) async => seen.addAll(ids);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  var now = DateTime(2026, 12, 29, 12);

  ChatMessage m(String id, ChatKind kind, {String from = 'them', String? text, int ttl = 0, DateTime? expiresAt, bool locked = false}) =>
      ChatMessage(
        id: id, coupleId: 'c1', senderId: from, kind: kind, createdAt: now, text: text,
        ttlSeconds: ttl, expiresAt: expiresAt, locked: locked,
      );

  test('sorts the history into photos, audio and links, newest first', () async {
    final repo = _FakeChat();
    final bloc = ChatMediaBloc(chatRepository: repo, clock: () => now)..add(MediaOpened(coupleId: 'c1', userId: 'me'));
    await pumpEventQueue();
    repo.history.add([
      m('p1', ChatKind.image),
      m('t1', ChatKind.text, text: 'look https://a.com/x and www.b.org'),
      m('v1', ChatKind.voice),
      m('p2', ChatKind.image, ttl: 60),
      m('gone', ChatKind.image, expiresAt: now),
      m('locked', ChatKind.voice, locked: true),
      m('hidden', ChatKind.text, text: 'https://secret.com', ttl: 60),
      m('mine', ChatKind.text, from: 'me', text: 'https://mine.com', ttl: 60),
    ]);
    await pumpEventQueue();

    expect([for (final p in bloc.state.photos) p.id], ['p2', 'p1']);
    expect([for (final v in bloc.state.voices) v.id], ['v1']);
    expect([for (final l in bloc.state.links) l.uri.host], ['mine.com', 'a.com', 'www.b.org']);
    expect(bloc.state.isHidden(bloc.state.photos.first), isTrue);
    expect(bloc.state.isHidden(bloc.state.photos.last), isFalse);

    bloc.add(MediaRevealed('p2'));
    await pumpEventQueue();
    expect(repo.seen, ['p2']);
    await bloc.close();
  });
}
