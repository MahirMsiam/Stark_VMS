import 'dart:typed_data';

import '../models/dates.dart';
import '../models/driver.dart';
import '../models/vehicle_document.dart';
import 'api_client.dart';
import 'document_repository.dart';
import 'file_access.dart';
import 'json_enums.dart';

/// [DocumentRepository] backed by the Spring Boot API (contract: vms-backend/API.md).
class ApiDocumentRepository implements DocumentRepository {
  ApiDocumentRepository(this._api);

  final ApiClient _api;

  static String _path(int vehicleId) => '/api/vehicles/$vehicleId/documents';

  /// The type the server expects for each allowed extension. The server checks the file's bytes as well.
  static const _types = {'pdf': 'application/pdf', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png'};

  @override
  Future<List<VehicleDocument>> listOfVehicle(int vehicleId) async =>
      (await _api.get(_path(vehicleId)) as List<dynamic>).map((d) => _from(d as Map<String, dynamic>)).toList();

  @override
  Future<void> upload(int vehicleId, DocumentDraft document, PickedFile file) {
    final number = document.documentNumber?.trim() ?? '';
    return _api.upload(
      _path(vehicleId),
      fields: {
        'type': apiName(document.type),
        if (number.isNotEmpty) 'documentNumber': number,
        if (document.issueDate != null) 'issueDate': isoDate(document.issueDate!),
        if (document.expiryDate != null) 'expiryDate': isoDate(document.expiryDate!),
      },
      fileName: file.name,
      contentType: _types[file.name.split('.').last.toLowerCase()] ?? 'application/octet-stream',
      bytes: file.bytes,
    );
  }

  @override
  Future<Uint8List> download(int vehicleId, int documentId) => _api.download('${_path(vehicleId)}/$documentId/file');

  @override
  Future<void> delete(int vehicleId, int documentId) => _api.delete('${_path(vehicleId)}/$documentId');

  static DateTime? _date(Object? json) => json == null ? null : parseIsoDate(json as String);

  static VehicleDocument _from(Map<String, dynamic> json) => VehicleDocument(
        id: json['id'] as int,
        type: parseEnum(DocumentType.values, json['type']),
        documentNumber: json['documentNumber'] as String?,
        issueDate: _date(json['issueDate']),
        expiryDate: _date(json['expiryDate']),
        status: json['status'] == null ? null : parseEnum(LicenceStatus.values, json['status']),
        replaced: json['replaced'] as bool,
        fileName: json['fileName'] as String,
        sizeBytes: json['sizeBytes'] as int,
        uploadedAt: parseInstant(json['uploadedAt'] as String),
      );
}
