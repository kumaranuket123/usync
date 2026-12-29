# Feature: Cycle

One partner (the **tracker**) logs their period; the other (the **supporter**) sees the current phase, gets gentle nudges about how to help, and can let the app take on a soft colour that follows the cycle. The tracker is reminded if they forget to log.

It is health data, so it is end-to-end encrypted from day one and every calculation runs on the phones. Phases are estimates from what is logged, not medical advice, and the copy never states how a person feels as a fact ("may", never "is").

---

## Roles

Nobody tracks until someone opts in. Home -> **Cycle** pill opens the screen:

- **Nobody tracks yet**: an intro and **"I'll track my cycle"**. Tracking is opt-in: a partner can only make *themselves* the tracker, never the other one (the RPC refuses it), so nobody can be signed up for health tracking by their partner. The other partner sees the same intro and is told to ask their partner to start it.
- **Tracker**: today's phase card (phase, day of the cycle, days to the next period, marked as an estimate until two cycles are logged), **Period started today** / **Period ended today**, symptom chips for today (cramps, headache, tired, bloated, mood swings, cravings, low mood; tap again to remove), a month calendar (tap any past day to log a start or end there), the recent entries (each removable), the tint switch, and **Stop tracking**.
- **Supporter**: the same phase card with a supportive headline, ideas for today (`CycleTips`), any symptoms the tracker noted today, a read-only calendar and the tint switch. If the tracker has allowed it (see below) the supporter also gets the logging controls, headed "Log for your partner".

### Logging on the tracker's behalf

A tracker who forgets can let their partner add entries. It is **opt-in and off by default**: the tracker turns on **"Let my partner log for me"** on their own Cycle screen and can turn it off at any time. Only the tracker can change it (`set_cycle_partner_logging`).

- While it is on, the partner can log **period start/end and symptoms** (including mood swings and low mood) from their own Cycle screen: the same buttons, symptom chips and tap-a-day calendar. Nothing else changes: the regular **Mood** feature stays personal, so nobody can post a mood as the other person.
- The server accepts such an entry only while the switch is on, and always records the real author (`user_id` = the person who wrote it).
- **Transparency:** when the partner logs a period **start or end**, the tracker gets a push (type `cycle`, "<name> shared an update 🌸", with the sealed detail "<name> logged a period start for you 💗"). Symptoms notify nobody. The history marks those entries "added by your partner" (tracker's view) or "added by you" (partner's view).
- Removing: the tracker can remove any entry; the partner only the ones they added. Turning the switch off does **not** delete what the partner already added (it is the tracker's cycle data, and they can remove any of it).
- Reminders follow the data: once the partner logs the start, the tracker's "Did your period start?" stops, because both phones plan from the same entries.
- The switch resets to off whenever the arrangement changes: a different tracker, tracking switched off, disconnect, account deletion.

**Stop tracking** (either partner can switch it off) deletes all the cycle entries for both of them. Changing who tracks also clears them, so a new arrangement never inherits someone else's history. Disconnecting or deleting an account removes the cycle data with everything else.

## How the phase is worked out

All in `domain/` as pure functions, unit-tested:

- `CycleCalculator.summarize`: average cycle length and period length over the last six cycles (gaps outside 18-50 days are ignored as a missed log; defaults 28 and 5 until two cycles are logged), the last start and the predicted next start.
- `CycleCalculator.phaseOn`: menstrual (the period), follicular, ovulation (about 14 days before the next start, a four-day window) and luteal. After the predicted date the cycle rolls forward, so the screen keeps showing a prediction.
- `CycleSnapshot.build`: combines the couple's tracker setting, the viewer's id and the opened entries into a role, summary, phase and days to the next start. Only the **current tracker's** entries count.
- `watchCycleSnapshot`: the live stream of the snapshot (couple tracker + entries). The Cycle screen (`CycleBloc`) and the background `CycleSync` both use it, so they always agree.

## Theme tint

The app can take on the phase colour (period: rose, follicular: green, ovulation: amber, luteal: violet). `ThemeBloc` keeps the user's chosen theme and layers `tintForPhase` over it: only the primary accent, its soft shade, the primary gradient and the glows change; backgrounds, text and the secondary colour stay as chosen.

- Default: **on for the supporter, off for the tracker**. The switch on the Cycle screen overrides it (stored on the phone in `cycle_tint`, removed at sign-out).
- Visible where the theme extension is read (Material buttons, input focus, the toggle switches) and on the Home glow and the Cycle screen. The ~150 places that hard-code `AppColors.pink`/`purple` are **not** migrated, so the tint is deliberately partial.
- `CycleSyncGate` (in the shell, next to `EncryptionSyncGate`) feeds the phase to `ThemeBloc` and clears it when the shell goes away (sign-out).

## Reminders and nudges

All are local notifications scheduled on the phone from the opened entries (`CycleReminders.plan`, pure and tested), because the server cannot read a phase or a date. They go through `ReminderService.scheduleCycle`, with ids from `ReminderService.cycleIdBase` (10000) up; timeline reminders use lower ids, and each kind is replaced without touching the other (`ReminderScheduler.cancelWhere`). Android channel `cycle_reminders`. Everything at 09:00 local time, never in the past.

- **Tracker**: two days before the predicted start, a heads-up; then, for three days after it while nothing is logged, "Did your period start?". Then it stops: a late period is not nagged about forever.
- **Supporter**: three days before ("a gentle week may be coming"), two days before ("your partner's period may start soon", with a small idea), and on day 2 of a period.
- `CycleSync` (lazy singleton, started by `CycleSyncGate` and again when the app returns after 10 minutes) reschedules whenever the snapshot changes.
- Immediate push: when the tracker logs a **period start**, the partner gets a push through the normal notifications path (type `cycle`). The push says only "<name> shared an update 🌸"; the sentence with the detail is sealed. Other entries (ends, symptoms) notify nobody. The `cycle` group can be silenced in **Alert sounds**. Tapping the push opens the Cycle screen.

## Data

- `couples.cycle_tracker_id` (nullable): who tracks. Readable, so the server can refuse an entry from the wrong person; it says who tracks and nothing about the cycle. Set only through the RPC `set_cycle_tracker(p_couple, p_user)` (security definer, active members only; `p_user` must be the caller or null; a change clears the entries).
- `couples.cycle_partner_can_log` (boolean, default false): the tracker's consent for their partner to log. Set only through the RPC `set_cycle_partner_logging(p_couple, p_on)` (security definer, only the current tracker).
- `cycle_logs` (`id` chosen by the client, `couple_id`, `user_id`, `logged_at`, `enc`): `enc` is the sealed JSON `{type, date, flow?, symptoms?, note?}` bound to table `cycle_logs` and the row id, so it cannot be swapped between rows. There is no readable column, so no entry can ever be stored unencrypted. RLS: both partners read; the **tracker inserts, and their partner only while `cycle_partner_can_log` is on** (always as themselves); the author deletes their own entries and the tracker deletes any; no updates (a fix is a delete plus a new entry). Added to the realtime publication.
- Offline: entries are queued by `OutboxService` and sent with the same id (a duplicate key counts as delivered), like moods. Without the couple key nothing is sent or queued.
- The server sees that an entry was made and when, who the tracker is, and the push type. It never sees a date of a period, a phase, a symptom or a flow.
- Migrations: `supabase/migrations/cycle_tracking.sql` (also updates `disconnect_couple` and `delete_my_account`; apply after `couple_games.sql`) and `cycle_partner_logging.sql` (the consent switch, the insert/delete policies; apply after `cycle_tracking.sql`).

## Code

`domain/entities/cycle.dart`, `domain/cycle_calculator.dart`, `domain/cycle_snapshot.dart`, `domain/cycle_tips.dart`, `domain/watch_cycle_snapshot.dart`, `ICycleRepository` / `CycleRepository`, `CycleLogModel`, `ICoupleRepository.setCycleTracker`, `core/services/cycle_sync.dart`, `core/services/cycle_reminders.dart`, `core/theme/cycle_phase_colors.dart`, `presentation/features/cycle/` (`CycleBloc`, `CycleScreen`, `CycleCalendar`), `presentation/shared/widgets/cycle_sync_gate.dart`.

Tests: `test/core/cycle_calculator_test.dart`, `cycle_snapshot_test.dart` (includes the reminder plans), `test/data/cycle_repository_test.dart`, `test/presentation/cycle_bloc_test.dart`, `theme_cycle_tint_test.dart`, and the range-aware cancel in `reminder_service_test.dart`.

## Limits and next

- The tint is partial (see above); a full retheme means moving the hard-coded colours onto the theme tokens first.
- Predictions are a simple average; there is no learning for irregular cycles and no pregnancy or fertility mode.
- Only one tracker per couple; both partners tracking is not supported.
- The server cannot tell the tracker's entries from the partner's contents (they are sealed), only who wrote each.
