import '../models/dates.dart';
import '../models/driver.dart';
import '../models/driver_query.dart';
import '../models/page.dart';
import 'api_client.dart';
import 'driver_repository.dart';
import 'json_enums.dart';

/// [DriverRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
/// Translates between JSON and [Driver]; all HTTP details stay inside [ApiClient].
class ApiDriverRepository implements DriverRepository {
  ApiDriverRepository(this._api);

  final ApiClient _api;
  static const _path = '/api/drivers';

  @override
  Future<DriverPage> search(DriverQuery query) async {
    // Only what is set is sent: the backend fills in defaults for the rest.
    final params = <String, String>{
      if (query.text.trim().isNotEmpty) 'q': query.text.trim(),
      if (query.status != null) 'status': apiName(query.status!),
      if (query.licence != null) 'licence': apiName(query.licence!),
      'sort': query.sort.apiName,
      'direction': query.ascending ? 'asc' : 'desc',
      'page': '${query.page}',
      'size': '${query.size}',
    };
    final json = await _api.get('$_path?${Uri(queryParameters: params).query}') as Map<String, dynamic>;
    return ListPage(
      items: (json['items'] as List<dynamic>).map((item) => _fromJson(item as Map<String, dynamic>)).toList(),
      page: json['page'] as int,
      size: json['size'] as int,
      totalItems: json['totalItems'] as int,
      totalPages: json['totalPages'] as int,
    );
  }

  @override
  Future<Driver> getById(int id) async {
    try {
      return _fromJson(await _api.get('$_path/$id') as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 404) throw const DriverNotFoundException();
      rethrow;
    }
  }

  @override
  Future<Driver> create(Driver driver) => _mapSaveErrors(driver,
      () async => _fromJson(await _api.post(_path, _toJson(driver)) as Map<String, dynamic>));

  @override
  Future<Driver> update(Driver driver) => _mapSaveErrors(driver,
      () async => _fromJson(await _api.put('$_path/${driver.id}', _toJson(driver)) as Map<String, dynamic>));

  @override
  Future<void> delete(int id) => _api.delete('$_path/$id');

  /// 409 = duplicate licence or stale version (told apart by `code`), 400 + "errors" = per-field messages.
  static Future<Driver> _mapSaveErrors(Driver driver, Future<Driver> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        if (e.code == 'STALE_VERSION') throw StaleDriverException();
        if (e.code == 'DUPLICATE_LICENCE_NUMBER') throw DuplicateLicenceException(driver.licenceNumber);
      }
      if (e.statusCode == 400 && e.fieldErrors.isNotEmpty) {
        throw DriverValidationException(e.message, e.fieldErrors);
      }
      rethrow;
    }
  }

  // ---- JSON mapping (field names exactly as in API.md) ----

  static Map<String, Object?> _toJson(Driver d) => {
        'fullName': d.fullName,
        'phone': d.phone,
        'licenceNumber': d.licenceNumber,
        'licenceExpiry': isoDate(d.licenceExpiry),
        'status': apiName(d.status),
        'address': d.address,
        if (d.version != null) 'version': d.version,
      };

  static Driver _fromJson(Map<String, dynamic> json) {
    final vehicle = json['currentVehicle'] as Map<String, dynamic>?;
    return Driver(
      id: json['id'] as int,
      fullName: json['fullName'] as String,
      phone: json['phone'] as String,
      licenceNumber: json['licenceNumber'] as String,
      licenceExpiry: parseIsoDate(json['licenceExpiry'] as String),
      licenceStatus: parseEnum(LicenceStatus.values, json['licenceStatus']),
      status: parseEnum(DriverStatus.values, json['status']),
      address: json['address'] as String?,
      version: json['version'] as int,
      currentVehicle: vehicle == null
          ? null
          : VehicleRef(id: vehicle['id'] as int, vehicleNumber: vehicle['vehicleNumber'] as String),
    );
  }
}
