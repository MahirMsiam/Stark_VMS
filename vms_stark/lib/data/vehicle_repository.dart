import '../models/vehicle.dart';
import '../models/vehicle_query.dart';
import 'data_exception.dart';

export 'data_exception.dart';

/// Everything the screens need from vehicle storage — screens depend on this
/// abstraction, never on a concrete class (Dependency Inversion).
///
/// Production: [ApiVehicleRepository] (Spring Boot API). Tests: an in-memory fake.
/// Swapping implementations changes no screen (Open/Closed).
/// Failures are thrown as [DataException], whose message is safe to show users.
abstract interface class VehicleRepository {
  /// One page of vehicles matching the search text and filters, in the requested order.
  Future<VehiclePage> search(VehicleQuery query);

  /// Fleet totals (all vehicles, whatever the list is currently showing).
  Future<VehicleSummary> summary();

  /// One vehicle by id. Throws [VehicleNotFoundException] if it does not exist (any more).
  Future<Vehicle> getById(int id);

  /// Saves a new vehicle (its id is ignored) and returns it with the id the store assigned.
  /// Throws [DuplicateVehicleNumberException] if the number is taken,
  /// [VehicleValidationException] if the store rejects a field.
  Future<Vehicle> create(Vehicle vehicle);

  /// Replaces all details of an existing vehicle (send the [Vehicle.version] you loaded).
  /// Throws [DuplicateVehicleNumberException] if another vehicle has the number,
  /// [StaleVehicleException] if someone else changed it since it was loaded,
  /// [VehicleValidationException] if the store rejects a field.
  Future<Vehicle> update(Vehicle vehicle);

  Future<void> delete(int id);
}

/// The store rejected some fields (the backend answers HTTP 400 with per-field messages).
/// Keys are the API field names: vehicleNumber, company, type, brand, model, status.
class VehicleValidationException extends DataException {
  const VehicleValidationException(super.message, this.fieldErrors);

  final Map<String, String> fieldErrors;
}

/// No vehicle has this id: it was deleted, or the address is wrong (the backend answers HTTP 404).
class VehicleNotFoundException extends NotFoundException {
  const VehicleNotFoundException() : super('This vehicle no longer exists.');
}

/// Someone else saved this vehicle after it was loaded (the backend answers HTTP 409, code STALE_VERSION).
class StaleVehicleException extends DataException {
  StaleVehicleException()
      : super('Someone else changed this vehicle while you were editing. Reload it to see the latest details.');
}

/// The vehicle number is already registered (the backend answers HTTP 409).
class DuplicateVehicleNumberException extends DataException {
  DuplicateVehicleNumberException(this.vehicleNumber)
      : super('$vehicleNumber is already registered');

  final String vehicleNumber;
}
