import 'package:material_ui/material_ui.dart';

import '../models/vehicle.dart';
import '../models/vehicle_query.dart';
import '../theme/app_theme.dart';
import 'responsive_grid.dart';
import 'vehicle_badges.dart';

/// Small summary card: icon, label and a number.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Screen readers hear "Available: 4" as one item.
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: text.bodyMedium?.copyWith(color: AppTheme.slate),
                        overflow: TextOverflow.ellipsis),
                    Text('$value', style: text.headlineSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The fleet's vehicle counts: total and one card per status. Used by the vehicle list and the dashboard.
class FleetStatCards extends StatelessWidget {
  const FleetStatCards({super.key, required this.summary});

  final VehicleSummary summary;

  @override
  Widget build(BuildContext context) => ResponsiveGrid(
        minItemWidth: 220,
        children: [
          StatCard(label: 'Total vehicles', value: summary.total, icon: Icons.garage_outlined, color: AppTheme.navy),
          for (final s in VehicleStatus.values)
            StatCard(
              label: s.label,
              value: summary.count(s),
              icon: switch (s) {
                VehicleStatus.active => Icons.check_circle_outline,
                VehicleStatus.maintenance => Icons.build_outlined,
                VehicleStatus.inactive => Icons.block_outlined,
              },
              color: StatusBadge.colorsFor(s).$2,
            ),
        ],
      );
}
