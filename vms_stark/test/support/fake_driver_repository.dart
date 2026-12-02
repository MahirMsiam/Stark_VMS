import 'package:vms_stark/data/driver_repository.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/driver_query.dart';
import 'package:vms_stark/models/page.dart';

/// In-memory [DriverRepository] for widget tests (test code only: the app uses the API).
/// Behaves like the backend: assigns ids, rejects duplicate licences and stale versions, searches/sorts/pages
/// like GET /api/drivers. Each instance has its own data.
class FakeDriverRepository implements DriverRepository {
  FakeDriverRepository({List<Driver>? seed}) : _drivers = [...(seed ?? sampleDrivers())] {
    _nextId = _drivers.fold(0, (max, d) => d.id! > max ? d.id! : max) + 1;
  }

  final List<Driver> _drivers;
  late int _nextId;

  /// Same rule as the backend's ExpiryRules (30 days = expiring soon), on the device's calendar.
  static LicenceStatus licenceStatusOf(DateTime expiry) {
    final now = DateTime.now();
    final days = expiry.difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days < 0) return LicenceStatus.expired;
    return days <= 30 ? LicenceStatus.expiringSoon : LicenceStatus.valid;
  }

  Driver _withStatus(Driver d) => Driver(
      id: d.id,
      fullName: d.fullName,
      phone: d.phone,
      licenceNumber: d.licenceNumber,
      licenceExpiry: d.licenceExpiry,
      licenceStatus: licenceStatusOf(d.licenceExpiry),
      status: d.status,
      address: d.address,
      version: d.version,
      currentVehicle: d.currentVehicle);

  @override
  Future<DriverPage> search(DriverQuery query) async {
    final text = query.text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final rows = _drivers
        .map(_withStatus)
        .where((d) =>
            (text.isEmpty || d.fullName.toLowerCase().contains(text) || d.licenceNumber.toLowerCase().contains(text)) &&
            (query.status == null || d.status == query.status) &&
            (query.licence == null || d.licenceStatus == query.licence))
        .toList()
      ..sort((a, b) {
        final byField = _compare(a, b, query.sort) * (query.ascending ? 1 : -1);
        return byField != 0 ? byField : a.id!.compareTo(b.id!); // same tiebreak as the backend
      });
    final start = query.page * query.size;
    return ListPage(
      items: rows.skip(start).take(query.size).toList(),
      page: query.page,
      size: query.size,
      totalItems: rows.length,
      totalPages: (rows.length / query.size).ceil(),
    );
  }

  static int _compare(Driver a, Driver b, DriverSortField field) => switch (field) {
        DriverSortField.id => a.id!.compareTo(b.id!),
        DriverSortField.fullName => a.fullName.compareTo(b.fullName),
        DriverSortField.licenceExpiry => a.licenceExpiry.compareTo(b.licenceExpiry),
        DriverSortField.status => a.status.name.compareTo(b.status.name),
      };

  /// What an assignment does to a driver on the server: the vehicle they drive now (or none).
  void setCurrentVehicle(int id, VehicleRef? vehicle) {
    final index = _drivers.indexWhere((d) => d.id == id);
    _drivers[index] = _drivers[index].copyWith(currentVehicle: () => vehicle);
  }

  @override
  Future<Driver> getById(int id) async {
    final matches = _drivers.where((d) => d.id == id);
    if (matches.isEmpty) throw const DriverNotFoundException();
    return _withStatus(matches.first);
  }

  @override
  Future<Driver> create(Driver driver) async {
    _rejectDuplicate(driver);
    final saved = driver.copyWith(id: _nextId++, version: 0);
    _drivers.add(saved);
    return _withStatus(saved);
  }

  @override
  Future<Driver> update(Driver driver) async {
    final index = _drivers.indexWhere((d) => d.id == driver.id);
    if (index == -1) throw const DriverNotFoundException();
    if (driver.version != _drivers[index].version) throw StaleDriverException();
    _rejectDuplicate(driver);
    return _withStatus(_drivers[index] = driver.copyWith(version: _drivers[index].version! + 1));
  }

  @override
  Future<void> delete(int id) async => _drivers.removeWhere((d) => d.id == id);

  /// The backend compares licence numbers after normalizing (upper case, no spaces).
  static String normalizeLicence(String raw) => raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  void _rejectDuplicate(Driver driver) {
    final licence = normalizeLicence(driver.licenceNumber);
    if (_drivers.any((d) => d.id != driver.id && normalizeLicence(d.licenceNumber) == licence)) {
      throw DuplicateLicenceException(licence);
    }
  }
}

/// Test data: one driver per licence state (expired, expiring soon, valid) plus an inactive one.
List<Driver> sampleDrivers() {
  final today = DateTime.now();
  DateTime inDays(int n) => DateTime(today.year, today.month, today.day).add(Duration(days: n));
  Driver d(int id, String name, String phone, String licence, DateTime expiry, DriverStatus status) => Driver(
      id: id,
      fullName: name,
      phone: phone,
      licenceNumber: licence,
      licenceExpiry: expiry,
      status: status,
      address: 'House $id, Dhaka',
      version: 0);
  return [
    d(1, 'Rahim Uddin', '+8801711000001', 'DK1001', inDays(-5), DriverStatus.active),
    d(2, 'Karim Mia', '+8801711000002', 'DK1002', inDays(10), DriverStatus.active),
    d(3, 'Salma Begum', '+8801711000003', 'DK1003', inDays(200), DriverStatus.active),
    d(4, 'Jamal Hossain', '+8801711000004', 'DK1004', inDays(400), DriverStatus.inactive),
  ];
}
