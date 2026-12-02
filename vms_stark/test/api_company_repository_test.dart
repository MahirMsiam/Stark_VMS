import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vms_stark/data/api_client.dart';
import 'package:vms_stark/data/api_company_repository.dart';

void main() {
  ApiCompanyRepository repo(MockClientHandler handler) => ApiCompanyRepository(
      ApiClient(baseUrl: 'http://api.test/', httpClient: MockClient(handler)));

  test('getAll reads the company names from GET /api/companies', () async {
    final names = await repo((req) async {
      expect(req.method, 'GET');
      expect(req.url.toString(), 'http://api.test/api/companies');
      return http.Response(jsonEncode(['Stark Energy', 'Stark Motors']), 200,
          headers: {'content-type': 'application/json'});
    }).getAll();

    expect(names, ['Stark Energy', 'Stark Motors']);
  });

  test('an unreachable server becomes a readable error', () async {
    final r = repo((_) async => throw http.ClientException('offline'));
    await expectLater(r.getAll(), throwsA(isA<ApiException>()));
  });
}
