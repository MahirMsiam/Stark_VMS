import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_dashboard_repository.dart';
import 'package:vms_stark/data/data_exception.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/maintenance.dart';
import 'package:vms_stark/models/vehicle.dart';
import 'package:vms_stark/models/vehicle_document.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  ApiDashboardRepository repo(MockClientHandler handler) =>
      ApiDashboardRepository(ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  http.Response json(Object body, int status) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  Map<String, Object?> event({String? actor, String? vehicleNumber}) => {
        'id': 9,
        'occurredAt': '2026-12-03T06:05:00.123456789Z',
        'actor': ?actor, // left out when null, as the API does
        'action': 'DOWNLOAD',
        'entity': 'document',
        'entityId': 4,
        'vehicleId': 3,
        'vehicleNumber': ?vehicleNumber,
      };

  test('load reads every part of the dashboard', () async {
    final d = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/dashboard');
      return json({
        'vehicles': {
          'total': 3,
          'byStatus': {'ACTIVE': 2, 'MAINTENANCE': 0, 'INACTIVE': 1}
        },
        'documents': {
          'expired': 1,
          'expiringSoon': 4,
          'items': [
            {
              'vehicleId': 3,
              'vehicleNumber': 'DHA-1',
              'documentId': 4,
              'type': 'TAX_TOKEN',
              'expiryDate': '2026-11-30',
              'status': 'EXPIRED'
            }
          ]
        },
        'licences': {
          'expired': 0,
          'expiringSoon': 1,
          'items': [
            {'driverId': 6, 'fullName': 'Rahim Uddin', 'licenceExpiry': '2026-12-20', 'status': 'EXPIRING_SOON'}
          ]
        },
        'services': {
          'expired': 2,
          'expiringSoon': 0,
          'items': [
            {
              'vehicleId': 3,
              'vehicleNumber': 'DHA-1',
              'recordId': 8,
              'type': 'OIL_CHANGE',
              'dueDate': '2026-11-01',
              'status': 'EXPIRED'
            }
          ]
        },
        'costByMonth': [
          for (final m in ['2026-07', '2026-08', '2026-09', '2026-10', '2026-11'])
            {'month': m, 'total': 0.00},
          {'month': '2026-12', 'total': 1234.5}
        ],
        'recentActivity': [event(vehicleNumber: 'DHA-1')],
      }, 200);
    }).load();

    expect(d.vehicles.total, 3);
    expect(d.vehicles.byStatus[VehicleStatus.inactive], 1);
    expect(d.documents.expired, 1);
    expect(d.documents.expiringSoon, 4);
    expect(d.documents.items.single.type, DocumentType.taxToken);
    expect(d.documents.items.single.expiryDate, DateTime(2026, 11, 30));
    expect(d.documents.items.single.status, LicenceStatus.expired);
    expect(d.licences.items.single.fullName, 'Rahim Uddin');
    expect(d.licences.items.single.driverId, 6);
    expect(d.services.expired, 2);
    expect(d.services.items.single.type, MaintenanceType.oilChange);
    expect(d.services.items.single.recordId, 8);
    expect(d.costByMonth, hasLength(6));
    expect(d.costByMonth.first.month, DateTime(2026, 7));
    expect(d.costByMonth.first.total, 0.0);
    expect(d.costByMonth.last.total, 1234.5);
    final e = d.recentActivity.single;
    expect(e.actor, isNull); // viewers get no actor
    expect(e.action, 'DOWNLOAD');
    expect(e.entity, 'document');
    expect(e.entityId, 4);
    expect(e.vehicleId, 3);
    expect(e.vehicleNumber, 'DHA-1');
    expect(e.occurredAt, DateTime.utc(2026, 12, 3, 6, 5, 0, 123, 456));
  });

  test('vehicleActivity asks for one page and reads it', () async {
    final page = await repo((req) async {
      expect(req.url.path, '/api/vehicles/7/activity');
      expect(req.url.queryParameters, {'page': '1', 'size': '20'});
      return json({
        'items': [event(actor: 'admin@stark.local')],
        'page': 1,
        'size': 20,
        'totalItems': 21,
        'totalPages': 2,
      }, 200);
    }).vehicleActivity(7, page: 1);

    expect(page.items.single.actor, 'admin@stark.local');
    expect(page.items.single.vehicleNumber, isNull); // deleted vehicle
    expect(page.totalItems, 21);
    expect(page.totalPages, 2);
  });

  test('a server failure arrives as a DataException', () async {
    expect(repo((_) async => json({'detail': 'boom'}, 500)).load(), throwsA(isA<DataException>()));
  });
}
