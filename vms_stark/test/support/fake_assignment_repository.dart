import 'package:vms_stark/data/assignment_repository.dart';
import 'package:vms_stark/data/vehicle_repository.dart';
import 'package:vms_stark/models/assignment.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/page.dart';
import 'package:vms_stark/models/vehicle.dart';

import 'fake_driver_repository.dart';
import 'fake_vehicle_repository.dart';

/// In-memory [AssignmentRepository] for widget tests. It changes the two fakes it is given the way the backend
/// changes its tables, and applies the same rules with the same messages (vms-backend AssignmentService).
class FakeAssignmentRepository implements AssignmentRepository {
  FakeAssignmentRepository(this._vehicles, this._drivers);

  final FakeVehicleRepository _vehicles;
  final FakeDriverRepository _drivers;
  final _rows = <Assignment>[];
  var _nextId = 1;

  @override
  Future<Vehicle> assign({required int vehicleId, required int driverId, required int? vehicleVersion}) async {
    final vehicle = await _vehicles.getById(vehicleId);
    if (vehicleVersion != vehicle.version) throw StaleVehicleException();
    final driver = await _drivers.getById(driverId);
    if (vehicle.driver?.id == driverId) return vehicle; // already the driver: nothing to change
    if (vehicle.status != VehicleStatus.active) {
      throw AssignmentRefusedException('VEHICLE_NOT_ASSIGNABLE',
          'Vehicle ${vehicle.vehicleNumber} is not Active, so it cannot be given a driver');
    }
    if (driver.status != DriverStatus.active) {
      throw AssignmentRefusedException('DRIVER_NOT_ASSIGNABLE', '${driver.fullName} is not Active');
    }
    if (driver.licenceStatus == LicenceStatus.expired) {
      throw AssignmentRefusedException('DRIVER_NOT_ASSIGNABLE', "${driver.fullName}'s licence has expired");
    }
    if (driver.currentVehicle != null) {
      throw AssignmentRefusedException('DRIVER_ALREADY_ASSIGNED',
          '${driver.fullName} already drives vehicle ${driver.currentVehicle!.vehicleNumber}. Unassign them there first.');
    }

    final now = DateTime.now().toUtc();
    final previous = vehicle.driver;
    if (previous != null) _close(vehicleId, now);
    if (previous != null) _drivers.setCurrentVehicle(previous.id, null);
    _rows.add(Assignment(
        id: _nextId++,
        vehicleId: vehicleId,
        vehicleNumber: vehicle.vehicleNumber,
        driverId: driverId,
        driverName: driver.fullName,
        assignedAt: now,
        assignedBy: 'admin@starkgroup.com'));
    _drivers.setCurrentVehicle(driverId, VehicleRef(id: vehicleId, vehicleNumber: vehicle.vehicleNumber));
    return _vehicles.setDriver(vehicleId, DriverRef(id: driverId, fullName: driver.fullName));
  }

  @override
  Future<Vehicle> unassign({required int vehicleId, required int? vehicleVersion}) async {
    final vehicle = await _vehicles.getById(vehicleId);
    if (vehicleVersion != vehicle.version) throw StaleVehicleException();
    final driver = vehicle.driver;
    if (driver == null) return vehicle;
    _close(vehicleId, DateTime.now().toUtc());
    _drivers.setCurrentVehicle(driver.id, null);
    return _vehicles.setDriver(vehicleId, null);
  }

  void _close(int vehicleId, DateTime at) {
    final i = _rows.indexWhere((a) => a.vehicleId == vehicleId && a.isCurrent);
    final a = _rows[i];
    _rows[i] = Assignment(
        id: a.id,
        vehicleId: a.vehicleId,
        vehicleNumber: a.vehicleNumber,
        driverId: a.driverId,
        driverName: a.driverName,
        assignedAt: a.assignedAt,
        endedAt: at,
        assignedBy: a.assignedBy,
        endedBy: 'admin@starkgroup.com');
  }

  @override
  Future<ListPage<Assignment>> historyOfVehicle(int vehicleId, {int page = 0}) async =>
      _page(_rows.where((a) => a.vehicleId == vehicleId), page);

  @override
  Future<ListPage<Assignment>> historyOfDriver(int driverId, {int page = 0}) async =>
      _page(_rows.where((a) => a.driverId == driverId), page);

  /// Newest first (higher id = later), 20 per page, like the backend.
  ListPage<Assignment> _page(Iterable<Assignment> rows, int page) {
    final sorted = rows.toList()..sort((a, b) => b.id.compareTo(a.id));
    return ListPage(
      items: sorted.skip(page * 20).take(20).toList(),
      page: page,
      size: 20,
      totalItems: sorted.length,
      totalPages: (sorted.length / 20).ceil(),
    );
  }
}
