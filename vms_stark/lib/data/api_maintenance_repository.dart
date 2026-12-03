import '../models/dates.dart';
import '../models/driver.dart';
import '../models/maintenance.dart';
import '../models/page.dart';
import 'api_client.dart';
import 'json_enums.dart';
import 'maintenance_repository.dart';

/// [MaintenanceRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
/// [ApiException] already carries the server's message, so it is passed on as it is.
class ApiMaintenanceRepository implements MaintenanceRepository {
  ApiMaintenanceRepository(this._api);

  final ApiClient _api;

  static String _path(int vehicleId) => '/api/vehicles/$vehicleId/maintenance';

  @override
  Future<MaintenanceHistory> historyOfVehicle(int vehicleId, {int page = 0}) async {
    final json = await _api.get('${_path(vehicleId)}?page=$page&size=20') as Map<String, dynamic>;
    final records = json['records'] as Map<String, dynamic>;
    final next = json['nextService'] as Map<String, dynamic>?;
    return MaintenanceHistory(
      records: ListPage(
        items: (records['items'] as List<dynamic>).map((i) => _recordFrom(i as Map<String, dynamic>)).toList(),
        page: records['page'] as int,
        size: records['size'] as int,
        totalItems: records['totalItems'] as int,
        totalPages: records['totalPages'] as int,
      ),
      totalCost: (json['totalCost'] as num).toDouble(),
      nextService: next == null
          ? null
          : NextService(
              type: parseEnum(MaintenanceType.values, next['type']),
              dueDate: parseIsoDate(next['dueDate'] as String),
              status: parseEnum(LicenceStatus.values, next['status']),
            ),
    );
  }

  @override
  Future<void> create(int vehicleId, MaintenanceRecord record) => _api.post(_path(vehicleId), _toJson(record));

  @override
  Future<void> update(int vehicleId, MaintenanceRecord record) =>
      _api.put('${_path(vehicleId)}/${record.id}', _toJson(record));

  @override
  Future<void> delete(int vehicleId, int recordId) => _api.delete('${_path(vehicleId)}/$recordId');

  static Map<String, Object?> _toJson(MaintenanceRecord r) => {
        'serviceDate': isoDate(r.serviceDate),
        'type': apiName(r.type),
        'cost': r.cost,
        'vendor': r.vendor,
        'notes': r.notes,
        'nextServiceDue': r.nextServiceDue == null ? null : isoDate(r.nextServiceDue!),
        if (r.version != null) 'version': r.version,
      };

  static MaintenanceRecord _recordFrom(Map<String, dynamic> json) => MaintenanceRecord(
        id: json['id'] as int,
        serviceDate: parseIsoDate(json['serviceDate'] as String),
        type: parseEnum(MaintenanceType.values, json['type']),
        cost: (json['cost'] as num).toDouble(),
        vendor: json['vendor'] as String,
        notes: json['notes'] as String?,
        nextServiceDue: json['nextServiceDue'] == null ? null : parseIsoDate(json['nextServiceDue'] as String),
        version: json['version'] as int,
      );
}
