import '../models/vehicle.dart';
import '../models/vehicle_query.dart';
import 'api_client.dart';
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
      if (query.status != null) 'status': _apiName(query.status!),
      if (query.type != null) 'type': _apiName(query.type!),
      if (query.company != null) 'company': query.company!,
      'sort': query.sort.apiName,
      'direction': query.ascending ? 'asc' : 'desc',
      'page': '${query.page}',
      'size': '${query.size}',
    };
    final json = await _api.get('$_path?${Uri(queryParameters: params).query}') as Map<String, dynamic>;
    return VehiclePage(
      items: (json['items'] as List<dynamic>).map((item) => _fromJson(item as Map<String, dynamic>)).toList(),
      page: json['page'] as int,
      size: json['size'] as int,
      totalItems: json['totalItems'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  @override
  Future<VehicleSummary> summary() async {
    final json = await _api.get('$_path/summary') as Map<String, dynamic>;
    final byStatus = json['byStatus'] as Map<String, dynamic>;
    return VehicleSummary(
      total: json['total'] as int,
      byStatus: {for (final s in VehicleStatus.values) s: (byStatus[_apiName(s)] ?? 0) as int},
    );
  }

  @override
  Future<Vehicle> getById(int id) async {
    try {
      return _fromJson(await _api.get('$_path/$id') as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) throw const VehicleNotFoundException();
      rethrow;
    }
  }

  @override
  Future<Vehicle> create(Vehicle vehicle) => _mapSaveErrors(vehicle,
      () async => _fromJson(await _api.post(_path, _toJson(vehicle)) as Map<String, dynamic>));

  @override
  Future<Vehicle> update(Vehicle vehicle) => _mapSaveErrors(vehicle,
      () async => _fromJson(await _api.put('$_path/${vehicle.id}', _toJson(vehicle)) as Map<String, dynamic>));

  @override
  Future<void> delete(int id) => _api.delete('$_path/$id');

  /// Turns the backend's save errors into domain errors the form understands:
  /// 409 = stale version (code STALE_VERSION) or duplicate Vehicle Number, 400 + "errors" = per-field validation messages.
  static Future<Vehicle> _mapSaveErrors(Vehicle vehicle, Future<Vehicle> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        if (e.code == 'STALE_VERSION') throw StaleVehicleException();
        throw DuplicateVehicleNumberException(vehicle.vehicleNumber);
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
        'type': _apiName(v.type),
        'brand': v.brand,
        'model': v.model,
        'status': _apiName(v.status),
        if (v.version != null) 'version': v.version,
      };

  static Vehicle _fromJson(Map<String, dynamic> json) => Vehicle(
        id: json['id'] as int,
        vehicleNumber: json['vehicleNumber'] as String,
        company: json['company'] as String,
        type: _parse(VehicleType.values, json['type']),
        brand: json['brand'] as String,
        model: json['model'] as String,
        status: _parse(VehicleStatus.values, json['status']),
        version: json['version'] as int,
      );

  /// Dart `inUse` <-> API `IN_USE` (camelCase to SNAKE_CASE).
  static String _apiName(Enum value) =>
      value.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase();

  static T _parse<T extends Enum>(List<T> values, Object? json) => values.firstWhere(
        (v) => _apiName(v) == json,
        orElse: () => throw FormatException('Unknown value from API: $json'),
      );
}
