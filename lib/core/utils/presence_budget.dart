/// Paces Presence calls (track / untrack). The server allows each client 5 of
/// them per 30 seconds and closes the channel on the next one.
class PresenceBudget {
  static const maxCalls = 5;
  /// A second longer than the server's window, so network delay cannot bunch
  /// two of our windows into one of the server's.
  static const window = Duration(seconds: 31);
  /// Lets a quick "leave one screen, enter the next" go out as one call.
  static const minGap = Duration(milliseconds: 600);

  final _calls = <DateTime>[];

  /// How long to wait before the next call; zero when it may go now. One call of the window is kept for
  /// [leaving] a screen: announcing a screen waits sooner, so taking it back is never held up (a partner who
  /// thinks we are still in the chat would get no push).
  Duration waitFor(DateTime now, {bool leaving = false}) {
    _calls.removeWhere((at) => now.difference(at) >= window);
    if (_calls.isEmpty) return Duration.zero;
    final gap  = minGap - now.difference(_calls.last);
    final limit = leaving ? maxCalls : maxCalls - 1;
    // The wait ends when enough of the oldest calls have left the window.
    final full = _calls.length < limit ? Duration.zero : window - now.difference(_calls[_calls.length - limit]);
    final wait = gap > full ? gap : full;
    return wait > Duration.zero ? wait : Duration.zero;
  }

  void record(DateTime now) => _calls.add(now);

  /// A newly joined channel starts with a full budget.
  void reset() => _calls.clear();
}
