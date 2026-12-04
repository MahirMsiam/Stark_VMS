import '../models/driver.dart';
import '../models/vehicle.dart';
import '../models/vehicle_query.dart';
import 'api_client.dart';
import 'json_enums.dart';
import 'vehicle_repository.dart';

/// [VehicleRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
/// Translates between JSON and [Vehicle]; all HTTP details stay inside [ApiClient].
class ApiVehicleRepository implements VehicleRepository {
  ApiVehicleRepository(this._api);

  final ApiClient _api;
  static const _path = '/api/vehicles';

  @override
  Future<VehiclePage> search(VehicleQuery query) async {
    // Only what is set is sent: the backend fills in defaults for the rest.
    final params = <String, String>{
      if (query.text.trim().isNotEmpty) 'q': query.text.trim(),
      if (query.status != null) 'status': apiName(query.status!),
      if (query.type != null) 'type': apiName(query.type!),
      if (query.company != null) 'company': query.company!,
      'sort': query.sort.apiName,
      'direction': query.ascending ? 'asc' : 'desc',
      'page': '${query.page}',
      'size': '${query.size}',
    };
    final json = await _api.get('$_path?${Uri(queryParameters: params).query}') as Map<String, dynamic>;
    return VehiclePage(
      items: (json['items'] as List<dynamic>).map((item) => vehicleFromJson(item as Map<String, dynamic>)).toList(),
      page: json['page'] as int,
      size: json['size'] as int,
      totalItems: json['totalItems'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  @override
  Future<VehicleSummary> summary() async {
    return vehicleSummaryFromJson(await _api.get('$_path/summary') as Map<String, dynamic>);
  }

  @override
  Future<Vehicle> getById(int id) async {
    try {
      return vehicleFromJson(await _api.get('$_path/$id') as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) throw const VehicleNotFoundException();
      rethrow;
    }
  }

  @override
  Future<Vehicle> create(Vehicle vehicle) => _mapSaveErrors(vehicle,
      () async => vehicleFromJson(await _api.post(_path, _toJson(vehicle)) as Map<String, dynamic>));

  @override
  Future<Vehicle> update(Vehicle vehicle) => _mapSaveErrors(vehicle,
      () async => vehicleFromJson(await _api.put('$_path/${vehicle.id}', _toJson(vehicle)) as Map<String, dynamic>));

  @override
  Future<void> delete(int id) => _api.delete('$_path/$id');

  /// Turns the backend's save errors into domain errors the form understands:
  /// 409 is told apart by `code`: STALE_VERSION, DUPLICATE_VEHICLE_NUMBER (also when an older server sends no code), or
  /// any other rule (e.g. VEHICLE_HAS_DRIVER), whose message is already written for people and is shown as it is.
  /// 400 + "errors" = per-field validation messages.
  static Future<Vehicle> _mapSaveErrors(Vehicle vehicle, Future<Vehicle> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        switch (e.code) {
          case 'STALE_VERSION':
            throw StaleVehicleException();
          case 'DUPLICATE_VEHICLE_NUMBER' || null:
            throw DuplicateVehicleNumberException(vehicle.vehicleNumber);
        }
      }
      if (e.statusCode == 400 && e.fieldErrors.isNotEmpty) {
        throw VehicleValidationException(e.message, e.fieldErrors);
      }
      rethrow;
    }
  }

  // ---- JSON mapping (field names exactly as in API.md) ----

  static Map<String, Object?> _toJson(Vehicle v) => {
        'vehicleNumber': v.vehicleNumber,
        'company': v.company,
        'type': apiName(v.type),
        'brand': v.brand,
        'model': v.model,
        'status': apiName(v.status),
        if (v.version != null) 'version': v.version,
      };

  /// Also used by the assignment repository: assigning answers with the vehicle.
  static Vehicle vehicleFromJson(Map<String, dynamic> json) => Vehicle(
        id: json['id'] as int,
        vehicleNumber: json['vehicleNumber'] as String,
        company: json['company'] as String,
        type: parseEnum(VehicleType.values, json['type']),
        brand: json['brand'] as String,
        model: json['model'] as String,
        status: parseEnum(VehicleStatus.values, json['status']),
        version: json['version'] as int,
        driver: _driverFrom(json['driver']),
      );

  static DriverRef? _driverFrom(Object? json) => json == null
      ? null
      : DriverRef(id: (json as Map<String, dynamic>)['id'] as int, fullName: json['fullName'] as String);
}

/// Shared with the dashboard, which sends the same summary.
VehicleSummary vehicleSummaryFromJson(Map<String, dynamic> json) {
  final byStatus = json['byStatus'] as Map<String, dynamic>;
  return VehicleSummary(
    total: json['total'] as int,
    byStatus: {for (final s in VehicleStatus.values) s: (byStatus[apiName(s)] ?? 0) as int},
  );
}
