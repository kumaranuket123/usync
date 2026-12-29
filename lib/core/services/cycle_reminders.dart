import '../../domain/cycle_snapshot.dart';
import 'reminder_service.dart';

/// Works out which cycle reminders this phone should schedule. Pure, so it is tested without the plugin.
/// All of it is computed on the phone from the opened logs: the server never sees a phase or a date.
///
/// Ids start at [ReminderService.cycleIdBase], a tracker and a supporter never share a phone, so one
/// numbering is enough.
class CycleReminders {
  const CycleReminders._();

  /// Reminders go off at this hour, local time.
  static const hour = 9;
  /// Days after the expected start the tracker is nudged to log (while nothing is logged).
  static const forgotDays = 3;

  static List<Reminder> plan(CycleSnapshot s, DateTime now) {
    final summary = s.summary;
    final next = summary?.nextStart;
    if (s.role == CycleRole.none || summary == null || next == null || summary.lastStart == null) return const [];

    final due = <({DateTime when, String title, String body})>[];
    DateTime at(DateTime day, int offset) => DateTime(day.year, day.month, day.day + offset, hour);

    switch (s.role) {
      case CycleRole.tracker:
        due.add((when: at(next, -2), title: 'Your period may start soon 🌸', body: 'Tap to log it when it begins.'));
        for (var k = 1; k <= forgotDays; k++) {
          due.add((
            when:  at(next, k),
            title: 'Did your period start? 🌸',
            body:  k == 1
                ? 'It was expected yesterday. Tap to log it, or ignore this if it is late.'
                : 'Still nothing logged. Tap to log it when it starts.',
          ));
        }
      case CycleRole.supporter:
        due.add((
          when:  at(next, -3),
          title: 'A gentle week may be coming 🌙',
          body:  'Moods can be up and down before a period. Be extra patient and kind.',
        ));
        due.add((
          when:  at(next, -2),
          title: 'Your partner\'s period may start soon 🌸',
          body:  'A little comfort planned ahead goes a long way: a snack, a hug, a quiet evening.',
        ));
        due.add((
          when:  at(summary.lastStart!, 1),
          title: 'Day 2 can be the toughest 💗',
          body:  'A warm drink, their favourite snack, or just being there could mean a lot today.',
        ));
      case CycleRole.none:
        break;
    }
    due.removeWhere((d) => !d.when.isAfter(now));
    due.sort((a, b) => a.when.compareTo(b.when));
    return [
      for (var i = 0; i < due.length; i++)
        Reminder(id: ReminderService.cycleIdBase + i, title: due[i].title, body: due[i].body, when: due[i].when),
    ];
  }
}
