import 'package:flutter/material.dart';

import '../../../../core/utils/calendar_month_label.dart';

class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.selectedMonth,
    required this.enabled,
    this.onTap,
  });

  final DateTime? selectedMonth;
  final bool enabled;
  final VoidCallback? onTap;

  String get monthLabel {
    final month = selectedMonth;
    if (month == null) {
      return 'ยังไม่ได้เลือกเดือน';
    }

    // This selector has historically displayed Thai month names and BE years
    // regardless of the app's current UI locale. Preserve that contract.
    return formatCalendarMonth(month, const Locale('th'));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Icon(Icons.date_range_outlined),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'เดือน',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      monthLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
