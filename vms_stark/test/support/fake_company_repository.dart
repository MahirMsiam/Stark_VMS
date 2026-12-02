import 'package:vms_stark/data/company_repository.dart';

/// In-memory [CompanyRepository] for widget tests (test code only: the app uses the API).
class FakeCompanyRepository implements CompanyRepository {
  FakeCompanyRepository({List<String>? names}) : _names = names ?? sampleCompanies;

  final List<String> _names;

  @override
  Future<List<String>> getAll() async => List.unmodifiable(_names);
}

/// The companies the backend seeds (migration V6).
const sampleCompanies = ['Stark Construction', 'Stark Energy', 'Stark Logistics', 'Stark Motors'];
