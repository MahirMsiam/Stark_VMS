import 'driver.dart';

/// Values match the vms-backend enums (CAR, IN_USE, ...) so JSON mapping is direct.
enum VehicleType {
  car('Car'),
  suv('SUV'),
  van('Van'),
  microbus('Microbus'),
  bus('Bus'),
  truck('Truck'),
  pickup('Pickup'),
  motorcycle('Motorcycle');

  const VehicleType(this.label);
  final String label;
}

enum VehicleStatus {
  active('Active'),
  maintenance('Maintenance'),
  inactive('Inactive');

  const VehicleStatus(this.label);
  final String label;
}

class Vehicle {
  const Vehicle({
    this.id,
    required this.vehicleNumber,
    required this.company,
    required this.type,
    required this.brand,
    required this.model,
    required this.status,
    this.version,
    this.driver,
  });

  /// Assigned by the repository when saved; null for a vehicle not saved yet.
  final int? id;
  final String vehicleNumber;
  final String company;
  final VehicleType type;
  final String brand;
  final String model;
  final VehicleStatus status;

  /// Edit counter from the server; sent back on update so a change made by someone else in the
  /// meantime is refused instead of overwritten. Null for a vehicle not saved yet.
  final int? version;

  /// Who drives this vehicle now; null when nobody does.
  final DriverRef? driver;

  /// Factory for the saved copy (same details, new id/version) — the model stays immutable.
  /// [driver] is a getter so it can be set to null: `driver: () => null`.
  Vehicle copyWith({int? id, int? version, VehicleStatus? status, DriverRef? Function()? driver}) => Vehicle(
        id: id ?? this.id,
        vehicleNumber: vehicleNumber,
        company: company,
        type: type,
        brand: brand,
        model: model,
        status: status ?? this.status,
        version: version ?? this.version,
        driver: driver != null ? driver() : this.driver,
      );
}
