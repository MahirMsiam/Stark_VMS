import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_document_repository.dart';
import 'package:vms_stark/data/file_access.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/vehicle_document.dart';

/// Contract tests: requests and responses exactly as in vms-backend/API.md.
void main() {
  ApiDocumentRepository repo(MockClientHandler handler) =>
      ApiDocumentRepository(ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  test('list reads every field', () async {
    final docs = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/vehicles/3/documents');
      return http.Response(
          jsonEncode([
            {
              'id': 9,
              'type': 'TAX_TOKEN',
              'documentNumber': 'TT-1',
              'issueDate': '2026-01-01',
              'expiryDate': '2026-12-20',
              'status': 'EXPIRING_SOON',
              'replaced': false,
              'fileName': 'কর.pdf',
              'sizeBytes': 2048,
              'uploadedAt': '2026-12-03T18:30:00.123456789Z',
            },
            {
              'id': 8,
              'type': 'OTHER',
              'documentNumber': null,
              'issueDate': null,
              'expiryDate': null,
              'status': null,
              'replaced': true,
              'fileName': 'a.png',
              'sizeBytes': 10,
              'uploadedAt': '2026-12-01T00:00:00Z',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'});
    }).listOfVehicle(3);

    final first = docs.first;
    expect(first.id, 9);
    expect(first.type, DocumentType.taxToken);
    expect(first.documentNumber, 'TT-1');
    expect(first.issueDate, DateTime(2026, 1, 1));
    expect(first.expiryDate, DateTime(2026, 12, 20));
    expect(first.status, LicenceStatus.expiringSoon);
    expect(first.fileName, 'কর.pdf');
    expect(first.sizeBytes, 2048);
    expect(first.uploadedAt, DateTime.utc(2026, 12, 3, 18, 30, 0, 123, 456));
    expect(docs.last.status, isNull);
    expect(docs.last.replaced, isTrue);
    expect(docs.last.expiryDate, isNull);
  });

  test('upload sends the fields given and the type from the extension', () async {
    await repo((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/vehicles/3/documents');
      final body = latin1.decode(req.bodyBytes);
      expect(body, contains('name="type"\r\n\r\nROUTE_PERMIT\r\n'));
      expect(body, contains('name="expiryDate"\r\n\r\n2027-03-01\r\n'));
      expect(body, isNot(contains('documentNumber')));
      expect(body, isNot(contains('issueDate')));
      expect(body, contains('content-type: image/jpeg\r\ncontent-disposition: form-data; name="file"; filename="SCAN.JPG"'));
      return http.Response('{}', 201);
    }).upload(3, DocumentDraft(type: DocumentType.routePermit, documentNumber: '  ', expiryDate: DateTime(2027, 3, 1)),
        PickedFile('SCAN.JPG', Uint8List.fromList([0xFF, 0xD8, 0xFF])));
  });

  test('download and delete use the document address', () async {
    final calls = <String>[];
    final r = repo((req) async {
      calls.add('${req.method} ${req.url.path}');
      return req.method == 'GET' ? http.Response.bytes([1, 2], 200) : http.Response('', 204);
    });
    expect(await r.download(3, 9), [1, 2]);
    await r.delete(3, 9);
    expect(calls, ['GET /api/vehicles/3/documents/9/file', 'DELETE /api/vehicles/3/documents/9']);
  });
}
