/// A data failure with a [message] that is safe and helpful to show users.
/// Screens catch this type only — they never see HTTP status codes or JSON.
class DataException implements Exception {
  const DataException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The thing asked for does not exist (any more). Pages that load one record by id show "not found" for this.
class NotFoundException extends DataException {
  const NotFoundException(super.message);
}

/// The text to show users for any error: friendly for [DataException], generic otherwise.
String userMessage(Object error) =>
    error is DataException ? error.message : 'Something unexpected happened. Please try again.';
