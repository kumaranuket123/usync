import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/secure_screen.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../domain/entities/chat_message.dart';
import '../../../shared/widgets/loading_dots.dart';
import '../../../shared/widgets/neon_back_button.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/chat_media_bloc.dart';
import 'chat_screen.dart';

/// Photos, voice notes and links of the chat in one place.
class ChatMediaScreen extends StatelessWidget {
  const ChatMediaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthBloc>().state;
    if (auth is! Authenticated) {
      return const Scaffold(backgroundColor: AppColors.bg1, body: Center(child: LoadingDots()));
    }
    final user = auth.user;
    return BlocProvider(
      key: ValueKey('${user.id}:${user.coupleId}'),
      create: (_) => GetIt.I<ChatMediaBloc>()..add(MediaOpened(coupleId: user.coupleId ?? '', userId: user.id)),
      child: const _Body(),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  @override
  void initState() {
    super.initState();
    SecureScreen.set(true); // the same protection as the chat itself
  }

  @override
  void dispose() {
    SecureScreen.set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.bg1,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    const NeonBackButton(),
                    const SizedBox(width: 14),
                    Text('Chat media', style: AppTextStyles.h2.copyWith(fontSize: 22)),
                  ],
                ),
              ),
              const TabBar(tabs: [Tab(text: 'Photos'), Tab(text: 'Audio'), Tab(text: 'Links')]),
              Expanded(
                child: BlocBuilder<ChatMediaBloc, ChatMediaState>(
                  builder: (context, state) {
                    if (state.loading) return const Center(child: LoadingDots());
                    return TabBarView(children: [_Photos(state), _Voices(state), _Links(state)]);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _when(BuildContext context, ChatMessage m, String userId) =>
    '${m.isMine(userId) ? 'You' : 'Your partner'} · ${dayLabel(m.createdAt)}, '
    '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(m.createdAt.toLocal()))}';

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text, style: AppTextStyles.bodyMuted, textAlign: TextAlign.center),
        ),
      );
}

class _Photos extends StatelessWidget {
  const _Photos(this.state);
  final ChatMediaState state;

  void _open(BuildContext context, ChatMessage photo) {
    final bloc = context.read<ChatMediaBloc>();
    if (!photo.isMine(state.userId) && !photo.isSeen) bloc.add(MediaRevealed(photo.id));
    // Swiping moves through what may be seen; a hidden photo stays hidden until it is tapped.
    final photos = [for (final p in state.photos.reversed) if (p.id == photo.id || !state.isHidden(p)) p];
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (_) => PhotoGallery(load: bloc.loadMedia, photos: photos, initial: photos.indexWhere((p) => p.id == photo.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (state.photos.isEmpty) return const _Empty('Photos and GIFs from your chat show up here.');
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 4, crossAxisSpacing: 4),
      itemCount: state.photos.length,
      itemBuilder: (context, i) {
        final photo = state.photos[i];
        return GestureDetector(
          key: ValueKey(photo.id),
          onTap: () => _open(context, photo),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: state.isHidden(photo)
                ? const ColoredBox(
                    color: AppColors.glass,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.visibility_outlined, color: AppColors.textPrimary),
                        SizedBox(height: 4),
                        Text('Tap to reveal', style: TextStyle(color: AppColors.textPrimary, fontSize: 11)),
                      ],
                    ),
                  )
                : _Thumbnail(photo),
          ),
        );
      },
    );
  }
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail(this.message);
  final ChatMessage message;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late final Future<Uint8List?> _bytes = context.read<ChatMediaBloc>().loadMedia(widget.message);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _bytes,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const ColoredBox(color: AppColors.glass);
          final bytes = snap.data;
          if (bytes == null) return const ColoredBox(color: AppColors.glass, child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted));
          return Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 300, gaplessPlayback: true);
        },
      );
}

/// One player for the whole list, so starting a voice note stops the one before.
class _Voices extends StatefulWidget {
  const _Voices(this.state);
  final ChatMediaState state;

  @override
  State<_Voices> createState() => _VoicesState();
}

class _VoicesState extends State<_Voices> with WidgetsBindingObserver {
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];
  String? _current;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _playing = s == PlayerState.playing);
    }));
  }

  /// The app is not on screen (a notification shade over it does not count).
  static bool _inBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden || state == AppLifecycleState.paused;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_inBackground(state) && _playing) _player.pause();
  }

  @override
  void didUpdateWidget(_Voices old) {
    super.didUpdateWidget(old);
    // Vanished or deleted while playing: stop it.
    if (_current != null && !widget.state.voices.any((m) => m.id == _current)) {
      _current = null;
      _player.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle(ChatMessage m) async {
    if (_current == m.id && _playing) return _player.pause();
    if (_current == m.id && _player.state == PlayerState.paused) return _player.resume();
    final bloc = context.read<ChatMediaBloc>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _current = m.id);
    final bytes = await bloc.loadMedia(m);
    if (!mounted || _current != m.id) return;
    if (bytes == null) {
      messenger.showSnackBar(appSnackBar(content: const Text('Voice note could not be loaded')));
      return;
    }
    if (_inBackground(WidgetsBinding.instance.lifecycleState)) return; // left the app while it was loading
    // Playing it is revealing it, as in the chat.
    if (!m.isMine(widget.state.userId) && !m.isSeen) bloc.add(MediaRevealed(m.id));
    try {
      await _player.stop();
      await _player.play(BytesSource(bytes, mimeType: 'audio/mp4'));
    } catch (_) {
      messenger.showSnackBar(appSnackBar(content: const Text('Voice note could not be played')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final voices = widget.state.voices;
    if (voices.isEmpty) return const _Empty('Voice notes from your chat show up here.');
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: voices.length,
      itemBuilder: (context, i) {
        final m = voices[i];
        final seconds = (m.durationMs ?? 0) ~/ 1000;
        return ListTile(
          key: ValueKey(m.id),
          leading: Icon(_current == m.id && _playing ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 36, color: AppColors.cyan),
          title: Text('${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}', style: AppTextStyles.body),
          subtitle: Text(_when(context, m, widget.state.userId), style: AppTextStyles.label),
          trailing: m.canSave
              ? IconButton(
                  tooltip: 'Save voice note',
                  icon: const Icon(Icons.download_outlined, color: AppColors.textMuted),
                  onPressed: () => saveChatMedia(context, m, () => context.read<ChatMediaBloc>().loadMedia(m)),
                )
              : null,
          onTap: () => _toggle(m),
        );
      },
    );
  }
}

class _Links extends StatelessWidget {
  const _Links(this.state);
  final ChatMediaState state;

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened) messenger.showSnackBar(appSnackBar(content: const Text('Could not open this link')));
  }

  @override
  Widget build(BuildContext context) {
    if (state.links.isEmpty) return const _Empty('Links from your chat show up here.');
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: state.links.length,
      itemBuilder: (context, i) {
        final link = state.links[i];
        return ListTile(
          leading: const Icon(Icons.link, color: AppColors.cyan),
          title: Text(link.uri.toString(), style: AppTextStyles.body, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(_when(context, link.message, state.userId), style: AppTextStyles.label),
          onTap: () => _open(context, link.uri),
        );
      },
    );
  }
}
