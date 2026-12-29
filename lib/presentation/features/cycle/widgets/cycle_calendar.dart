import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/cycle_phase_colors.dart';
import '../../../../domain/cycle_calculator.dart';
import '../../../../domain/cycle_snapshot.dart';
import '../../../../domain/entities/cycle.dart';

/// A month grid: logged period days filled, the predicted next period outlined, today ringed.
/// [onDayTap] is given only to the tracker (the supporter's calendar is read-only).
class CycleCalendar extends StatefulWidget {
  const CycleCalendar({super.key, required this.snapshot, required this.today, this.onDayTap});
  final CycleSnapshot snapshot;
  final DateTime today;
  final ValueChanged<DateTime>? onDayTap;

  @override
  State<CycleCalendar> createState() => _CycleCalendarState();
}

class _CycleCalendarState extends State<CycleCalendar> {
  late DateTime _month = DateTime(widget.today.year, widget.today.month);

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  void _shift(int by) => setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final summary = widget.snapshot.summary;
    final logged = summary == null ? <DateTime>{} : CycleCalculator.loggedPeriodDays(widget.snapshot.logs, summary);
    final predicted = summary == null ? <DateTime>{} : CycleCalculator.predictedPeriodDays(summary);
    final accent = CyclePhase.menstrual.color;
    final today = CycleCalculator.day(widget.today);

    final first = _month;
    final lead = first.weekday - 1; // blanks before the 1st, the week starts on Monday
    final days = DateUtils.getDaysInMonth(first.year, first.month);

    return Column(
      children: [
        Row(
          children: [
            _Arrow('‹', () => _shift(-1)),
            Expanded(
              child: Text('${_months[first.month - 1]} ${first.year}', textAlign: TextAlign.center, style: AppTextStyles.h4),
            ),
            _Arrow('›', () => _shift(1)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final d in _weekdays)
              Expanded(child: Center(child: Text(d, style: AppTextStyles.labelSmall))),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
            for (var n = 1; n <= days; n++)
              _cell(DateTime(first.year, first.month, n), logged, predicted, today, accent),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 4,
          children: [
            _Legend('Period', accent, filled: true),
            _Legend('Expected', accent, filled: false),
          ],
        ),
      ],
    );
  }

  Widget _cell(DateTime date, Set<DateTime> logged, Set<DateTime> predicted, DateTime today, Color accent) {
    final isLogged = logged.contains(date);
    final isPredicted = !isLogged && predicted.contains(date);
    final isToday = date == today;
    final isFuture = date.isAfter(today);
    final cell = Container(
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isLogged ? accent.withValues(alpha: 0.85) : null,
        border: Border.all(
          color: isToday ? Colors.white : isPredicted ? accent.withValues(alpha: 0.7) : Colors.transparent,
          width: isToday ? 1.6 : 1.2,
        ),
      ),
      child: Center(
        child: Text(
          '${date.day}',
          style: TextStyle(
            fontSize: 13,
            color: isFuture && !isPredicted ? AppColors.textDim : AppColors.textPrimary,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
    );
    final tap = widget.onDayTap;
    if (tap == null || isFuture) return cell;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => tap(date), child: cell);
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.glyph, this.onTap);
  final String glyph;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(width: 44, height: 44, child: Center(child: Text(glyph, style: const TextStyle(color: Colors.white, fontSize: 24, height: 1)))),
      );
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color, {required this.filled});
  final String label;
  final Color color;
  final bool filled;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12, height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? color.withValues(alpha: 0.85) : null,
              border: Border.all(color: color.withValues(alpha: 0.7), width: 1.2),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: AppTextStyles.labelSmall),
        ],
      );
}
