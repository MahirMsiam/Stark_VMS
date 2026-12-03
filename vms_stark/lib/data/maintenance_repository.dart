import '../models/maintenance.dart';
import 'data_exception.dart';

export 'data_exception.dart';

/// A vehicle's maintenance records. Failures are [DataException]s whose message is safe to show users
/// (field errors and "changed by someone else" arrive as the server worded them).
abstract interface class MaintenanceRepository {
  /// One page, newest first, with the total cost and next service of the whole history.
  Future<MaintenanceHistory> historyOfVehicle(int vehicleId, {int page = 0});

  Future<void> create(int vehicleId, MaintenanceRecord record);

  /// Send the [MaintenanceRecord.version] you loaded.
  Future<void> update(int vehicleId, MaintenanceRecord record);

  Future<void> delete(int vehicleId, int recordId);
}
