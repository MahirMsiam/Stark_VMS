import '../models/driver.dart';
import '../models/driver_query.dart';
import 'data_exception.dart';

export 'data_exception.dart';

/// Everything the screens need from driver storage. Failures are thrown as [DataException]s whose message is
/// safe to show users. Production: [ApiDriverRepository]. Tests: an in-memory fake.
abstract interface class DriverRepository {
  Future<DriverPage> search(DriverQuery query);

  /// Throws [DriverNotFoundException] if there is no such driver.
  Future<Driver> getById(int id);

  /// Throws [DuplicateLicenceException], [DriverValidationException].
  Future<Driver> create(Driver driver);

  /// Replaces all details (send the [Driver.version] you loaded).
  /// Throws [DuplicateLicenceException], [StaleDriverException], [DriverValidationException].
  Future<Driver> update(Driver driver);

  Future<void> delete(int id);
}

class DriverNotFoundException extends NotFoundException {
  const DriverNotFoundException() : super('This driver no longer exists.');
}

/// The store rejected some fields (HTTP 400). Keys are API field names: fullName, phone, licenceNumber, ...
class DriverValidationException extends DataException {
  const DriverValidationException(super.message, this.fieldErrors);

  final Map<String, String> fieldErrors;
}

/// The licence number is already registered (HTTP 409, code DUPLICATE_LICENCE_NUMBER).
class DuplicateLicenceException extends DataException {
  DuplicateLicenceException(this.licenceNumber) : super('$licenceNumber is already registered');

  final String licenceNumber;
}

/// Someone else saved this driver after it was loaded (HTTP 409, code STALE_VERSION).
class StaleDriverException extends DataException {
  StaleDriverException()
      : super('Someone else changed this driver while you were editing. Reload it to see the latest details.');
}
