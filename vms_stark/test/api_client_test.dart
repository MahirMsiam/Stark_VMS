import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';

/// File transfer and timeouts. JSON calls are covered by the repository tests.
void main() {
  http.Response problem(int status, String detail) =>
      http.Response(jsonEncode({'status': status, 'detail': detail}), status,
          headers: {'content-type': 'application/problem+json'});

  ApiClient client(MockClientHandler handler,
          {Duration timeout = const Duration(seconds: 5), void Function()? onUnauthorized}) =>
      ApiClient(
        baseUrl: 'http://api.test',
        httpClient: MockClient(handler),
        timeout: timeout,
        transferTimeout: const Duration(seconds: 5),
        authToken: () => 'jwt-abc',
        onUnauthorized: onUnauthorized,
      );

  test('waits long enough for a cold server by default', () {
    final api = ApiClient(baseUrl: 'http://api.test');
    expect(api.timeout, const Duration(seconds: 180)); // a cold start took 147 s (2026-12-03)
    expect(api.transferTimeout, const Duration(seconds: 240));
  });

  test('a server that never answers times out', () async {
    final api = client((_) => Completer<http.Response>().future, timeout: const Duration(milliseconds: 50));
    await expectLater(
        api.get('/api/vehicles'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('took too long'))
            .having((e) => e.statusCode, 'statusCode', isNull)));
  }, timeout: const Timeout(Duration(seconds: 5)));

  test('uploads get the longer transfer timeout', () async {
    final api = ApiClient(
      baseUrl: 'http://api.test',
      httpClient: MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return http.Response('{"id": 1}', 201);
      }),
      timeout: const Duration(milliseconds: 10),
      transferTimeout: const Duration(seconds: 5),
    );
    expect(await api.upload('/u', fields: {}, fileName: 'a.pdf', contentType: 'application/pdf',
        bytes: Uint8List.fromList([1])), {'id': 1});
  });

  test('upload sends multipart with the token, the fields and the file type', () async {
    final bytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0xFF, 0x00]);
    final created = await client((req) async {
      expect(req.method, 'POST');
      expect(req.url.toString(), 'http://api.test/api/vehicles/3/documents');
      expect(req.headers['Authorization'], 'Bearer jwt-abc');
      expect(req.headers['content-type'], startsWith('multipart/form-data; boundary='));
      final body = latin1.decode(req.bodyBytes);
      expect(body, contains('name="type"\r\n\r\nINSURANCE\r\n'));
      expect(
          body,
          contains('content-type: application/pdf\r\n'
              'content-disposition: form-data; name="file"; filename="scan.pdf"\r\n\r\n${latin1.decode(bytes)}\r\n'));
      return http.Response('{"id": 9}', 201);
    }).upload('/api/vehicles/3/documents',
        fields: {'type': 'INSURANCE'}, fileName: 'scan.pdf', contentType: 'application/pdf', bytes: bytes);
    expect(created, {'id': 9});
  });

  test('upload refusals carry the server message and code', () async {
    final tooBig = client((_) async => http.Response(
        jsonEncode({'status': 413, 'detail': 'The file must be 5 MB or smaller', 'code': 'FILE_TOO_LARGE'}), 413));
    await expectLater(
        tooBig.upload('/u', fields: {}, fileName: 'a.pdf', contentType: 'application/pdf', bytes: Uint8List(1)),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', 'The file must be 5 MB or smaller')
            .having((e) => e.code, 'code', 'FILE_TOO_LARGE')));
  });

  test('download returns the exact bytes', () async {
    final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x80]);
    final got = await client((req) async {
      expect(req.method, 'GET');
      expect(req.headers['Authorization'], 'Bearer jwt-abc');
      return http.Response.bytes(bytes, 200, headers: {'content-type': 'image/jpeg'});
    }).download('/api/vehicles/3/documents/9/file');
    expect(got, bytes);
  });

  test('a failed download carries the server message', () async {
    await expectLater(client((_) async => problem(404, 'Document 9 not found')).download('/f'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Document 9 not found')));
  });

  test('a rejected token on download signs out', () async {
    var signedOut = 0;
    await expectLater(client((_) async => problem(401, 'Please sign in'), onUnauthorized: () => signedOut++).download('/f'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)));
    expect(signedOut, 1);
  });
}
