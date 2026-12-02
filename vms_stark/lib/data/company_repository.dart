import 'data_exception.dart';

export 'data_exception.dart';

/// The companies a vehicle can belong to. The backend owns the list (and rejects anything else),
/// so the register form never hard-codes company names.
abstract interface class CompanyRepository {
  /// Company names, sorted. Throws [DataException] when the list cannot be loaded.
  Future<List<String>> getAll();
}
