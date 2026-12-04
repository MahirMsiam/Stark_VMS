import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/dashboard_repository.dart';
import '../models/dashboard.dart';
import '../theme/app_theme.dart';
import '../widgets/activity_feed.dart';
import '../widgets/app_shell.dart';
import '../widgets/cost_chart.dart';
import '../widgets/due_list_card.dart';
import '../widgets/licence_badge.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive_grid.dart';
import '../widgets/service_due_badge.dart';
import '../widgets/stat_card.dart';

/// The page after sign-in: fleet counts, what is expired or due within 30 days, maintenance spend, recent changes.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.dashboard});

  final DashboardRepository dashboard;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Dashboard? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await widget.dashboard.load();
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = userMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      selectedIndex: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'Dashboard', subtitle: 'What needs attention across the fleet'),
          ..._body(context),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final data = _data;
    if (_error != null) {
      return [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(children: [
              Expanded(child: Text('Could not load the dashboard. $_error')),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ]),
          ),
        ),
      ];
    }
    if (data == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xxl),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading dashboard')),
        ),
      ];
    }
    return [
      FleetStatCards(summary: data.vehicles),
      const SizedBox(height: AppSpacing.lg),
      ResponsiveGrid(minItemWidth: 340, children: [
        DueListCard<DocumentDue>(
          title: 'Documents',
          icon: Icons.description_outlined,
          list: data.documents,
          row: (d) => DueRow(
              title: d.vehicleNumber,
              detail: d.type.label,
              date: d.expiryDate,
              badge: LicenceBadge(status: d.status),
              route: AppRoutes.vehicle(d.vehicleId)),
        ),
        DueListCard<LicenceDue>(
          title: 'Driving licences',
          icon: Icons.badge_outlined,
          list: data.licences,
          row: (l) => DueRow(
              title: l.fullName,
              detail: 'Licence',
              date: l.licenceExpiry,
              badge: LicenceBadge(status: l.status),
              route: AppRoutes.driver(l.driverId)),
        ),
        DueListCard<ServiceDue>(
          title: 'Services',
          icon: Icons.build_outlined,
          list: data.services,
          row: (s) => DueRow(
              title: s.vehicleNumber,
              detail: s.type.label,
              date: s.dueDate,
              badge: ServiceDueBadge(status: s.status),
              route: AppRoutes.vehicle(s.vehicleId)),
        ),
      ]),
      const SizedBox(height: AppSpacing.lg),
      ResponsiveGrid(minItemWidth: 420, children: [
        CostChart(months: data.costByMonth),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, container: true, child: Text('Recent activity', style: Theme.of(context).textTheme.titleMedium)),
                if (data.recentActivity.isEmpty)
                  Text('No activity recorded yet',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate))
                else
                  ActivityFeed(events: data.recentActivity),
              ],
            ),
          ),
        ),
      ]),
    ];
  }
}
