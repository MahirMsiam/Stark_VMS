import '../models/dashboard.dart';
import '../models/dates.dart';
import '../models/driver.dart';
import '../models/maintenance.dart';
import '../models/page.dart';
import '../models/vehicle_document.dart';
import 'api_client.dart';
import 'api_vehicle_repository.dart';
import 'dashboard_repository.dart';
import 'json_enums.dart';

/// [DashboardRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
class ApiDashboardRepository implements DashboardRepository {
  ApiDashboardRepository(this._api);

  final ApiClient _api;

  @override
  Future<Dashboard> load() async {
    final json = await _api.get('/api/dashboard') as Map<String, dynamic>;
    return Dashboard(
      vehicles: vehicleSummaryFromJson(json['vehicles'] as Map<String, dynamic>),
      documents: _dueList(json['documents'], (j) => DocumentDue(
            vehicleId: j['vehicleId'] as int,
            vehicleNumber: j['vehicleNumber'] as String,
            documentId: j['documentId'] as int,
            type: parseEnum(DocumentType.values, j['type']),
            expiryDate: parseIsoDate(j['expiryDate'] as String),
            status: parseEnum(LicenceStatus.values, j['status']),
          )),
      licences: _dueList(json['licences'], (j) => LicenceDue(
            driverId: j['driverId'] as int,
            fullName: j['fullName'] as String,
            licenceExpiry: parseIsoDate(j['licenceExpiry'] as String),
            status: parseEnum(LicenceStatus.values, j['status']),
          )),
      services: _dueList(json['services'], (j) => ServiceDue(
            vehicleId: j['vehicleId'] as int,
            vehicleNumber: j['vehicleNumber'] as String,
            recordId: j['recordId'] as int,
            type: parseEnum(MaintenanceType.values, j['type']),
            dueDate: parseIsoDate(j['dueDate'] as String),
            status: parseEnum(LicenceStatus.values, j['status']),
          )),
      costByMonth: [
        for (final m in json['costByMonth'] as List<dynamic>)
          MonthCost(
            month: parseIsoDate('${(m as Map<String, dynamic>)['month']}-01'),
            total: (m['total'] as num).toDouble(),
          ),
      ],
      recentActivity: [for (final e in json['recentActivity'] as List<dynamic>) _eventFrom(e as Map<String, dynamic>)],
    );
  }

  @override
  Future<ListPage<ActivityEvent>> vehicleActivity(int vehicleId, {int page = 0}) async {
    final json = await _api.get('/api/vehicles/$vehicleId/activity?page=$page&size=20') as Map<String, dynamic>;
    return ListPage(
      items: [for (final e in json['items'] as List<dynamic>) _eventFrom(e as Map<String, dynamic>)],
      page: json['page'] as int,
      size: json['size'] as int,
      totalItems: json['totalItems'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  static DueList<T> _dueList<T>(Object? json, T Function(Map<String, dynamic>) item) {
    final map = json as Map<String, dynamic>;
    return DueList(
      expired: map['expired'] as int,
      expiringSoon: map['expiringSoon'] as int,
      items: [for (final i in map['items'] as List<dynamic>) item(i as Map<String, dynamic>)],
    );
  }

  static ActivityEvent _eventFrom(Map<String, dynamic> json) => ActivityEvent(
        id: json['id'] as int,
        occurredAt: parseInstant(json['occurredAt'] as String),
        actor: json['actor'] as String?,
        action: json['action'] as String,
        entity: json['entity'] as String,
        entityId: json['entityId'] as int,
        vehicleId: json['vehicleId'] as int?,
        vehicleNumber: json['vehicleNumber'] as String?,
      );
}
