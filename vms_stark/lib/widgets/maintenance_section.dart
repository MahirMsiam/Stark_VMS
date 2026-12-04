import 'package:material_ui/material_ui.dart';

import '../data/maintenance_repository.dart';
import '../models/dates.dart';
import '../models/maintenance.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import 'confirm_dialog.dart';
import 'maintenance_dialog.dart';
import 'pager_bar.dart';
import 'service_due_badge.dart';

/// The Maintenance card of a vehicle's page: total cost, next service, the history, and add / edit / delete.
class MaintenanceSection extends StatefulWidget {
  const MaintenanceSection({
    super.key,
    required this.maintenance,
    required this.vehicle,
    required this.onSetToMaintenance,
    this.onChanged,
  });

  final MaintenanceRepository maintenance;
  final Vehicle vehicle;

  /// Called after a record was added with "Set vehicle to Maintenance" ticked. The page owns the vehicle, so it
  /// makes that change (an ordinary vehicle update).
  final Future<void> Function() onSetToMaintenance;

  /// Called after the dialog closes or a record is deleted (changes are recorded in the vehicle's activity).
  final VoidCallback? onChanged;

  @override
  State<MaintenanceSection> createState() => _MaintenanceSectionState();
}

class _MaintenanceSectionState extends State<MaintenanceSection> {
  MaintenanceHistory? _history;
  String? _error;
  bool _loading = false;
  int _requestNumber = 0; // a late answer to an older request is dropped

  int get _vehicleId => widget.vehicle.id!;

  @override
  void initState() {
    super.initState();
    _go(0);
  }

  Future<void> _go(int page) async {
    final request = ++_requestNumber;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.maintenance.historyOfVehicle(_vehicleId, page: page);
      if (!mounted || request != _requestNumber) return;
      // The last row of the last page was deleted: show the page before.
      if (result.records.items.isEmpty && page > 0) return await _go(page - 1);
      setState(() {
        _history = result;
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

  Future<void> _open([MaintenanceRecord? record]) async {
    final setToMaintenance = await showMaintenanceDialog(
      context,
      maintenance: widget.maintenance,
      vehicleId: _vehicleId,
      vehicleNumber: widget.vehicle.vehicleNumber,
      record: record,
      offerStatusChange: record == null && widget.vehicle.status == VehicleStatus.active,
    );
    if (!mounted) return;
    // Reload even after Cancel: a refused save may mean someone else changed the records.
    widget.onChanged?.call();
    await _go(record == null ? 0 : _history?.records.page ?? 0);
    if (!mounted || setToMaintenance == null) return;
    if (setToMaintenance) {
      await widget.onSetToMaintenance();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Maintenance record saved')));
    }
  }

  Future<void> _delete(MaintenanceRecord record) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete maintenance record?',
      message: 'The ${record.type.label.toLowerCase()} of ${formatDate(record.serviceDate)} '
          '(BDT ${formatMoney(record.cost)}) will be permanently removed.',
      confirmLabel: 'Delete record',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.maintenance.delete(_vehicleId, record.id!);
      messenger.showSnackBar(const SnackBar(content: Text('Maintenance record deleted')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete the record. ${userMessage(e)}')));
    }
    widget.onChanged?.call();
    if (mounted) await _go(_history?.records.page ?? 0);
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
                Semantics(header: true, child: Text('Maintenance', style: text.titleMedium)),
                FilledButton.icon(
                  onPressed: () => _open(),
                  icon: const Icon(Icons.build_outlined, size: 18),
                  label: const Text('Add record'),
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
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppTheme.slate);
    final history = _history;
    if (_error != null) {
      return [
        Row(children: [
          Expanded(child: Text('Could not load the maintenance history. $_error')),
          TextButton(onPressed: () => _go(history?.records.page ?? 0), child: const Text('Try again')),
        ]),
      ];
    }
    if (history == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading maintenance history')),
        ),
      ];
    }
    final page = history.records;
    if (page.items.isEmpty) return [Text('No maintenance recorded yet', style: muted)];
    final next = history.nextService;
    return [
      Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Total cost: BDT ${formatMoney(history.totalCost)}', style: text.titleSmall),
          if (next == null)
            Text('No service scheduled', style: muted)
          else
            Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Next service: ${next.type.label}, ${formatDate(next.dueDate)}', style: text.bodyMedium),
                ServiceDueBadge(status: next.status),
              ],
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      // The old rows stay while a newer answer loads; this thin bar says they may be out of date.
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 28,
          columns: const [
            DataColumn(label: Text('DATE')),
            DataColumn(label: Text('TYPE')),
            DataColumn(label: Text('COST (BDT)'), numeric: true),
            DataColumn(label: Text('WORKSHOP')),
            DataColumn(label: Text('NOTES')),
            DataColumn(label: Text('NEXT DUE')),
            DataColumn(label: Text('ACTIONS')),
          ],
          rows: [
            for (final r in page.items)
              DataRow(cells: [
                DataCell(Text(formatDate(r.serviceDate))),
                DataCell(Text(r.type.label)),
                DataCell(Text(formatMoney(r.cost))),
                DataCell(Text(r.vendor)),
                DataCell(r.notes == null
                    ? const Text('—')
                    : Tooltip(
                        message: r.notes!,
                        excludeFromSemantics: true, // the cell text already carries the whole note
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(r.notes!, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      )),
                DataCell(Text(r.nextServiceDue == null ? '—' : formatDate(r.nextServiceDue!))),
                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Edit ${r.type.label} of ${formatDate(r.serviceDate)}',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _open(r),
                  ),
                  IconButton(
                    tooltip: 'Delete ${r.type.label} of ${formatDate(r.serviceDate)}',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => _delete(r),
                  ),
                ])),
              ]),
          ],
        ),
      ),
      if (page.totalPages > 1) ...[
        const Divider(),
        PagerBar(page: page, noun: 'records', busy: _loading, onPage: _go),
      ],
    ];
  }
}
