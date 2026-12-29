import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/utils/presence_budget.dart';

void main() {
  final start = DateTime(2026);
  DateTime at(int ms) => start.add(Duration(milliseconds: ms));

  test('the first call goes at once', () {
    expect(PresenceBudget().waitFor(at(0)), Duration.zero);
  });

  test('calls close together are spaced out', () {
    final budget = PresenceBudget()..record(at(0));
    expect(budget.waitFor(at(100)), const Duration(milliseconds: 500));
    expect(budget.waitFor(at(600)), Duration.zero);
  });

  test('a sixth call waits until the oldest leaves the window', () {
    final budget = PresenceBudget();
    for (var i = 0; i < 5; i++) {
      budget.record(at(i * 1000));
    }
    expect(budget.waitFor(at(5000), leaving: true), const Duration(seconds: 26));
    expect(budget.waitFor(at(31000), leaving: true), Duration.zero);
    expect(budget.waitFor(at(31000)), const Duration(seconds: 1));
  });

  test('one call is kept for leaving a screen', () {
    final budget = PresenceBudget();
    for (var i = 0; i < 4; i++) {
      budget.record(at(i * 1000));
    }
    expect(budget.waitFor(at(5000)), const Duration(seconds: 26));
    expect(budget.waitFor(at(5000), leaving: true), Duration.zero);
  });

  test('never allows more than 5 calls in any 30 seconds', () {
    final budget = PresenceBudget();
    final sent = <int>[];
    for (var ms = 0; ms < 200000; ms += 100) {
      if (budget.waitFor(at(ms)) == Duration.zero) {
        budget.record(at(ms));
        sent.add(ms);
      }
    }
    for (var i = PresenceBudget.maxCalls; i < sent.length; i++) {
      expect(sent[i] - sent[i - PresenceBudget.maxCalls], greaterThan(30000));
    }
  });

  test('reset gives a new channel its full budget', () {
    final budget = PresenceBudget();
    for (var i = 0; i < 5; i++) {
      budget.record(at(i * 1000));
    }
    budget.reset();
    expect(budget.waitFor(at(5000)), Duration.zero);
  });
}
