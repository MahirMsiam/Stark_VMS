import '../models/assignment.dart';
import '../models/dates.dart';
import '../models/page.dart';
import '../models/vehicle.dart';
import 'api_client.dart';
import 'api_vehicle_repository.dart';
import 'assignment_repository.dart';
import 'vehicle_repository.dart';

/// [AssignmentRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
class ApiAssignmentRepository implements AssignmentRepository {
  ApiAssignmentRepository(this._api);

  final ApiClient _api;

  @override
  Future<Vehicle> assign({required int vehicleId, required int driverId, required int? vehicleVersion}) =>
      _mapRefusals(() async => ApiVehicleRepository.vehicleFromJson(
          await _api.put('/api/vehicles/$vehicleId/driver', {'driverId': driverId, 'vehicleVersion': vehicleVersion})
              as Map<String, dynamic>));

  @override
  Future<Vehicle> unassign({required int vehicleId, required int? vehicleVersion}) =>
      _mapRefusals(() async => ApiVehicleRepository.vehicleFromJson(await _api.delete(
          '/api/vehicles/$vehicleId/driver${vehicleVersion == null ? '' : '?vehicleVersion=$vehicleVersion'}')
          as Map<String, dynamic>));

  @override
  Future<ListPage<Assignment>> historyOfVehicle(int vehicleId, {int page = 0}) =>
      _history('/api/vehicles/$vehicleId/assignments', page);

  @override
  Future<ListPage<Assignment>> historyOfDriver(int driverId, {int page = 0}) =>
      _history('/api/drivers/$driverId/assignments', page);

  Future<ListPage<Assignment>> _history(String path, int page) async {
    final json = await _api.get('$path?page=$page&size=20') as Map<String, dynamic>;
    return ListPage(
      items: (json['items'] as List<dynamic>).map((i) => _assignmentFrom(i as Map<String, dynamic>)).toList(),
      page: json['page'] as int,
      size: json['size'] as int,
      totalItems: json['totalItems'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  /// 409 STALE_VERSION = the vehicle changed meanwhile; any other 409 is a refusal with its own explanation.
  static Future<Vehicle> _mapRefusals(Future<Vehicle> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        if (e.code == 'STALE_VERSION') throw StaleVehicleException();
        throw AssignmentRefusedException(e.code ?? 'CONFLICT', e.message);
      }
      rethrow;
    }
  }

  static Assignment _assignmentFrom(Map<String, dynamic> json) => Assignment(
        id: json['id'] as int,
        vehicleId: json['vehicleId'] as int,
        vehicleNumber: json['vehicleNumber'] as String,
        driverId: json['driverId'] as int,
        driverName: json['driverName'] as String,
        assignedAt: parseInstant(json['assignedAt'] as String),
        endedAt: json['endedAt'] == null ? null : parseInstant(json['endedAt'] as String),
        assignedBy: json['assignedBy'] as String,
        endedBy: json['endedBy'] as String?,
      );
}
