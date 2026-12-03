import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_maintenance_repository.dart';
import 'package:vms_stark/data/data_exception.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/maintenance.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  ApiMaintenanceRepository repo(MockClientHandler handler) =>
      ApiMaintenanceRepository(ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  http.Response json(Object body, int status) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  final record = MaintenanceRecord(
    serviceDate: DateTime(2026, 11, 2),
    type: MaintenanceType.oilChange,
    cost: 1234.56,
    vendor: 'Dhaka Motors',
    nextServiceDue: DateTime(2027, 2, 2),
  );

  test('history reads the page, the total and the next service', () async {
    final history = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/vehicles/3/maintenance');
      expect(req.url.queryParameters, {'page': '1', 'size': '20'});
      return json({
        'records': {
          'items': [
            {
              'id': 7,
              'serviceDate': '2026-11-02',
              'type': 'ROUTINE_SERVICE',
              'cost': 1500,
              'vendor': 'City Garage',
              'notes': null,
              'nextServiceDue': null,
              'version': 2,
            }
          ],
          'page': 1,
          'size': 20,
          'totalItems': 21,
          'totalPages': 2,
        },
        'totalCost': 1234.86,
        'nextService': {'type': 'BODY_WORK', 'dueDate': '2026-12-20', 'status': 'EXPIRING_SOON'},
      }, 200);
    }).historyOfVehicle(3, page: 1);

    expect(history.records.items.single.type, MaintenanceType.routineService);
    expect(history.records.items.single.cost, 1500.0); // a whole number arrives as an int
    expect(history.records.items.single.version, 2);
    expect(history.records.totalItems, 21);
    expect(history.totalCost, 1234.86);
    expect(history.nextService!.type, MaintenanceType.bodyWork);
    expect(history.nextService!.status, LicenceStatus.expiringSoon);
    expect(history.nextService!.dueDate, DateTime(2026, 12, 20));
  });

  test('create posts the record with plain dates and exact cents', () async {
    await repo((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/vehicles/3/maintenance');
      expect(req.body, contains('"cost":1234.56,'));
      expect(jsonDecode(req.body), {
        'serviceDate': '2026-11-02',
        'type': 'OIL_CHANGE',
        'cost': 1234.56,
        'vendor': 'Dhaka Motors',
        'notes': null,
        'nextServiceDue': '2027-02-02',
      });
      return json({}, 201);
    }).create(3, record);
  });

  test('update puts the version, delete addresses the record under its vehicle', () async {
    final seen = <String>[];
    final r = repo((req) async {
      seen.add('${req.method} ${req.url.path}');
      if (req.method == 'PUT') expect((jsonDecode(req.body) as Map)['version'], 4);
      return req.method == 'DELETE' ? http.Response('', 204) : json({}, 200);
    });
    await r.update(
        3,
        MaintenanceRecord(
            id: 7,
            serviceDate: record.serviceDate,
            type: record.type,
            cost: record.cost,
            vendor: record.vendor,
            version: 4));
    await r.delete(3, 7);

    expect(seen, ['PUT /api/vehicles/3/maintenance/7', 'DELETE /api/vehicles/3/maintenance/7']);
  });

  test('a refusal carries the server\'s words', () async {
    await expectLater(
      repo((_) async => json({
            'detail': 'Validation failed',
            'errors': {'serviceDate': 'Service date cannot be in the future'},
          }, 400)).create(3, record),
      throwsA(isA<DataException>().having((e) => e.message, 'message', 'Service date cannot be in the future')),
    );
  });

  test('money is grouped with two decimals', () {
    expect(formatMoney(0), '0.00');
    expect(formatMoney(999.5), '999.50');
    expect(formatMoney(1234567.5), '1,234,567.50');
    expect(formatMoney(9999999999.99), '9,999,999,999.99');
  });
}
