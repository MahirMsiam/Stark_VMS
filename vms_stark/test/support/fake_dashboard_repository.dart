import 'package:vms_stark/data/dashboard_repository.dart';
import 'package:vms_stark/models/dashboard.dart';
import 'package:vms_stark/models/page.dart';
import 'package:vms_stark/models/vehicle.dart';
import 'package:vms_stark/models/vehicle_query.dart';

/// In-memory [DashboardRepository] for widget tests: returns [dashboard] as set, pages [activity] 20 at a time,
/// newest first (the order the backend sends). Set [failure] to make every call fail.
class FakeDashboardRepository implements DashboardRepository {
  Dashboard dashboard = emptyDashboard();
  final activity = <int, List<ActivityEvent>>{};
  DataException? failure;
  var loads = 0;

  static Dashboard emptyDashboard() => Dashboard(
        vehicles: VehicleSummary(total: 0, byStatus: {for (final s in VehicleStatus.values) s: 0}),
        documents: const DueList(expired: 0, expiringSoon: 0, items: []),
        licences: const DueList(expired: 0, expiringSoon: 0, items: []),
        services: const DueList(expired: 0, expiringSoon: 0, items: []),
        costByMonth: [for (var m = 7; m <= 12; m++) MonthCost(month: DateTime(2026, m), total: 0)],
        recentActivity: const [],
      );

  @override
  Future<Dashboard> load() async {
    loads++;
    if (failure != null) throw failure!;
    return dashboard;
  }

  @override
  Future<ListPage<ActivityEvent>> vehicleActivity(int vehicleId, {int page = 0}) async {
    if (failure != null) throw failure!;
    final rows = [...?activity[vehicleId]]..sort((a, b) {
        final byTime = b.occurredAt.compareTo(a.occurredAt);
        return byTime != 0 ? byTime : b.id.compareTo(a.id);
      });
    return ListPage(
      items: rows.skip(page * 20).take(20).toList(),
      page: page,
      size: 20,
      totalItems: rows.length,
      totalPages: (rows.length / 20).ceil(),
    );
  }
}
