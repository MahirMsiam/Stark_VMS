import 'package:material_ui/material_ui.dart';

import '../data/document_repository.dart';
import '../data/file_access.dart';
import '../models/dates.dart';
import '../models/vehicle.dart';
import '../models/vehicle_document.dart';
import '../theme/app_theme.dart';
import 'confirm_dialog.dart';
import 'document_badge.dart';
import 'document_dialog.dart';

/// The Documents card of a vehicle's page: every document with its expiry state, upload, download and delete.
class DocumentsSection extends StatefulWidget {
  const DocumentsSection(
      {super.key, required this.documents, required this.files, required this.vehicle, this.onChanged});

  final DocumentRepository documents;
  final FileAccess files;
  final Vehicle vehicle;

  /// Called after an upload, download or delete (each one is recorded in the vehicle's activity).
  final VoidCallback? onChanged;

  @override
  State<DocumentsSection> createState() => _DocumentsSectionState();
}

class _DocumentsSectionState extends State<DocumentsSection> {
  List<VehicleDocument>? _documents;
  String? _error;
  bool _loading = false;
  int _requestNumber = 0; // a late answer to an older request is dropped
  final _downloading = <int>{};

  int get _vehicleId => widget.vehicle.id!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_requestNumber;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.documents.listOfVehicle(_vehicleId);
      if (!mounted || request != _requestNumber) return;
      setState(() {
        _documents = result;
        _loading = false;
      });
    } catch (e) {
      if (mounted && request == _requestNumber) {
        setState(() {
          _error = userMessage(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _upload() async {
    final uploaded = await showDocumentDialog(context,
        documents: widget.documents,
        files: widget.files,
        vehicleId: _vehicleId,
        vehicleNumber: widget.vehicle.vehicleNumber);
    if (uploaded != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document uploaded')));
    widget.onChanged?.call();
    await _load();
  }

  Future<void> _download(VehicleDocument d) async {
    if (_downloading.contains(d.id)) return;
    setState(() => _downloading.add(d.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      widget.files.save(d.fileName, await widget.documents.download(_vehicleId, d.id));
      widget.onChanged?.call();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not download the document. ${userMessage(e)}')));
    } finally {
      if (mounted) setState(() => _downloading.remove(d.id));
    }
  }

  Future<void> _delete(VehicleDocument d) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete document?',
      message: 'The ${d.type.label.toLowerCase()} document "${d.fileName}" will be permanently removed.',
      confirmLabel: 'Delete document',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.documents.delete(_vehicleId, d.id);
      messenger.showSnackBar(const SnackBar(content: Text('Document deleted')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete the document. ${userMessage(e)}')));
    }
    widget.onChanged?.call();
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Semantics(header: true, child: Text('Documents', style: text.titleMedium)),
                FilledButton.icon(
                  onPressed: _upload,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Upload document'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ..._body(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate);
    final documents = _documents;
    if (_error != null) {
      return [
        Row(children: [
          Expanded(child: Text('Could not load the documents. $_error')),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      ];
    }
    if (documents == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading documents')),
        ),
      ];
    }
    if (documents.isEmpty) return [Text('No documents uploaded yet', style: muted)];
    String date(DateTime? d) => d == null ? '—' : formatDate(d);
    return [
      // The old rows stay while a newer answer loads; this thin bar says they may be out of date.
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 28,
          columns: const [
            DataColumn(label: Text('TYPE')),
            DataColumn(label: Text('NUMBER')),
            DataColumn(label: Text('ISSUED')),
            DataColumn(label: Text('EXPIRES')),
            DataColumn(label: Text('STATUS')),
            DataColumn(label: Text('FILE')),
            DataColumn(label: Text('SIZE'), numeric: true),
            DataColumn(label: Text('ACTIONS')),
          ],
          rows: [
            for (final d in documents)
              DataRow(cells: [
                DataCell(Text(d.type.label)),
                DataCell(Text(d.documentNumber ?? '—')),
                DataCell(Text(date(d.issueDate))),
                DataCell(Text(date(d.expiryDate))),
                DataCell(DocumentBadge(document: d)),
                DataCell(Tooltip(
                  message: d.fileName,
                  excludeFromSemantics: true, // the cell text already carries the whole name
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(d.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                )),
                DataCell(Text(formatFileSize(d.sizeBytes))),
                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Download ${d.type.label} (${d.fileName})',
                    icon: _downloading.contains(d.id)
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.download_outlined, size: 18),
                    onPressed: _downloading.contains(d.id) ? null : () => _download(d),
                  ),
                  IconButton(
                    tooltip: 'Delete ${d.type.label} (${d.fileName})',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => _delete(d),
                  ),
                ])),
              ]),
          ],
        ),
      ),
    ];
  }
}
