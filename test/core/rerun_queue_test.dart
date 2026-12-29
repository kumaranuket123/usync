import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/utils/rerun_queue.dart';

void main() {
  test('requests made during a pass share one more pass, which keeps the refresh', () async {
    final passes = <bool>[];
    final gates = <Completer<void>>[];
    final queue = RerunQueue((refresh) {
      passes.add(refresh);
      final gate = Completer<void>();
      gates.add(gate);
      return gate.future;
    });

    final first = queue.run();
    await pumpEventQueue();
    queue.run(refresh: true);
    queue.run();
    expect(passes, [false]);

    gates[0].complete();
    await pumpEventQueue();
    expect(passes, [false, true]);

    gates[1].complete();
    await first;
    expect(passes, hasLength(2));
  });

  test('a hung or failing pass does not block the next one', () async {
    var passes = 0;
    final queue = RerunQueue((_) {
      passes++;
      if (passes == 1) return Completer<void>().future;
      return Future.error(Exception('offline'));
    }, timeout: const Duration(milliseconds: 20));

    await queue.run();
    await queue.run();
    await queue.run();
    expect(passes, 3);
  });
}
