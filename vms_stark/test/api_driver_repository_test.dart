import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_driver_repository.dart';
import 'package:vms_stark/data/driver_repository.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/driver_query.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  const driverJson = {
    'id': 4,
    'fullName': 'Rahim Uddin',
    'phone': '+8801711123456',
    'licenceNumber': 'DK0123456',
    'licenceExpiry': '2028-05-01',
    'licenceStatus': 'EXPIRING_SOON',
    'status': 'ACTIVE',
    'address': 'House 1, Road 2',
    'version': 2,
    'currentVehicle': null,
  };
  final draft = Driver(
      fullName: 'Rahim Uddin',
      phone: '+8801711123456',
      licenceNumber: 'DK0123456',
      licenceExpiry: DateTime(2028, 5, 1),
      status: DriverStatus.active);

  ApiDriverRepository repo(MockClientHandler handler) =>
      ApiDriverRepository(ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  http.Response json(Object body, int status) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  Map<String, Object> pageJson() => {
        'items': [driverJson],
        'page': 0,
        'size': 20,
        'totalItems': 1,
        'totalPages': 1,
      };

  test('search sends only what is set and maps the page, the date and the enums', () async {
    final result = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/drivers');
      expect(req.url.queryParameters, {'sort': 'id', 'direction': 'asc', 'page': '0', 'size': '20'});
      return json(pageJson(), 200);
    }).search(const DriverQuery());

    final d = result.items.single;
    expect(d.id, 4);
    expect(d.licenceExpiry, DateTime(2028, 5, 1));
    expect(d.licenceStatus, LicenceStatus.expiringSoon);
    expect(d.status, DriverStatus.active);
    expect(d.version, 2);
    expect(d.currentVehicle, isNull);
    expect(result.totalItems, 1);
  });

  test('search puts text, filters, sort and page in the query string, encoded', () async {
    await repo((req) async {
      expect(req.url.queryParameters, {
        'q': 'abdul & co',
        'status': 'INACTIVE',
        'licence': 'EXPIRING_SOON',
        'sort': 'licenceExpiry',
        'direction': 'desc',
        'page': '1',
        'size': '20',
      });
      return json(pageJson(), 200);
    }).search(const DriverQuery(
        text: ' abdul & co ',
        status: DriverStatus.inactive,
        licence: LicenceStatus.expiringSoon,
        sort: DriverSortField.licenceExpiry,
        ascending: false,
        page: 1));
  });

  test('create posts the contract body with the date as YYYY-MM-DD and no version', () async {
    final saved = await repo((req) async {
      expect(req.method, 'POST');
      expect(jsonDecode(req.body), {
        'fullName': 'Rahim Uddin',
        'phone': '+8801711123456',
        'licenceNumber': 'DK0123456',
        'licenceExpiry': '2028-05-01',
        'status': 'ACTIVE',
        'address': null,
      });
      return json(driverJson, 201);
    }).create(draft);
    expect(saved.id, 4);
  });

  test('update sends the version it last read', () async {
    await repo((req) async {
      expect(req.method, 'PUT');
      expect(req.url.path, '/api/drivers/4');
      expect(jsonDecode(req.body)['version'], 2);
      return json(driverJson, 200);
    }).update(Driver(
        id: 4,
        fullName: 'Rahim Uddin',
        phone: '+8801711123456',
        licenceNumber: 'DK0123456',
        licenceExpiry: DateTime(2028, 5, 1),
        status: DriverStatus.active,
        version: 2));
  });

  test('values the server masked are kept exactly as given', () async {
    final masked = {...driverJson, 'phone': '•••• 3456', 'licenceNumber': '•••• 3456', 'address': null};
    final d = (await repo((_) async => json(masked, 200)).getById(4));
    expect(d.phone, '•••• 3456');
    expect(d.address, isNull);
  });

  test('409 codes become their own errors', () async {
    final duplicate = repo((_) async => json({'status': 409, 'detail': 'x', 'code': 'DUPLICATE_LICENCE_NUMBER'}, 409));
    await expectLater(duplicate.create(draft), throwsA(isA<DuplicateLicenceException>()));
    final stale = repo((_) async => json({'status': 409, 'detail': 'x', 'code': 'STALE_VERSION'}, 409));
    await expectLater(stale.update(draft.copyWith(id: 4, version: 1)), throwsA(isA<StaleDriverException>()));
  });

  test('400 field errors on save become DriverValidationException with the field map', () async {
    final r = repo((_) async => json({
          'status': 400,
          'detail': 'Validation failed',
          'errors': {'phone': 'Phone must be 7-15 digits, optionally starting with +'}
        }, 400));
    await expectLater(
        r.create(draft),
        throwsA(isA<DriverValidationException>()
            .having((e) => e.fieldErrors['phone'], 'phone', startsWith('Phone must be'))));
  });

  test('getById: 404 becomes DriverNotFoundException', () async {
    final r = repo((_) async => json({'status': 404, 'detail': 'Driver 9 not found'}, 404));
    await expectLater(r.getById(9), throwsA(isA<DriverNotFoundException>()));
  });
}
