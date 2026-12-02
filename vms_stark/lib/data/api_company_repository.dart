import 'api_client.dart';
import 'company_repository.dart';

/// [CompanyRepository] backed by `GET /api/companies` (contract: vms-backend/API.md).
class ApiCompanyRepository implements CompanyRepository {
  ApiCompanyRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<String>> getAll() async {
    final json = await _api.get('/api/companies') as List<dynamic>;
    return json.map((name) => name as String).toList();
  }
}
