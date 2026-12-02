import '../models/assignment.dart';
import '../models/page.dart';
import '../models/vehicle.dart';
import 'vehicle_repository.dart';

export 'data_exception.dart';

/// Who drives which vehicle. Failures are [DataException]s with messages safe to show users.
/// A vehicle changed by someone else meanwhile is a [StaleVehicleException] (same as on a vehicle edit).
abstract interface class AssignmentRepository {
  /// Assigns a driver to a vehicle, or changes its driver. Returns the vehicle as it is now.
  /// Throws [AssignmentRefusedException] (driver or vehicle not assignable, driver busy), [StaleVehicleException].
  Future<Vehicle> assign({required int vehicleId, required int driverId, required int? vehicleVersion});

  /// Removes the vehicle's driver (the history keeps the assignment). Returns the vehicle as it is now.
  Future<Vehicle> unassign({required int vehicleId, required int? vehicleVersion});

  /// Newest first. Throws [VehicleNotFoundException] / a not-found error for an unknown id.
  Future<ListPage<Assignment>> historyOfVehicle(int vehicleId, {int page = 0});

  Future<ListPage<Assignment>> historyOfDriver(int driverId, {int page = 0});
}

/// The server refused an assignment (HTTP 409). [code] says why (DRIVER_ALREADY_ASSIGNED, DRIVER_NOT_ASSIGNABLE,
/// VEHICLE_NOT_ASSIGNABLE...); [message] is the server's explanation, written for people.
class AssignmentRefusedException extends DataException {
  const AssignmentRefusedException(this.code, super.message);

  final String code;
}
