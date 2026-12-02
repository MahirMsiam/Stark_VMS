import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_vehicle_repository.dart';
import 'package:vms_stark/data/vehicle_repository.dart';
import 'package:vms_stark/models/vehicle.dart';
import 'package:vms_stark/models/vehicle_query.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  const truckJson = {
    'id': 7,
    'vehicleNumber': 'DHAKA METRO-GA-11-2345',
    'company': 'Stark Logistics',
    'type': 'TRUCK',
    'brand': 'Tata',
    'model': 'LPT 1613',
    'status': 'ACTIVE',
    'version': 2,
  };
  const draft = Vehicle(
      vehicleNumber: 'DHAKA METRO-GA-11-2345', company: 'Stark Logistics', type: VehicleType.truck,
      brand: 'Tata', model: 'LPT 1613', status: VehicleStatus.active);

  ApiVehicleRepository repo(MockClientHandler handler) => ApiVehicleRepository(
      ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  http.Response json(Object body, int status) => http.Response(jsonEncode(body), status,
      headers: {'content-type': 'application/json'});

  Map<String, Object> pageJson({int page = 0, int totalItems = 1, int totalPages = 1}) => {
        'items': [truckJson],
        'page': page,
        'size': 20,
        'totalItems': totalItems,
        'totalPages': totalPages,
      };

  test('search sends only what is set and maps the page and API enums', () async {
    final result = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/vehicles');
      expect(req.url.queryParameters, {'sort': 'id', 'direction': 'asc', 'page': '0', 'size': '20'});
      return json(pageJson(), 200);
    }).search(const VehicleQuery());

    expect(result.items.single.id, 7);
    expect(result.items.single.type, VehicleType.truck);
    expect(result.items.single.status, VehicleStatus.active);
    expect(result.items.single.version, 2);
    expect((result.page, result.size, result.totalItems, result.totalPages), (0, 20, 1, 1));
  });

  test('search puts text, filters, sort and page in the query string, encoded', () async {
    await repo((req) async {
      expect(req.url.queryParameters, {
        'q': 'dhaka & co',
        'status': 'MAINTENANCE',
        'type': 'VAN',
        'company': 'Stark Motors',
        'sort': 'vehicleNumber',
        'direction': 'desc',
        'page': '2',
        'size': '20',
      });
      return json(pageJson(page: 2, totalItems: 50, totalPages: 3), 200);
    }).search(const VehicleQuery(
        text: '  dhaka & co ',
        status: VehicleStatus.maintenance,
        type: VehicleType.van,
        company: 'Stark Motors',
        sort: VehicleSortField.vehicleNumber,
        ascending: false,
        page: 2));
  });

  test('summary maps every status, with zero for any the server leaves out', () async {
    final summary = await repo((req) async {
      expect(req.url.toString(), 'http://api.test/api/vehicles/summary');
      return json({'total': 3, 'byStatus': {'ACTIVE': 3, 'MAINTENANCE': 0}}, 200);
    }).summary();

    expect(summary.total, 3);
    expect(summary.count(VehicleStatus.active), 3);
    expect(summary.count(VehicleStatus.inactive), 0);
  });

  test('getById reads one vehicle; a 404 becomes VehicleNotFoundException', () async {
    final found = await repo((req) async {
      expect(req.url.path, '/api/vehicles/7');
      return json(truckJson, 200);
    }).getById(7);
    expect(found.vehicleNumber, 'DHAKA METRO-GA-11-2345');

    final missing = repo((_) async => json({'status': 404, 'detail': 'Vehicle 9 not found'}, 404));
    await expectLater(missing.getById(9), throwsA(isA<VehicleNotFoundException>()));
  });

  test('create posts the contract body and returns the saved vehicle', () async {
    final saved = await repo((req) async {
      expect(req.method, 'POST');
      expect(jsonDecode(req.body), {
        'vehicleNumber': 'DHAKA METRO-GA-11-2345',
        'company': 'Stark Logistics',
        'type': 'TRUCK',
        'brand': 'Tata',
        'model': 'LPT 1613',
        'status': 'ACTIVE',
      });
      expect(req.headers['Content-Type'], startsWith('application/json'));
      return json(truckJson, 201);
    }).create(draft);

    expect(saved.id, 7);
  });

  test('update sends the version it last read; create sends none', () async {
    final bodies = <Map<String, dynamic>>[];
    final r = repo((req) async {
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      return json(truckJson, 200);
    });

    await r.update(draft.copyWith(id: 7, version: 2));
    await r.create(draft);
    expect(bodies[0]['version'], 2);
    expect(bodies[1].containsKey('version'), isFalse);
  });

  test('409 STALE_VERSION becomes StaleVehicleException, not a duplicate-number error', () async {
    final r = repo((_) async => json({
          'status': 409,
          'detail': 'Vehicle 7 was changed by someone else. Reload it and try again.',
          'code': 'STALE_VERSION',
        }, 409));
    await expectLater(r.update(draft.copyWith(id: 7, version: 1)), throwsA(isA<StaleVehicleException>()));
  });

  test('409 DUPLICATE_VEHICLE_NUMBER is still a duplicate-number error', () async {
    final r = repo((_) async => json({
          'status': 409,
          'detail': 'Vehicle number X is already registered',
          'code': 'DUPLICATE_VEHICLE_NUMBER',
        }, 409));
    await expectLater(r.create(draft), throwsA(isA<DuplicateVehicleNumberException>()));
  });

  test('update puts to /api/vehicles/{id}; delete sends DELETE', () async {
    final calls = <String>[];
    final r = repo((req) async {
      calls.add('${req.method} ${req.url.path}');
      return req.method == 'DELETE' ? http.Response('', 204) : json(truckJson, 200);
    });

    await r.update(draft.copyWith(id: 7));
    await r.delete(7);
    expect(calls, ['PUT /api/vehicles/7', 'DELETE /api/vehicles/7']);
  });

  test('409 becomes DuplicateVehicleNumberException', () async {
    final r = repo((_) async => json(
        {'status': 409, 'title': 'Conflict', 'detail': 'Vehicle number X is already registered'}, 409));

    expect(() => r.create(draft), throwsA(isA<DuplicateVehicleNumberException>()));
  });

  test('a 409 with a different rule code is not a duplicate number: its own message reaches the form', () async {
    final r = repo((_) async => json({
          'status': 409,
          'code': 'VEHICLE_HAS_DRIVER',
          'detail': 'Unassign the driver before setting the vehicle to Inactive',
        }, 409));
    for (final call in [() => r.update(draft.copyWith(id: 7, version: 1)), () => r.create(draft)]) {
      await expectLater(
          call(),
          throwsA(allOf(
              isNot(isA<DuplicateVehicleNumberException>()),
              isA<ApiException>().having((e) => e.message, 'message', 'Unassign the driver before setting the vehicle to Inactive'))));
    }
  });

  test('400 field errors on save become VehicleValidationException with the field map', () async {
    final r = repo((_) async => json({
          'status': 400,
          'detail': 'Validation failed',
          'errors': {'brand': 'Brand must be 40 characters or fewer'},
        }, 400));

    await expectLater(
        r.update(draft.copyWith(id: 7)),
        throwsA(isA<VehicleValidationException>().having(
            (e) => e.fieldErrors, 'fieldErrors', {'brand': 'Brand must be 40 characters or fewer'})));
  });

  test('400 field errors become a readable message', () async {
    final r = repo((_) async => json({
          'status': 400,
          'detail': 'Validation failed',
          'errors': {'type': 'Type is required', 'brand': 'Brand is required'},
        }, 400));

    await expectLater(
        r.create(draft),
        throwsA(isA<VehicleValidationException>()
            .having((e) => e.message, 'message', 'Type is required\nBrand is required')
            .having((e) => e.fieldErrors['brand'], 'brand error', 'Brand is required')));
  });

  test('404 shows the backend detail; non-JSON errors get a generic message', () async {
    await expectLater(repo((_) async => json({'detail': 'Vehicle 9 not found'}, 404)).delete(9),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Vehicle 9 not found')));
    await expectLater(repo((_) async => http.Response('<html>Bad Gateway</html>', 502)).search(const VehicleQuery()),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('error 502'))));
  });

  test('unreachable server becomes a friendly ApiException', () async {
    final r = repo((_) async => throw http.ClientException('XMLHttpRequest error'));

    await expectLater(
        r.search(const VehicleQuery()),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', isNull)
            .having((e) => e.message, 'message', startsWith('Cannot reach the server'))));
  });
}
