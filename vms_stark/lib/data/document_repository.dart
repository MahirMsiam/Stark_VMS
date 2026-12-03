import 'dart:typed_data';

import '../models/vehicle_document.dart';
import 'file_access.dart';

export 'data_exception.dart';

/// A vehicle's documents. Failures are [DataException]s whose message is safe to show users.
abstract interface class DocumentRepository {
  /// All of them (at most 100), by type, newest expiry first.
  Future<List<VehicleDocument>> listOfVehicle(int vehicleId);

  Future<void> upload(int vehicleId, DocumentDraft document, PickedFile file);

  Future<Uint8List> download(int vehicleId, int documentId);

  Future<void> delete(int vehicleId, int documentId);
}
