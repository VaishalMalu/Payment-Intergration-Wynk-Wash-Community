import 'package:flutter/material.dart';
import '../../core/models/wash_day.dart';
import '../../core/theme/theme.dart';

class WashCalendar extends StatelessWidget {
  final List<WashDay> washDays;

  const WashCalendar({super.key, required this.washDays});

  @override
  Widget build(BuildContext context) {
    if (washDays.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No upcoming wash days', style: TextStyle(color: Colors.grey)),
      );
    }
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: washDays.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => _DayChip(washDay: washDays[i]),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final WashDay washDay;
  const _DayChip({required this.washDay});

  Color get _bg {
    switch (washDay.status) {
      case 'completed': return Colors.green.shade100;
      case 'skipped': return Colors.grey.shade200;
      default: return AppTheme.accent.withAlpha(20);
    }
  }

  Color get _textColor {
    switch (washDay.status) {
      case 'completed': return Colors.green.shade700;
      case 'skipped': return Colors.grey;
      default: return AppTheme.accent;
    }
  }

  IconData get _icon {
    switch (washDay.status) {
      case 'completed': return Icons.check_circle;
      case 'skipped': return Icons.cancel_outlined;
      default: return Icons.local_car_wash;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = washDay.washDate;
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Container(
      width: 60,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _textColor.withAlpha(60)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(_icon, color: _textColor, size: 16),
          const SizedBox(height: 4),
          Text('${d.day}', style: TextStyle(fontWeight: FontWeight.w800, color: _textColor, fontSize: 16)),
          Text(days[d.weekday - 1], style: TextStyle(color: _textColor, fontSize: 10)),
        ],
      ),
    );
  }
}
