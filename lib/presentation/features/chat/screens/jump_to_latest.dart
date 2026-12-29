import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../domain/entities/chat_message.dart';

/// The round down arrow over the chat once you have scrolled up, with a count of the partner's messages
/// that arrived meanwhile. A tap goes back to the newest message. Your own send goes there by itself.
///
/// [scroll] belongs to a reversed list: offset 0 is the newest message.
class JumpToLatest extends StatefulWidget {
  const JumpToLatest({super.key, required this.scroll, required this.messages, required this.userId});
  final ScrollController   scroll;
  final List<ChatMessage>  messages;
  final String             userId;

  /// How far up counts as "scrolled away".
  static const awayAfter = 300.0;

  @override
  State<JumpToLatest> createState() => _JumpToLatestState();
}

class _JumpToLatestState extends State<JumpToLatest> {
  bool _away = false;
  final _unseen = <String>{};

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(JumpToLatest old) {
    super.didUpdateWidget(old);
    // The first load of the history is not "new messages".
    if (old.messages.isNotEmpty) {
      final known = {for (final m in old.messages) m.id};
      final newest = old.messages.map((m) => m.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
      // Newer than everything before: an older page scrolled in does not count.
      final arrived = widget.messages.where((m) => !known.contains(m.id) && m.createdAt.isAfter(newest));
      // Your own send is timed by this phone, which may be behind the server: a waiting message counts when
      // it is merely newer than the oldest one shown (an older page is older than that).
      final oldest = old.messages.map((m) => m.createdAt).reduce((a, b) => a.isBefore(b) ? a : b);
      final sent = widget.messages.any((m) =>
          !known.contains(m.id) && m.isMine(widget.userId) && m.createdAt.isAfter(m.pending ? oldest : newest));
      if (sent) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _toLatest());
      } else if (_away) {
        _unseen.addAll(arrived.map((m) => m.id));
      }
    }
    // Deleted or vanished before being looked at: no longer waiting below.
    final present = {for (final m in widget.messages) m.id};
    _unseen.retainAll(present);
    // The list can get shorter without any scrolling (messages deleted, chat cleared).
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!mounted) return;
    final away = widget.scroll.hasClients && widget.scroll.position.pixels > JumpToLatest.awayAfter;
    if (away == _away) return;
    setState(() {
      _away = away;
      if (!away) _unseen.clear();
    });
  }

  Future<void> _toLatest() async {
    if (!mounted || !widget.scroll.hasClients) return;
    // From far up, skip most of the way: animating through all of it would build every message passed.
    final near = widget.scroll.position.viewportDimension * 2;
    if (widget.scroll.position.pixels > near) widget.scroll.jumpTo(near);
    await widget.scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    if (!_away) return const SizedBox.shrink();
    final count = _unseen.length;
    return Semantics(
      button: true,
      label: count == 0 ? 'Go to the latest message' : 'Go to the latest message, $count new',
      child: GestureDetector(
        onTap: _toLatest,
        child: Badge(
          isLabelVisible: count > 0,
          label: ExcludeSemantics(child: Text(count > 99 ? '99+' : '$count')),
          backgroundColor: AppColors.pink,
          textColor: Colors.white,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.bg2,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: const Icon(Icons.keyboard_arrow_down, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}
