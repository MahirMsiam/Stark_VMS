import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../models/dashboard.dart';
import '../models/dates.dart';
import '../theme/app_theme.dart';

/// Stored audit events as sentences ("admin@x updated vehicle DHA-1"), newest first, each linking to its record when
/// it still exists. Viewers get no actor from the API, and viewers download too, so it reads "Someone".
class ActivityFeed extends StatelessWidget {
  const ActivityFeed({super.key, required this.events, this.linkVehicles = true});

  final List<ActivityEvent> events;

  /// False on a vehicle's own page, where a link back to the same vehicle would go nowhere.
  final bool linkVehicles;

  static String describe(ActivityEvent e) => '${e.actor ?? 'Someone'} ${_phrase(e)}';

  static String _phrase(ActivityEvent e) {
    final number = e.vehicleNumber;
    final of = number ?? 'a deleted vehicle';
    final vehicle = number == null ? 'a vehicle' : 'vehicle $number';
    return switch ((e.entity, e.action)) {
      ('vehicle', 'CREATE') => 'registered $vehicle',
      ('vehicle', 'UPDATE') => 'updated $vehicle',
      ('vehicle', 'DELETE') => 'deleted $vehicle',
      ('vehicle', 'ASSIGN') => 'assigned a driver to $of',
      ('vehicle', 'UNASSIGN') => 'removed the driver from $of',
      ('document', 'CREATE') => 'uploaded a document for $of',
      ('document', 'DOWNLOAD') => 'downloaded a document of $of',
      ('document', 'DELETE') => 'deleted a document of $of',
      ('maintenance', 'CREATE') => 'added a maintenance record for $of',
      ('maintenance', 'UPDATE') => 'updated a maintenance record of $of',
      ('maintenance', 'DELETE') => 'deleted a maintenance record of $of',
      ('driver', 'CREATE') => 'registered a driver',
      ('driver', 'UPDATE') => 'updated a driver',
      ('driver', 'DELETE') => 'deleted a driver',
      _ => '${e.action.toLowerCase()} ${e.entity} ${e.entityId}',
    };
  }

  static IconData _icon(ActivityEvent e) => switch (e.action) {
        'CREATE' => Icons.add_circle_outline,
        'UPDATE' => Icons.edit_outlined,
        'DELETE' => Icons.delete_outline,
        'ASSIGN' || 'UNASSIGN' => Icons.badge_outlined,
        'DOWNLOAD' => Icons.download_outlined,
        _ => Icons.history,
      };

  String? _route(ActivityEvent e) {
    if (e.entity == 'driver') return e.action == 'DELETE' ? null : AppRoutes.driver(e.entityId);
    if (linkVehicles && e.vehicleId != null && e.vehicleNumber != null) return AppRoutes.vehicle(e.vehicleId!);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: ExcludeSemantics(child: Icon(_icon(e), size: 20, color: AppTheme.navyLight)),
            title: Text(describe(e)),
            subtitle: Text(formatDateTime(e.occurredAt)),
            onTap: switch (_route(e)) {
              final route? => () => Navigator.pushNamed(context, route),
              null => null,
            },
          ),
      ],
    );
  }
}
