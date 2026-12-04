import '../models/dashboard.dart';
import '../models/page.dart';
import 'data_exception.dart';

export 'data_exception.dart';

/// The fleet dashboard and the stored activity. Failures are [DataException]s whose message is safe to show users.
abstract interface class DashboardRepository {
  Future<Dashboard> load();

  /// One page (20) of a vehicle's activity, newest first.
  Future<ListPage<ActivityEvent>> vehicleActivity(int vehicleId, {int page = 0});
}
