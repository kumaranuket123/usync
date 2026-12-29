/// Runs [task] one pass at a time. A request made while a pass is running is not lost: one more pass follows
/// it (however many requests arrived), with `refresh` set if any of them asked for it.
class RerunQueue {
  RerunQueue(this.task, {this.timeout = const Duration(seconds: 30)});

  final Future<void> Function(bool refresh) task;

  /// A pass that takes longer is given up on, so one hung request cannot block every later one.
  final Duration timeout;

  Future<void>? _running;
  bool _wanted = false;
  bool _refresh = false;

  /// Completes when the pass asked for here is over. Never throws.
  Future<void> run({bool refresh = false}) {
    _wanted = true;
    _refresh = _refresh || refresh;
    return _running ??= _loop();
  }

  Future<void> _loop() async {
    // Lets `run` store this future first, so clearing it below cannot happen before it is set.
    await null;
    while (_wanted) {
      final refresh = _refresh;
      _wanted = _refresh = false;
      try {
        await task(refresh).timeout(timeout);
      } catch (_) {
        // Best effort: the next request tries again.
      }
    }
    _running = null; // no await between the last check and this, so no request can slip in between
  }
}
