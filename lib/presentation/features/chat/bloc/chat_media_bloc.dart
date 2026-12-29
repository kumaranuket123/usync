import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/chat_content.dart';
import '../../../../domain/entities/chat_message.dart';
import '../../../../domain/repositories/i_chat_repository.dart';

// ── Events ──────────────────────────────────────────────────────────────────

abstract class ChatMediaEvent {}

class MediaOpened extends ChatMediaEvent {
  MediaOpened({required this.coupleId, required this.userId});
  final String coupleId, userId;
}

/// The user looked at a partner's hidden photo or played their voice note: its timer starts.
class MediaRevealed extends ChatMediaEvent {
  MediaRevealed(this.id);
  final String id;
}

class _HistoryChanged extends ChatMediaEvent {
  _HistoryChanged(this.messages);
  final List<ChatMessage> messages;
}

class _Tick extends ChatMediaEvent {}

// ── State ───────────────────────────────────────────────────────────────────

/// One link of one message.
class ChatLink extends Equatable {
  const ChatLink({required this.uri, required this.message});
  final Uri uri;
  final ChatMessage message;

  @override
  List<Object?> get props => [uri, message];
}

class ChatMediaState extends Equatable {
  const ChatMediaState({this.loading = true, this.userId = '', this.photos = const [], this.voices = const [], this.links = const []});

  final bool loading;
  final String userId;
  /// Newest first, all three.
  final List<ChatMessage> photos;
  final List<ChatMessage> voices;
  final List<ChatLink> links;

  /// A partner's photo with a vanish timer that has not been looked at stays hidden, as in the chat.
  bool isHidden(ChatMessage m) => !m.isMine(userId) && !m.isSeen && m.ttlSeconds > 0;

  @override
  List<Object?> get props => [loading, userId, photos, voices, links];
}

// ── Bloc ────────────────────────────────────────────────────────────────────

/// The photos, voice notes and links of the chat history on this phone.
class ChatMediaBloc extends Bloc<ChatMediaEvent, ChatMediaState> {
  ChatMediaBloc({required this.chatRepository, DateTime Function()? clock, this.tickEvery = const Duration(seconds: 1)})
      : _clock = clock ?? DateTime.now,
        super(const ChatMediaState()) {
    on<MediaOpened>(_onOpened);
    on<MediaRevealed>(_onRevealed);
    on<_HistoryChanged>((e, emit) {
      _all = e.messages;
      _show(emit);
    });
    on<_Tick>((_, emit) {
      if (state.loading) return;
      final now = _clock();
      if (!_all.any((m) => m.isExpired(now))) return;
      _all = [for (final m in _all) if (!m.isExpired(now)) m];
      chatRepository.purgeExpired().catchError((_) {});
      _show(emit);
    });
  }

  final IChatRepository chatRepository;
  final Duration tickEvery;
  final DateTime Function() _clock;

  String _userId = '';
  List<ChatMessage> _all = const [];
  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _timer;

  Future<void> _onOpened(MediaOpened e, Emitter<ChatMediaState> emit) async {
    if (e.coupleId.isEmpty || e.userId.isEmpty) return;
    _userId = e.userId;
    try {
      await chatRepository.startInbox(coupleId: e.coupleId, userId: e.userId);
      unawaited(chatRepository.collectNow());
      await chatRepository.purgeExpired();
    } catch (_) {}
    await _sub?.cancel();
    _sub = chatRepository.watchHistory().listen((m) { if (!isClosed) add(_HistoryChanged(m)); }, onError: (_) {});
    _timer?.cancel();
    _timer = Timer.periodic(tickEvery, (_) { if (!isClosed) add(_Tick()); });
  }

  void _show(Emitter<ChatMediaState> emit) {
    final now = _clock();
    final photos = <ChatMessage>[], voices = <ChatMessage>[];
    final links = <ChatLink>[];
    for (final m in _all.reversed) {
      if (m.locked || m.isExpired(now)) continue;
      switch (m.kind) {
        case ChatKind.image:
          photos.add(m);
        case ChatKind.voice:
          voices.add(m);
        case ChatKind.text:
          // A partner's vanishing text is listed once it has been read in the chat, so reading its link here
          // cannot get round the timer.
          if (!m.isMine(_userId) && !m.isSeen && m.ttlSeconds > 0) continue;
          for (final link in findLinks(m.text ?? '')) {
            links.add(ChatLink(uri: link.uri, message: m));
          }
      }
    }
    emit(ChatMediaState(loading: false, userId: _userId, photos: photos, voices: voices, links: links));
  }

  void _onRevealed(MediaRevealed e, Emitter<ChatMediaState> emit) {
    chatRepository.markSeen([e.id]).catchError((_) {});
  }

  /// The decrypted photo or voice note of [message] (kept in memory only), or null.
  Future<Uint8List?> loadMedia(ChatMessage message) => chatRepository.loadMedia(message);

  @override
  Future<void> close() async {
    _timer?.cancel();
    await _sub?.cancel();
    return super.close();
  }
}
