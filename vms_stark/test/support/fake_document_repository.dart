import 'dart:typed_data';

import 'package:vms_stark/data/document_repository.dart';
import 'package:vms_stark/data/file_access.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/vehicle_document.dart';

/// In-memory [DocumentRepository] for widget tests. Orders, marks renewals and judges expiry the way the backend
/// does (vms-backend DocumentService).
class FakeDocumentRepository implements DocumentRepository {
  final _rows = <int, List<VehicleDocument>>{};
  final _files = <int, Uint8List>{};
  var _nextId = 1;

  /// How many uploads reached the repository.
  var uploads = 0;

  List<VehicleDocument> documentsOf(int vehicleId) => _rows[vehicleId] ?? const [];

  @override
  Future<List<VehicleDocument>> listOfVehicle(int vehicleId) async {
    final rows = documentsOf(vehicleId);
    final listed = [
      for (final d in rows)
        _copy(d,
            replaced: rows.any((other) => _replaces(other, d)),
            status: rows.any((other) => _replaces(other, d)) || d.expiryDate == null ? null : _status(d.expiryDate!)),
    ];
    return listed
      ..sort((a, b) {
        final byType = a.type.index.compareTo(b.type.index);
        if (byType != 0) return byType;
        if (a.expiryDate != b.expiryDate) {
          if (a.expiryDate == null) return 1;
          if (b.expiryDate == null) return -1;
          return b.expiryDate!.compareTo(a.expiryDate!);
        }
        return b.id.compareTo(a.id);
      });
  }

  static bool _replaces(VehicleDocument newer, VehicleDocument older) {
    if (identical(newer, older) || older.type == DocumentType.other || newer.type != older.type) return false;
    if (newer.expiryDate == null || older.expiryDate == null) return false;
    final byDate = newer.expiryDate!.compareTo(older.expiryDate!);
    return byDate > 0 || (byDate == 0 && newer.id > older.id);
  }

  static LicenceStatus _status(DateTime expiry) {
    final now = DateTime.now();
    final days = expiry.difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days < 0) return LicenceStatus.expired;
    return days <= 30 ? LicenceStatus.expiringSoon : LicenceStatus.valid;
  }

  @override
  Future<void> upload(int vehicleId, DocumentDraft document, PickedFile file) async {
    uploads++;
    final id = _nextId++;
    _files[id] = file.bytes;
    final number = document.documentNumber?.trim() ?? '';
    (_rows[vehicleId] ??= []).add(VehicleDocument(
      id: id,
      type: document.type,
      documentNumber: number.isEmpty ? null : number,
      issueDate: document.issueDate,
      expiryDate: document.expiryDate,
      fileName: file.name,
      sizeBytes: file.bytes.length,
      uploadedAt: DateTime.now().toUtc(),
    ));
  }

  @override
  Future<Uint8List> download(int vehicleId, int documentId) async {
    if (!documentsOf(vehicleId).any((d) => d.id == documentId)) throw DataException('Document $documentId not found');
    return _files[documentId]!;
  }

  @override
  Future<void> delete(int vehicleId, int documentId) async {
    _rows[vehicleId]?.removeWhere((d) => d.id == documentId);
    _files.remove(documentId);
  }

  static VehicleDocument _copy(VehicleDocument d, {required bool replaced, required LicenceStatus? status}) =>
      VehicleDocument(
        id: d.id,
        type: d.type,
        documentNumber: d.documentNumber,
        issueDate: d.issueDate,
        expiryDate: d.expiryDate,
        status: status,
        replaced: replaced,
        fileName: d.fileName,
        sizeBytes: d.sizeBytes,
        uploadedAt: d.uploadedAt,
      );
}
