import 'package:material_ui/material_ui.dart';

import '../data/document_repository.dart';
import '../data/file_access.dart';
import '../models/dates.dart';
import '../models/vehicle_document.dart';
import '../theme/app_theme.dart';
import 'error_banner.dart';

/// Uploads one document. The dialog uploads by itself and stays open if that fails, so the chosen file and what was
/// typed are kept. Returns true once uploaded, null if cancelled.
Future<bool?> showDocumentDialog(BuildContext context,
        {required DocumentRepository documents,
        required FileAccess files,
        required int vehicleId,
        required String vehicleNumber}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false, // a stray click must not throw away the form
      builder: (_) =>
          _DocumentDialog(documents: documents, files: files, vehicleId: vehicleId, vehicleNumber: vehicleNumber),
    );

class _DocumentDialog extends StatefulWidget {
  const _DocumentDialog(
      {required this.documents, required this.files, required this.vehicleId, required this.vehicleNumber});

  final DocumentRepository documents;
  final FileAccess files;
  final int vehicleId;
  final String vehicleNumber;

  @override
  State<_DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<_DocumentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _issueText = TextEditingController();
  final _expiryText = TextEditingController();
  DocumentType? _type;
  DateTime? _issue;
  DateTime? _expiry;
  PickedFile? _file;
  String? _fileError;
  bool _submitted = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_number, _issueText, _expiryText]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFile() async {
    final PickedFile? file;
    try {
      file = await widget.files.pick();
    } catch (_) {
      if (mounted) setState(() => _fileError = 'Could not read the file. Please try again.');
      return;
    }
    if (file == null || !mounted) return; // cancelled: keep what was chosen before
    setState(() {
      _file = file;
      _fileError = documentFileProblem(file!.name, file.bytes.length);
    });
  }

  Future<void> _pickIssue() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _issue ?? today,
      firstDate: DateTime(1980),
      lastDate: today,
      helpText: 'Issue date',
    );
    if (picked != null) _setIssue(picked);
  }

  Future<void> _pickExpiry() async {
    final first = _issue == null ? DateTime(2000) : DateUtils.addDaysToDate(_issue!, 1);
    final inAYear = DateUtils.addDaysToDate(DateUtils.dateOnly(DateTime.now()), 365);
    final current = _expiry ?? inAYear;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Expiry date',
    );
    if (picked != null) _setExpiry(picked);
  }

  void _setIssue(DateTime? date) => setState(() {
        _issue = date;
        _issueText.text = date == null ? '' : formatDate(date);
      });

  void _setExpiry(DateTime? date) => setState(() {
        _expiry = date;
        _expiryText.text = date == null ? '' : formatDate(date);
      });

  Future<void> _save() async {
    if (_saving) return;
    final file = _file;
    final fileProblem = file == null ? 'Choose a file' : documentFileProblem(file.name, file.bytes.length);
    final formOk = _formKey.currentState!.validate();
    if (!formOk || fileProblem != null) {
      setState(() {
        _submitted = true;
        _fileError = fileProblem;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.documents.upload(
        widget.vehicleId,
        DocumentDraft(type: _type!, documentNumber: _number.text.trim(), issueDate: _issue, expiryDate: _expiry),
        file!,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = userMessage(e);
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  /// A read-only date field with Clear and a calendar button.
  Widget _dateField(String label, TextEditingController text, DateTime? value, VoidCallback pick,
          void Function(DateTime?) set,
          {String? Function(String?)? validator}) =>
      TextFormField(
        controller: text,
        readOnly: true,
        onTap: pick,
        validator: validator,
        decoration: InputDecoration(
          labelText: '$label (optional)',
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (value != null)
                IconButton(
                    tooltip: 'Clear ${label.toLowerCase()}', icon: const Icon(Icons.clear), onPressed: () => set(null)),
              IconButton(
                  tooltip: 'Choose ${label.toLowerCase()}',
                  icon: const Icon(Icons.calendar_today_outlined),
                  onPressed: pick),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return AlertDialog(
      title: const Text('Upload a document'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('For vehicle ${widget.vehicleNumber}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
                const SizedBox(height: AppSpacing.md),
                if (_error != null) ...[ErrorBanner(message: _error!), const SizedBox(height: AppSpacing.md)],
                DropdownButtonFormField<DocumentType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [for (final t in DocumentType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                  onChanged: _saving ? null : (t) => setState(() => _type = t),
                  validator: (t) => t == null ? 'Choose the type' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                InputDecorator(
                  decoration: InputDecoration(
                      labelText: 'File (PDF, JPEG or PNG, up to 5 MB)', errorText: _fileError, errorMaxLines: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          file == null ? 'No file chosen' : '${file.name} (${formatFileSize(file.bytes.length)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _pickFile,
                        icon: const Icon(Icons.attach_file, size: 18),
                        label: const Text('Choose file'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _number,
                  decoration: const InputDecoration(labelText: 'Document number (optional)'),
                  validator: (v) =>
                      (v ?? '').trim().length > 50 ? 'Document number must be 50 characters or fewer' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                _dateField('Issue date', _issueText, _issue, _pickIssue, _setIssue),
                const SizedBox(height: AppSpacing.md),
                _dateField('Expiry date', _expiryText, _expiry, _pickExpiry, _setExpiry,
                    validator: (_) => _issue != null && _expiry != null && !_expiry!.isAfter(_issue!)
                        ? 'Expiry date must be after the issue date'
                        : null),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Uploading…' : 'Upload')),
      ],
    );
  }
}
