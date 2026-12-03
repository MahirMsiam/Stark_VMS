import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_assignment_repository.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/assignment_repository.dart';
import 'package:vms_stark/data/vehicle_repository.dart';
import 'package:vms_stark/models/vehicle.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  const vehicleJson = {
    'id': 3,
    'vehicleNumber': 'DHAKA METRO-GA-11-2345',
    'company': 'Stark Logistics',
    'type': 'TRUCK',
    'brand': 'Tata',
    'model': 'LPT 1613',
    'status': 'ACTIVE',
    'version': 5,
    'driver': {'id': 9, 'fullName': 'Rahim Uddin'},
  };

  ApiAssignmentRepository repo(MockClientHandler handler) =>
      ApiAssignmentRepository(ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  http.Response json(Object body, int status) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  test('assign puts the driver id and the vehicle version, and returns the vehicle with its driver', () async {
    final vehicle = await repo((req) async {
      expect(req.method, 'PUT');
      expect(req.url.path, '/api/vehicles/3/driver');
      expect(jsonDecode(req.body), {'driverId': 9, 'vehicleVersion': 4});
      return json(vehicleJson, 200);
    }).assign(vehicleId: 3, driverId: 9, vehicleVersion: 4);

    expect(vehicle.version, 5);
    expect(vehicle.driver?.id, 9);
    expect(vehicle.driver?.fullName, 'Rahim Uddin');
  });

  test('unassign deletes with the vehicle version in the query and returns a vehicle without a driver', () async {
    final vehicle = await repo((req) async {
      expect(req.method, 'DELETE');
      expect(req.url.path, '/api/vehicles/3/driver');
      expect(req.url.queryParameters, {'vehicleVersion': '5'});
      return json({...vehicleJson, 'driver': null, 'version': 6}, 200);
    }).unassign(vehicleId: 3, vehicleVersion: 5);

    expect(vehicle.driver, isNull);
    expect(vehicle.version, 6);
  });

  test('a 409 refusal carries the backend message, whatever its code', () async {
    for (final code in [
      'DRIVER_ALREADY_ASSIGNED',
      'DRIVER_NOT_ASSIGNABLE',
      'VEHICLE_NOT_ASSIGNABLE',
    ]) {
      final r = repo((_) async => json({'status': 409, 'code': code, 'detail': 'Karim Mia already drives vehicle X.'}, 409));
      await expectLater(
          r.assign(vehicleId: 3, driverId: 9, vehicleVersion: 4),
          throwsA(isA<AssignmentRefusedException>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.message, 'message', 'Karim Mia already drives vehicle X.')));
    }
  });

  test('409 STALE_VERSION becomes the vehicle stale error, not a refusal', () async {
    final r = repo((_) async => json({'status': 409, 'code': 'STALE_VERSION', 'detail': 'x'}, 409));
    await expectLater(r.assign(vehicleId: 3, driverId: 9, vehicleVersion: 1), throwsA(isA<StaleVehicleException>()));
    await expectLater(r.unassign(vehicleId: 3, vehicleVersion: 1), throwsA(isA<StaleVehicleException>()));
  });

  test('history of a vehicle reads the page, with UTC instants and an open row', () async {
    final page = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/vehicles/3/assignments');
      expect(req.url.queryParameters, {'page': '0', 'size': '20'});
      return json({
        'items': [
          {
            'id': 2,
            'vehicleId': 3,
            'vehicleNumber': 'DHAKA METRO-GA-11-2345',
            'driverId': 9,
            'driverName': 'Rahim Uddin',
            // Java can send more than microseconds; the app must still read it.
            'assignedAt': '2026-12-03T06:00:00.123456789Z',
            'endedAt': null,
            'assignedBy': 'admin@starkgroup.com',
            'endedBy': null,
          },
          {
            'id': 1,
            'vehicleId': 3,
            'vehicleNumber': 'DHAKA METRO-GA-11-2345',
            'driverId': 8,
            'driverName': 'Karim Mia',
            'assignedAt': '2026-12-01T04:00:00Z',
            'endedAt': '2026-12-03T06:00:00Z',
            'assignedBy': 'admin@starkgroup.com',
            'endedBy': 'admin@starkgroup.com',
          },
        ],
        'page': 0,
        'size': 20,
        'totalItems': 2,
        'totalPages': 1,
      }, 200);
    }).historyOfVehicle(3);

    expect(page.items.first.endedAt, isNull);
    expect(page.items.first.isCurrent, isTrue);
    expect(page.items.first.assignedAt.toUtc(), DateTime.utc(2026, 12, 3, 6, 0, 0, 123, 456));
    expect(page.items.last.endedAt!.toUtc(), DateTime.utc(2026, 12, 3, 6));
    expect(page.items.last.driverName, 'Karim Mia');
    expect(page.totalItems, 2);
  });

  test('history of a driver asks for the driver endpoint and the requested page', () async {
    await repo((req) async {
      expect(req.url.path, '/api/drivers/9/assignments');
      expect(req.url.queryParameters, {'page': '2', 'size': '20'});
      return json({'items': [], 'page': 2, 'size': 20, 'totalItems': 0, 'totalPages': 0}, 200);
    }).historyOfDriver(9, page: 2);
  });

  test('vehicle json without a driver key still maps (older responses)', () async {
    final v = await repo((_) async => json({...vehicleJson}..remove('driver'), 200)).assign(vehicleId: 3, driverId: 9, vehicleVersion: 4);
    expect(v.driver, isNull);
    expect(v, isA<Vehicle>());
  });
}
