import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/dashboard.dart';
import '../models/maintenance.dart';
import '../theme/app_theme.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Maintenance spend per month as plain bars on one baseline. One series, so no legend (the title names it). Every
/// month also shows its amount as text and as its screen-reader label, so nothing depends on colour or hover.
class CostChart extends StatelessWidget {
  const CostChart({super.key, required this.months});

  final List<MonthCost> months;

  static const _plotHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final largest = months.fold<double>(0, (m, c) => math.max(m, c.total));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, container: true, child: Text('Maintenance cost, last 6 months (BDT)', style: text.titleMedium)),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [for (final m in months) Expanded(child: _bar(context, m, largest))],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, MonthCost m, double largest) {
    final text = Theme.of(context).textTheme;
    final label = '${_monthNames[m.month.month - 1]} ${m.month.year}: BDT ${formatMoney(m.total)}';
    final height = largest == 0 ? 0.0 : _plotHeight * m.total / largest;
    // container: a Card merges its children's labels into one; each month is a stop of its own.
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatMoney(m.total), style: text.bodySmall?.copyWith(color: AppTheme.navyLight)),
              ),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                height: _plotHeight,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 28,
                    height: height,
                    decoration: const BoxDecoration(
                      color: AppTheme.navy,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: AppTheme.border), // the shared baseline
              const SizedBox(height: AppSpacing.xs),
              Text(_monthNames[m.month.month - 1].substring(0, 3), style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
