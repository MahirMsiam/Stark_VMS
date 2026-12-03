import 'package:material_ui/material_ui.dart';

import '../data/maintenance_repository.dart';
import '../models/dates.dart';
import '../models/maintenance.dart';
import '../theme/app_theme.dart';
import 'error_banner.dart';

/// Adds a maintenance record, or edits [record]. The dialog saves by itself and stays open if that fails, so nothing
/// typed is lost. Returns null if cancelled, otherwise whether the admin ticked "Set vehicle to Maintenance"
/// (offered only when [offerStatusChange]).
Future<bool?> showMaintenanceDialog(BuildContext context,
        {required MaintenanceRepository maintenance,
        required int vehicleId,
        required String vehicleNumber,
        MaintenanceRecord? record,
        bool offerStatusChange = false}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false, // a stray click must not throw away the form
      builder: (_) => _MaintenanceDialog(
        maintenance: maintenance,
        vehicleId: vehicleId,
        vehicleNumber: vehicleNumber,
        record: record,
        offerStatusChange: offerStatusChange,
      ),
    );

class _MaintenanceDialog extends StatefulWidget {
  const _MaintenanceDialog({
    required this.maintenance,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.record,
    required this.offerStatusChange,
  });

  final MaintenanceRepository maintenance;
  final int vehicleId;
  final String vehicleNumber;
  final MaintenanceRecord? record;
  final bool offerStatusChange;

  @override
  State<_MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<_MaintenanceDialog> {
  /// Same limits as the backend: 10 digits and 2 decimals.
  static final _costPattern = RegExp(r'^\d{1,10}(\.\d{1,2})?$');

  final _formKey = GlobalKey<FormState>();
  late DateTime _serviceDate = widget.record?.serviceDate ?? DateUtils.dateOnly(DateTime.now());
  late DateTime? _nextDue = widget.record?.nextServiceDue;
  late MaintenanceType? _type = widget.record?.type;
  late final _serviceDateText = TextEditingController(text: formatDate(_serviceDate));
  late final _nextDueText = TextEditingController(text: _nextDue == null ? '' : formatDate(_nextDue!));
  late final _cost = TextEditingController(text: widget.record?.cost.toStringAsFixed(2));
  late final _vendor = TextEditingController(text: widget.record?.vendor);
  late final _notes = TextEditingController(text: widget.record?.notes);
  bool _setToMaintenance = false;
  bool _submitted = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.record != null;

  @override
  void dispose() {
    for (final c in [_serviceDateText, _nextDueText, _cost, _vendor, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickServiceDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _serviceDate.isAfter(today) ? today : _serviceDate,
      firstDate: DateTime(2000),
      lastDate: today,
      helpText: 'Service date',
    );
    if (picked == null) return;
    setState(() {
      _serviceDate = picked;
      _serviceDateText.text = formatDate(picked);
    });
  }

  Future<void> _pickNextDue() async {
    final first = DateUtils.addDaysToDate(_serviceDate, 1);
    final current = _nextDue;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(first) ? current : DateUtils.addDaysToDate(_serviceDate, 90),
      firstDate: first,
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Next service due',
    );
    if (picked == null) return;
    setState(() {
      _nextDue = picked;
      _nextDueText.text = formatDate(picked);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _submitted = true);
      return;
    }
    final record = MaintenanceRecord(
      id: widget.record?.id,
      serviceDate: _serviceDate,
      type: _type!,
      cost: double.parse(_cost.text.trim()),
      vendor: _vendor.text.trim(),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      nextServiceDue: _nextDue,
      version: widget.record?.version,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await (_isEdit
          ? widget.maintenance.update(widget.vehicleId, record)
          : widget.maintenance.create(widget.vehicleId, record));
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = userMessage(e);
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context, _setToMaintenance);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit maintenance record' : 'Add maintenance record'),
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
                TextFormField(
                  controller: _serviceDateText,
                  readOnly: true,
                  onTap: _pickServiceDate,
                  decoration: InputDecoration(
                    labelText: 'Service date',
                    suffixIcon: IconButton(
                      tooltip: 'Choose service date',
                      icon: const Icon(Icons.calendar_today_outlined),
                      onPressed: _pickServiceDate,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<MaintenanceType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [for (final t in MaintenanceType.values) DropdownMenuItem(value: t, child: Text(t.label))],
                  onChanged: (t) => setState(() => _type = t),
                  validator: (t) => t == null ? 'Choose the type' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Cost (BDT)'),
                  validator: (v) => _costPattern.hasMatch((v ?? '').trim())
                      ? null
                      : 'Enter an amount such as 1500 or 1500.50',
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _vendor,
                  decoration: const InputDecoration(labelText: 'Workshop or vendor'),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (value.isEmpty) return 'Enter the workshop or vendor';
                    return value.length > 100 ? 'Workshop or vendor must be 100 characters or fewer' : null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Notes (optional)'),
                  validator: (v) =>
                      (v ?? '').trim().length > 1000 ? 'Notes must be 1000 characters or fewer' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _nextDueText,
                  readOnly: true,
                  onTap: _pickNextDue,
                  decoration: InputDecoration(
                    labelText: 'Next service due (optional)',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_nextDue != null)
                          IconButton(
                            tooltip: 'Clear next service date',
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() {
                              _nextDue = null;
                              _nextDueText.clear();
                            }),
                          ),
                        IconButton(
                          tooltip: 'Choose next service date',
                          icon: const Icon(Icons.calendar_today_outlined),
                          onPressed: _pickNextDue,
                        ),
                      ],
                    ),
                  ),
                  validator: (_) => _nextDue != null && !_nextDue!.isAfter(_serviceDate)
                      ? 'Next service must be after the service date'
                      : null,
                ),
                if (widget.offerStatusChange)
                  CheckboxListTile(
                    value: _setToMaintenance,
                    onChanged: _saving ? null : (v) => setState(() => _setToMaintenance = v ?? false),
                    title: const Text('Set vehicle to Maintenance'),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save record')),
      ],
    );
  }
}
