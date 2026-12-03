import 'driver.dart';

/// Values match the backend's DocumentType (TAX_TOKEN, ...).
enum DocumentType {
  registration('Registration'),
  taxToken('Tax token'),
  insurance('Insurance'),
  fitness('Fitness'),
  routePermit('Route permit'),
  other('Other');

  const DocumentType(this.label);
  final String label;
}

/// One stored document of a vehicle, as the server lists it. The file itself is fetched only on download.
class VehicleDocument {
  const VehicleDocument({
    required this.id,
    required this.type,
    this.documentNumber,
    this.issueDate,
    this.expiryDate,
    this.status,
    this.replaced = false,
    required this.fileName,
    required this.sizeBytes,
    required this.uploadedAt,
  });

  final int id;
  final DocumentType type;
  final String? documentNumber;

  /// Dates only.
  final DateTime? issueDate;
  final DateTime? expiryDate;

  /// Null when there is no expiry date or the document was [replaced].
  final LicenceStatus? status;

  /// A newer document of the same type (a renewal) supersedes this one.
  final bool replaced;
  final String fileName;
  final int sizeBytes;
  final DateTime uploadedAt;
}

/// What is sent with a new file. Every field but [type] is optional.
class DocumentDraft {
  const DocumentDraft({required this.type, this.documentNumber, this.issueDate, this.expiryDate});

  final DocumentType type;
  final String? documentNumber;
  final DateTime? issueDate;
  final DateTime? expiryDate;
}

/// The largest file the server accepts: 5 MB (5 MiB).
const maxDocumentBytes = 5 * 1024 * 1024;

const _allowedExtensions = {'pdf', 'jpg', 'jpeg', 'png'};

/// Null when a file with this [name] and [size] may be uploaded, otherwise why not. The same rules as the server,
/// which also checks the file's contents, so this only saves sending a file that would be refused.
String? documentFileProblem(String name, int size) {
  final dot = name.lastIndexOf('.');
  if (dot < 0 || !_allowedExtensions.contains(name.substring(dot + 1).toLowerCase())) {
    return 'Only PDF, JPEG and PNG files are allowed';
  }
  if (size == 0) return 'The file is empty';
  return size > maxDocumentBytes ? 'The file must be 5 MB or smaller' : null;
}

/// For people: "13 bytes", "240 KB", "4.8 MB".
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes bytes';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
