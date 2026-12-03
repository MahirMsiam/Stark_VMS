/// Values match the vms-backend enums (ACTIVE, INACTIVE) so JSON mapping is direct.
enum DriverStatus {
  active('Active'),
  inactive('Inactive');

  const DriverStatus(this.label);
  final String label;
}

/// How close a licence is to its expiry date. Worked out by the server (in Bangladesh time), never by the app.
enum LicenceStatus {
  valid('Valid'),
  expiringSoon('Expiring soon'),
  expired('Expired');

  const LicenceStatus(this.label);
  final String label;
}

/// The vehicle a driver drives now.
class VehicleRef {
  const VehicleRef({required this.id, required this.vehicleNumber});

  final int id;
  final String vehicleNumber;
}

/// A driver as shown inside other records (a vehicle's current driver). No personal details.
class DriverRef {
  const DriverRef({required this.id, required this.fullName});

  final int id;
  final String fullName;
}

class Driver {
  const Driver({
    this.id,
    required this.fullName,
    required this.phone,
    required this.licenceNumber,
    required this.licenceExpiry,
    this.licenceStatus,
    required this.status,
    this.address,
    this.version,
    this.currentVehicle,
  });

  /// Assigned by the server when saved; null for a driver not saved yet.
  final int? id;
  final String fullName;

  /// For a non-admin the server sends these masked ("•••• 3456"); they are shown as given.
  final String phone;
  final String licenceNumber;

  /// A calendar date (time of day is always midnight and meaningless).
  final DateTime licenceExpiry;

  /// Null for a driver not saved yet.
  final LicenceStatus? licenceStatus;
  final DriverStatus status;
  final String? address;
  final int? version;
  final VehicleRef? currentVehicle;

  /// [currentVehicle] is a getter so it can be set to null: `currentVehicle: () => null`.
  Driver copyWith({int? id, int? version, VehicleRef? Function()? currentVehicle}) => Driver(
        id: id ?? this.id,
        fullName: fullName,
        phone: phone,
        licenceNumber: licenceNumber,
        licenceExpiry: licenceExpiry,
        licenceStatus: licenceStatus,
        status: status,
        address: address,
        version: version ?? this.version,
        currentVehicle: currentVehicle != null ? currentVehicle() : this.currentVehicle,
      );
}
