import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/cycle_phase_colors.dart';
import '../../../../core/utils/app_snack_bar.dart';
import '../../../../domain/cycle_snapshot.dart';
import '../../../../domain/cycle_tips.dart';
import '../../../../domain/entities/cycle.dart';
import '../../../../domain/repositories/i_auth_repository.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/glow_button.dart';
import '../../../shared/widgets/loading_dots.dart';
import '../../../shared/widgets/neon_back_button.dart';
import '../../../shared/widgets/outline_button.dart';
import '../../../shared/widgets/toggle_switch.dart';
import '../../settings/bloc/theme_bloc.dart';
import '../bloc/cycle_bloc.dart';
import '../widgets/cycle_calendar.dart';

class CycleScreen extends StatelessWidget {
  const CycleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => GetIt.I<CycleBloc>(),
      child: BlocListener<CycleBloc, CycleState>(
        listenWhen: (a, b) => b is CycleReady && b.notice != null,
        listener: (context, state) {
          final notice = (state as CycleReady).notice;
          if (notice == null) return;
          ScaffoldMessenger.of(context).showSnackBar(appSnackBar(content: Text(notice)));
          context.read<CycleBloc>().add(const CycleNoticeShown());
        },
        child: const _CycleBody(),
      ),
    );
  }
}

class _CycleBody extends StatefulWidget {
  const _CycleBody();
  @override
  State<_CycleBody> createState() => _CycleBodyState();
}

class _CycleBodyState extends State<_CycleBody> {
  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    final user = await GetIt.I<IAuthRepository>().getCurrentUser();
    if (user?.coupleId == null || !mounted) return;
    context.read<CycleBloc>().add(CycleOpened(coupleId: user!.coupleId!, userId: uid));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg1,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  const NeonBackButton(),
                  const SizedBox(width: 14),
                  Expanded(child: Text('Cycle 🌸', style: AppTextStyles.h3, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            Expanded(
              child: BlocBuilder<CycleBloc, CycleState>(
                builder: (context, state) {
                  if (state is! CycleReady) return const Center(child: LoadingDots());
                  final s = state.snapshot;
                  return switch (s.role) {
                    CycleRole.none      => _SetupView(busy: state.busy),
                    CycleRole.tracker   => _TrackerView(snapshot: s, busy: state.busy),
                    CycleRole.supporter => _SupporterView(snapshot: s, busy: state.busy),
                  };
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared pieces ───────────────────────────────────────────────

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _nextText(CycleSnapshot s) {
  if (!s.hasData) return 'Log the first day of the period to begin';
  final d = s.daysUntilNext!;
  final estimate = s.summary!.isEstimate ? ' (an estimate until two cycles are logged)' : '';
  if (d > 1) return 'Next period in about $d days$estimate';
  if (d == 1) return 'Next period expected tomorrow$estimate';
  if (d == 0) return 'Next period expected today$estimate';
  return 'Expected ${-d} ${d == -1 ? 'day' : 'days'} ago$estimate';
}

class _PhaseCard extends StatelessWidget {
  const _PhaseCard({required this.snapshot, required this.headline});
  final CycleSnapshot snapshot;
  final String headline;

  @override
  Widget build(BuildContext context) {
    final phase = snapshot.phase;
    final color = phase?.color ?? AppColors.purple;
    final day = snapshot.hasData
        ? _today().difference(snapshot.summary!.lastStart!).inDays % snapshot.summary!.cycleLength + 1
        : null;
    return GlassCard(
      borderColor: color.withValues(alpha: 0.4),
      boxShadow: [BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 30)],
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(phase?.emoji ?? '🌸', style: const TextStyle(fontSize: 44)),
          const SizedBox(height: 8),
          Text(phase?.label ?? 'Not started yet', style: AppTextStyles.h3.copyWith(color: color), textAlign: TextAlign.center),
          if (day != null) ...[
            const SizedBox(height: 2),
            Text('Day $day of the cycle', style: AppTextStyles.label),
          ],
          const SizedBox(height: 10),
          Text(headline, style: AppTextStyles.body, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(_nextText(snapshot), style: AppTextStyles.labelSmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _TintRow extends StatelessWidget {
  const _TintRow();
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, t) => Row(
        children: [
          const Expanded(
            child: Text('Tint the app with the phase colour', style: AppTextStyles.body),
          ),
          const SizedBox(width: 12),
          ToggleSwitch(
            value: t.cycleTintOn,
            onChanged: (on) => context.read<ThemeBloc>().add(ThemeCycleTintSet(on)),
          ),
        ],
      ),
    );
  }
}

const _footnote = 'Phases are estimates from what is logged, not medical advice. Everything here is '
    'end-to-end encrypted: only the two of you can read it.';

// ── Nobody tracks yet ───────────────────────────────────────────

class _SetupView extends StatelessWidget {
  const _SetupView({required this.busy});
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Text('🌸', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 10),
              const Text('Track a cycle together', style: AppTextStyles.h3, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text(
                'One of you logs the period. The other sees the current phase, gets gentle nudges about '
                'how to help, and can let the app take on a soft colour that follows the cycle.',
                style: AppTextStyles.bodyMuted,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        GlowButton(
          label: 'I\'ll track my cycle',
          isLoading: busy,
          onTap: () => context.read<CycleBloc>().add(const CycleTrackingSet(on: true)),
        ),
        const SizedBox(height: 14),
        Text(
          'Is your partner the one tracking? Ask them to open Cycle on their phone and choose '
          '"I\'ll track my cycle". You will see it here as soon as they do.',
          style: AppTextStyles.bodyMuted,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        const Text(_footnote, style: AppTextStyles.labelSmall, textAlign: TextAlign.center),
      ],
    );
  }
}

// ── Logging, shared by the tracker and (when allowed) their partner ──────────

String _dayLabel(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// Whether [l] was added by the partner of the tracker (so: by the supporter).
bool _byOther(CycleSnapshot s, CycleLog l) => l.userId != s.trackerId;

/// Whether this user may remove [l]: the tracker any entry, the partner only their own.
bool _removable(CycleSnapshot s, CycleLog l) => s.role == CycleRole.tracker || _byOther(s, l);

Future<void> _logDay(BuildContext context, CycleSnapshot snapshot, DateTime day) async {
  final bloc = context.read<CycleBloc>();
  final forPartner = snapshot.role == CycleRole.supporter;
  final hasStart = snapshot.logs.any((l) => l.type == CycleLogType.periodStart && l.date == day);
  final hasEnd = snapshot.logs.any((l) => l.type == CycleLogType.periodEnd && l.date == day);
  final type = await showModalBottomSheet<CycleLogType>(
    context: context,
    backgroundColor: AppColors.bg2,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_dayLabel(day), style: AppTextStyles.h4),
            if (forPartner) ...[
              const SizedBox(height: 4),
              const Text('Logging for your partner', style: AppTextStyles.labelSmall),
            ],
            const SizedBox(height: 16),
            if (!hasStart) ...[
              GlowButton(label: 'Period started', onTap: () => Navigator.pop(context, CycleLogType.periodStart)),
              const SizedBox(height: 10),
            ],
            if (!hasEnd) UsyncOutlineButton(label: 'Period ended', onTap: () => Navigator.pop(context, CycleLogType.periodEnd)),
            if (hasStart && hasEnd) const Text('Both are already logged for this day.', style: AppTextStyles.bodyMuted),
          ],
        ),
      ),
    ),
  );
  if (type != null) bloc.add(CycleLogAdded(type, day));
}

const _symptoms = ['Cramps', 'Headache', 'Tired', 'Bloated', 'Mood swings', 'Cravings', 'Low mood'];

/// The buttons and symptom chips for today. [forPartner] words it for the supporter, who logs on the
/// tracker's behalf.
class _LogSection extends StatelessWidget {
  const _LogSection({required this.snapshot, required this.busy});
  final CycleSnapshot snapshot;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final today = _today();
    final forPartner = snapshot.role == CycleRole.supporter;
    final onPeriod = snapshot.phase == CyclePhase.menstrual;
    // Today's symptoms by name, with the entry that holds each.
    final noted = <String, CycleLog>{
      for (final l in snapshot.logs)
        if (l.type == CycleLogType.symptom && l.date == today)
          for (final s in l.symptoms) s: l,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (forPartner) ...[
          const Text('LOG FOR YOUR PARTNER', style: AppTextStyles.labelCaps),
          const SizedBox(height: 4),
          const Text('They allowed this, and they are told when you log a period start or end.', style: AppTextStyles.labelSmall),
          const SizedBox(height: 12),
        ],
        GlowButton(
          label: forPartner ? 'Their period started today' : 'Period started today',
          isLoading: busy,
          gradient: LinearGradient(colors: [CyclePhase.menstrual.color, AppColors.purple]),
          onTap: () => context.read<CycleBloc>().add(CycleLogAdded(CycleLogType.periodStart, today)),
        ),
        if (onPeriod) ...[
          const SizedBox(height: 10),
          UsyncOutlineButton(
            label: forPartner ? 'Their period ended today' : 'Period ended today',
            onTap: () => context.read<CycleBloc>().add(CycleLogAdded(CycleLogType.periodEnd, today)),
          ),
        ],
        const SizedBox(height: 22),
        Text(forPartner ? 'HOW ARE THEY TODAY?' : 'HOW ARE YOU TODAY?', style: AppTextStyles.labelCaps),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _symptoms)
              _SymptomChip(
                label: s,
                selected: noted.containsKey(s),
                onTap: () {
                  final entry = noted[s];
                  final bloc = context.read<CycleBloc>();
                  if (entry == null) {
                    bloc.add(CycleLogAdded(CycleLogType.symptom, today, symptoms: [s]));
                  } else if (_removable(snapshot, entry)) {
                    bloc.add(CycleLogDeleted(entry.id));
                  }
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// The calendar; tapping a past day logs a period start or end there when this user may log.
class _CalendarCard extends StatelessWidget {
  const _CalendarCard({required this.snapshot});
  final CycleSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final today = _today();
    return Column(
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: CycleCalendar(
            snapshot: snapshot,
            today: today,
            onDayTap: snapshot.canLog ? (d) => _logDay(context, snapshot, d) : null,
          ),
        ),
        if (snapshot.canLog) ...[
          const SizedBox(height: 6),
          const Text('Tap a day to log a period start or end.', style: AppTextStyles.labelSmall, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.snapshot});
  final CycleSnapshot snapshot;

  static String _what(CycleLog l) => switch (l.type) {
    CycleLogType.periodStart => '🩸 Period started',
    CycleLogType.periodEnd   => '✅ Period ended',
    CycleLogType.symptom     => '💭 ${l.symptoms.join(', ')}',
    CycleLogType.note        => '📝 Note',
  };

  /// "added by …" for entries the tracker did not write themselves, from this user's point of view.
  static String _who(CycleSnapshot s, CycleLog l) {
    if (!_byOther(s, l)) return '';
    return s.role == CycleRole.tracker ? '  ·  added by your partner' : '  ·  added by you';
  }

  @override
  Widget build(BuildContext context) {
    final recent = snapshot.logs.take(8).toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('RECENT ENTRIES', style: AppTextStyles.labelCaps),
        const SizedBox(height: 8),
        for (final l in recent)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_dayLabel(l.date)}  ·  ${_what(l)}${_who(snapshot, l)}',
                    style: AppTextStyles.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_removable(snapshot, l))
                  IconButton(
                    tooltip: 'Remove',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                    onPressed: () => context.read<CycleBloc>().add(CycleLogDeleted(l.id)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SymptomChip extends StatelessWidget {
  const _SymptomChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = CyclePhase.menstrual.color;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.25) : AppColors.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : AppColors.glassBorder),
        ),
        child: Text(label, style: AppTextStyles.label.copyWith(color: selected ? Colors.white : AppColors.textMuted)),
      ),
    );
  }
}

// ── The partner who tracks ──────────────────────────────────────

class _TrackerView extends StatelessWidget {
  const _TrackerView({required this.snapshot, required this.busy});
  final CycleSnapshot snapshot;
  final bool busy;

  Future<void> _stop(BuildContext context) async {
    final bloc = context.read<CycleBloc>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.bg2,
        title: const Text('Stop tracking?'),
        content: const Text('This deletes everything logged here, for both of you. You can start again any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Stop and delete')),
        ],
      ),
    );
    if (ok == true) bloc.add(const CycleTrackingSet(on: false));
  }

  @override
  Widget build(BuildContext context) {
    final onPeriod = snapshot.phase == CyclePhase.menstrual;
    final headline = !snapshot.hasData
        ? 'Tap "Period started" on the first day of a period. After two cycles the predictions get better.'
        : onPeriod
            ? 'Take it easy. Log when it ends.'
            : 'Log the first day of your next period when it begins.';

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      children: [
        _PhaseCard(snapshot: snapshot, headline: headline),
        const SizedBox(height: 16),
        _LogSection(snapshot: snapshot, busy: busy),
        const SizedBox(height: 22),
        _CalendarCard(snapshot: snapshot),
        const SizedBox(height: 18),
        const _TintRow(),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Let my partner log for me. They can add period starts, ends and symptoms when you forget, and you are told about a start or end.',
                style: AppTextStyles.body,
              ),
            ),
            const SizedBox(width: 12),
            ToggleSwitch(
              value: snapshot.partnerCanLog,
              onChanged: busy ? (_) {} : (on) => context.read<CycleBloc>().add(CyclePartnerLoggingSet(on: on)),
            ),
          ],
        ),
        const SizedBox(height: 22),
        _History(snapshot: snapshot),
        const SizedBox(height: 18),
        Center(
          child: TextButton(
            onPressed: () => _stop(context),
            child: const Text('Stop tracking', style: TextStyle(color: AppColors.textMuted)),
          ),
        ),
        const SizedBox(height: 8),
        const Text(_footnote, style: AppTextStyles.labelSmall, textAlign: TextAlign.center),
      ],
    );
  }
}

// ── The partner who supports ────────────────────────────────────

class _SupporterView extends StatelessWidget {
  const _SupporterView({required this.snapshot, required this.busy});
  final CycleSnapshot snapshot;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final today = _today();
    final phase = snapshot.phase;
    final noted = {
      for (final l in snapshot.logs)
        if (l.type == CycleLogType.symptom && l.date == today) ...l.symptoms,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      children: [
        _PhaseCard(
          snapshot: snapshot,
          headline: phase == null
              ? 'Your partner tracks their cycle here. Once they log a period, you will see the phase and ideas for helping.'
              : CycleTips.headline(phase),
        ),
        if (noted.isNotEmpty && !snapshot.canLog) ...[
          const SizedBox(height: 14),
          Text('Today they noted: ${noted.join(', ').toLowerCase()}', style: AppTextStyles.body, textAlign: TextAlign.center),
        ],
        if (phase != null) ...[
          const SizedBox(height: 22),
          const Text('IDEAS FOR TODAY', style: AppTextStyles.labelCaps),
          const SizedBox(height: 10),
          for (final idea in CycleTips.ideas(phase))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Text('💗', style: TextStyle(fontSize: 16, color: phase.color)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(idea, style: AppTextStyles.body)),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 18),
        if (snapshot.canLog) ...[
          _LogSection(snapshot: snapshot, busy: busy),
          const SizedBox(height: 22),
        ],
        _CalendarCard(snapshot: snapshot),
        if (!snapshot.canLog) ...[
          const SizedBox(height: 10),
          const Text(
            'If your partner forgets to log, they can let you log for them in their Cycle settings.',
            style: AppTextStyles.labelSmall,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 18),
        const _TintRow(),
        if (snapshot.canLog) ...[
          const SizedBox(height: 22),
          _History(snapshot: snapshot),
        ],
        const SizedBox(height: 18),
        const Text(_footnote, style: AppTextStyles.labelSmall, textAlign: TextAlign.center),
      ],
    );
  }
}
