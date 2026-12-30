import 'package:flutter/material.dart';

import '../../../../core/utils/calendar_month_label.dart';
import '../../../../l10n/l10n.dart';

class MonthHeader extends StatelessWidget {
  const MonthHeader({
    required this.month,
    required this.onPrevious,
    required this.onNext,
    super.key,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
          tooltip: context.l10n.previousMonth,
        ),
        Expanded(
          child: Text(
            formatCalendarMonth(month, Localizations.localeOf(context)),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        IconButton(
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
          tooltip: context.l10n.nextMonth,
        ),
      ],
    );
  }
}
