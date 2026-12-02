import 'package:vms_stark/data/vehicle_repository.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/vehicle.dart';
import 'package:vms_stark/models/vehicle_query.dart';

/// In-memory [VehicleRepository] for widget tests (test code only: the app uses the API).
/// Behaves like the backend: assigns ids, rejects duplicate numbers, searches/sorts/pages like GET /api/vehicles.
/// Each instance has its own data, so tests never affect each other.
class FakeVehicleRepository implements VehicleRepository {
  FakeVehicleRepository({List<Vehicle>? seed}) : _vehicles = [...(seed ?? sampleVehicles)] {
    _nextId = _vehicles.fold(0, (max, v) => v.id! > max ? v.id! : max) + 1;
  }

  final List<Vehicle> _vehicles;
  late int _nextId;

  @override
  Future<VehiclePage> search(VehicleQuery query) async {
    final text = query.text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final rows = _vehicles
        .where((v) =>
            (text.isEmpty ||
                [v.vehicleNumber, v.company, v.brand, v.model].any((f) => f.toLowerCase().contains(text))) &&
            (query.status == null || v.status == query.status) &&
            (query.type == null || v.type == query.type) &&
            (query.company == null || v.company == query.company))
        .toList()
      ..sort((a, b) {
        final byField = _compare(a, b, query.sort) * (query.ascending ? 1 : -1);
        return byField != 0 ? byField : a.id!.compareTo(b.id!); // same tiebreak as the backend
      });
    final start = query.page * query.size;
    return VehiclePage(
      items: rows.skip(start).take(query.size).toList(),
      page: query.page,
      size: query.size,
      totalItems: rows.length,
      totalPages: (rows.length / query.size).ceil(),
    );
  }

  static int _compare(Vehicle a, Vehicle b, VehicleSortField field) => switch (field) {
        VehicleSortField.id => a.id!.compareTo(b.id!),
        VehicleSortField.vehicleNumber => a.vehicleNumber.compareTo(b.vehicleNumber),
        VehicleSortField.status => a.status.name.compareTo(b.status.name),
        VehicleSortField.company => a.company.compareTo(b.company),
        VehicleSortField.type => a.type.name.compareTo(b.type.name),
        VehicleSortField.brand => a.brand.compareTo(b.brand),
        VehicleSortField.model => a.model.compareTo(b.model),
      };

  @override
  Future<VehicleSummary> summary() async => VehicleSummary(
        total: _vehicles.length,
        byStatus: {for (final s in VehicleStatus.values) s: _vehicles.where((v) => v.status == s).length},
      );

  /// What an assignment does to a vehicle on the server: sets or clears its driver and bumps its version.
  Vehicle setDriver(int id, DriverRef? driver) {
    final index = _vehicles.indexWhere((v) => v.id == id);
    final current = _vehicles[index];
    return _vehicles[index] = current.copyWith(version: current.version! + 1, driver: () => driver);
  }

  @override
  Future<Vehicle> getById(int id) async {
    final matches = _vehicles.where((v) => v.id == id);
    if (matches.isEmpty) throw const VehicleNotFoundException();
    return matches.first;
  }

  @override
  Future<Vehicle> create(Vehicle vehicle) async {
    _rejectDuplicate(vehicle);
    final saved = vehicle.copyWith(id: _nextId++, version: 0);
    _vehicles.add(saved);
    return saved;
  }

  @override
  Future<Vehicle> update(Vehicle vehicle) async {
    final index = _vehicles.indexWhere((v) => v.id == vehicle.id);
    if (index == -1) throw StateError('Vehicle ${vehicle.id} not found');
    if (vehicle.version != _vehicles[index].version) throw StaleVehicleException(); // same rule as the backend
    final stored = _vehicles[index];
    // Same rule as the backend: an assigned vehicle cannot be set Inactive (unassign first).
    if (vehicle.status == VehicleStatus.inactive && stored.driver != null) {
      throw const DataException('Unassign the driver before setting the vehicle to Inactive');
    }
    _rejectDuplicate(vehicle);
    // An edit never changes who drives the vehicle: that is only done by assigning (the form's copy has no driver).
    return _vehicles[index] = vehicle.copyWith(version: stored.version! + 1, driver: () => stored.driver);
  }

  @override
  Future<void> delete(int id) async => _vehicles.removeWhere((v) => v.id == id);

  void _rejectDuplicate(Vehicle vehicle) {
    if (_vehicles.any((v) => v.id != vehicle.id && v.vehicleNumber == vehicle.vehicleNumber)) {
      throw DuplicateVehicleNumberException(vehicle.vehicleNumber);
    }
  }
}

/// Test data.
final sampleVehicles = [
  _v(1, 'DHAKA METRO-GA-11-2345', 'Stark Logistics', VehicleType.truck, 'Tata', 'LPT 1613', VehicleStatus.active),
  _v(2, 'DHAKA METRO-KHA-12-8890', 'Stark Motors', VehicleType.car, 'Toyota', 'Premio', VehicleStatus.active),
  _v(3, 'CHATTA METRO-GA-14-1022', 'Stark Construction', VehicleType.pickup, 'Mitsubishi', 'L200', VehicleStatus.maintenance),
  _v(4, 'DHAKA METRO-CHA-15-4471', 'Stark Energy', VehicleType.microbus, 'Toyota', 'HiAce', VehicleStatus.active),
  _v(5, 'DHAKA METRO-BA-11-0921', 'Stark Logistics', VehicleType.bus, 'Ashok Leyland', 'Viking', VehicleStatus.active),
  _v(6, 'DHAKA METRO-GHA-13-3310', 'Stark Motors', VehicleType.suv, 'Mitsubishi', 'Pajero Sport', VehicleStatus.active),
  _v(7, 'SYLHET-HA-12-5508', 'Stark Energy', VehicleType.motorcycle, 'Honda', 'CB Hornet', VehicleStatus.inactive),
  _v(8, 'DHAKA METRO-THA-16-7765', 'Stark Construction', VehicleType.truck, 'Hino', '500 Series', VehicleStatus.active),
  _v(9, 'CHATTA METRO-CHA-11-2219', 'Stark Logistics', VehicleType.van, 'Nissan', 'Urvan', VehicleStatus.maintenance),
  _v(10, 'DHAKA METRO-GA-17-6604', 'Stark Motors', VehicleType.car, 'Honda', 'Civic', VehicleStatus.active),
];

Vehicle _v(int id, String number, String company, VehicleType type, String brand,
        String model, VehicleStatus status) =>
    Vehicle(id: id, vehicleNumber: number, company: company, type: type,
        brand: brand, model: model, status: status, version: 0);
