import 'package:vms_stark/data/maintenance_repository.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/maintenance.dart';
import 'package:vms_stark/models/page.dart';

/// In-memory [MaintenanceRepository] for widget tests. Orders, totals and picks the next service the way the backend
/// does (vms-backend MaintenanceService).
class FakeMaintenanceRepository implements MaintenanceRepository {
  final _rows = <int, List<MaintenanceRecord>>{};
  var _nextId = 1;

  List<MaintenanceRecord> recordsOf(int vehicleId) => _rows[vehicleId] ?? const [];

  @override
  Future<MaintenanceHistory> historyOfVehicle(int vehicleId, {int page = 0}) async {
    final rows = [...recordsOf(vehicleId)]..sort(_newestFirst);
    final seen = <MaintenanceType>{};
    // The newest record of each type, if it names a next due date; the earliest of those.
    final open = rows.where((r) => seen.add(r.type) && r.nextServiceDue != null).toList()
      ..sort((a, b) => a.nextServiceDue!.compareTo(b.nextServiceDue!));
    return MaintenanceHistory(
      records: ListPage(
        items: rows.skip(page * 20).take(20).toList(),
        page: page,
        size: 20,
        totalItems: rows.length,
        totalPages: (rows.length / 20).ceil(),
      ),
      totalCost: rows.fold<int>(0, (cents, r) => cents + (r.cost * 100).round()) / 100,
      nextService: open.isEmpty
          ? null
          : NextService(
              type: open.first.type, dueDate: open.first.nextServiceDue!, status: _status(open.first.nextServiceDue!)),
    );
  }

  static int _newestFirst(MaintenanceRecord a, MaintenanceRecord b) {
    final byDate = b.serviceDate.compareTo(a.serviceDate);
    return byDate != 0 ? byDate : b.id!.compareTo(a.id!);
  }

  static LicenceStatus _status(DateTime due) {
    final now = DateTime.now();
    final days = due.difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days < 0) return LicenceStatus.expired;
    return days <= 30 ? LicenceStatus.expiringSoon : LicenceStatus.valid;
  }

  @override
  Future<void> create(int vehicleId, MaintenanceRecord record) async =>
      (_rows[vehicleId] ??= []).add(_copy(record, id: _nextId++, version: 0));

  @override
  Future<void> update(int vehicleId, MaintenanceRecord record) async {
    final rows = _rows[vehicleId] ?? [];
    final i = rows.indexWhere((r) => r.id == record.id);
    if (i == -1) throw const DataException('Maintenance record not found');
    if (rows[i].version != record.version) {
      throw const DataException('Maintenance record was changed by someone else. Reload it and try again.');
    }
    rows[i] = _copy(record, id: record.id!, version: record.version! + 1);
  }

  @override
  Future<void> delete(int vehicleId, int recordId) async => _rows[vehicleId]?.removeWhere((r) => r.id == recordId);

  static MaintenanceRecord _copy(MaintenanceRecord r, {required int id, required int version}) => MaintenanceRecord(
        id: id,
        serviceDate: r.serviceDate,
        type: r.type,
        cost: r.cost,
        vendor: r.vendor,
        notes: r.notes,
        nextServiceDue: r.nextServiceDue,
        version: version,
      );
}
