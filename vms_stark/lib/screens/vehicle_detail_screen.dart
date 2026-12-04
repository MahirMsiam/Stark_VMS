import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/assignment_repository.dart';
import '../data/dashboard_repository.dart';
import '../data/driver_repository.dart';
import '../data/document_repository.dart';
import '../data/file_access.dart';
import '../data/maintenance_repository.dart';
import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/assign_driver_dialog.dart';
import '../widgets/activity_section.dart';
import '../widgets/assignment_history.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/detail_field.dart';
import '../widgets/documents_section.dart';
import '../widgets/maintenance_section.dart';
import '../widgets/page_header.dart';
import '../widgets/record_loader.dart';
import '../widgets/responsive_grid.dart';
import '../widgets/vehicle_badges.dart';

/// One vehicle's page (`/vehicles/{id}`): its details, its driver (assign, change, unassign) and the assignment
/// history, its maintenance and its documents, with Edit and Delete. Loads by id, so it works after a refresh.
class VehicleDetailScreen extends StatelessWidget {
  const VehicleDetailScreen({
    super.key,
    required this.vehicles,
    required this.drivers,
    required this.assignments,
    required this.maintenance,
    required this.documents,
    required this.files,
    required this.dashboard,
    required this.id,
  });

  final VehicleRepository vehicles;
  final DriverRepository drivers;
  final AssignmentRepository assignments;
  final MaintenanceRepository maintenance;
  final DocumentRepository documents;
  final FileAccess files;
  final DashboardRepository dashboard;
  final int id;

  @override
  Widget build(BuildContext context) => RecordLoader<Vehicle>(
        load: () => vehicles.getById(id),
        noun: 'vehicle',
        backLabel: 'Back to vehicles',
        backRoute: AppRoutes.vehicles,
        builder: (vehicle) => _VehicleDetail(
            vehicles: vehicles,
            drivers: drivers,
            assignments: assignments,
            maintenance: maintenance,
            documents: documents,
            files: files,
            dashboard: dashboard,
            vehicle: vehicle),
      );
}

class _VehicleDetail extends StatefulWidget {
  const _VehicleDetail({
    required this.vehicles,
    required this.drivers,
    required this.assignments,
    required this.maintenance,
    required this.documents,
    required this.files,
    required this.dashboard,
    required this.vehicle,
  });

  final VehicleRepository vehicles;
  final DriverRepository drivers;
  final AssignmentRepository assignments;
  final MaintenanceRepository maintenance;
  final DocumentRepository documents;
  final FileAccess files;
  final DashboardRepository dashboard;
  final Vehicle vehicle;

  @override
  State<_VehicleDetail> createState() => _VehicleDetailState();
}

class _VehicleDetailState extends State<_VehicleDetail> {
  /// The vehicle as last read. An assignment answers with the new vehicle (new version), which replaces this.
  late Vehicle _vehicle = widget.vehicle;
  bool _deleting = false;
  bool _busy = false; // an assign or unassign request is in flight
  int _historyVersion = 0; // bumped after every change so the history reloads
  int _activityVersion = 0; // bumped after any change made on this page, so the activity reloads

  void _backToList() => Navigator.pushReplacementNamed(context, AppRoutes.vehicles);

  Future<void> _confirmDelete() async {
    final vehicle = _vehicle;
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete vehicle?',
      message: '${vehicle.vehicleNumber} will be permanently removed.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deleting = true);
    try {
      await widget.vehicles.delete(vehicle.id!);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete ${vehicle.vehicleNumber}. ${userMessage(e)}')));
      if (mounted) setState(() => _deleting = false);
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text('${vehicle.vehicleNumber} deleted')));
    if (mounted) _backToList();
  }

  Future<void> _chooseDriver() async {
    final chosen = await showAssignDriverDialog(context,
        drivers: widget.drivers, currentDriverId: _vehicle.driver?.id, vehicleNumber: _vehicle.vehicleNumber);
    if (chosen == null || !mounted) return;
    await _change(
      () => widget.assignments.assign(vehicleId: _vehicle.id!, driverId: chosen.id!, vehicleVersion: _vehicle.version),
      done: '${chosen.fullName} now drives ${_vehicle.vehicleNumber}',
      failed: 'Could not assign ${chosen.fullName}.',
    );
  }

  Future<void> _unassign() async {
    final driver = _vehicle.driver!;
    final confirmed = await confirmDestructive(
      context,
      title: 'Unassign driver?',
      message: '${driver.fullName} will no longer drive ${_vehicle.vehicleNumber}. The history is kept.',
      confirmLabel: 'Unassign',
    );
    if (!confirmed || !mounted) return;
    await _change(
      () => widget.assignments.unassign(vehicleId: _vehicle.id!, vehicleVersion: _vehicle.version),
      done: '${driver.fullName} unassigned from ${_vehicle.vehicleNumber}',
      failed: 'Could not unassign ${driver.fullName}.',
    );
  }

  /// The ordinary vehicle update with only the status changed, so status keeps one writer and its checks.
  Future<void> _setToMaintenance() => _change(
        () => widget.vehicles.update(_vehicle.copyWith(status: VehicleStatus.maintenance)),
        done: 'Record saved. ${_vehicle.vehicleNumber} is now in Maintenance',
        failed: 'The record was saved, but the vehicle status was not changed.',
      );

  /// Runs a change to the vehicle and shows the result. On failure nothing on the page changes.
  Future<void> _change(Future<Vehicle> Function() request, {required String done, required String failed}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final updated = await request();
      if (!mounted) return;
      setState(() {
        _vehicle = updated;
        _historyVersion++;
        _activityVersion++;
      });
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$failed ${userMessage(e)}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _activityChanged() {
    if (mounted) setState(() => _activityVersion++);
  }

  @override
  Widget build(BuildContext context) {
    final v = _vehicle;
    return AppShell(
      selectedIndex: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _backToList,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back to vehicles'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          PageHeader(
            title: v.vehicleNumber,
            subtitle: '${v.brand} ${v.model} · ${v.company}',
            action: Wrap(
              spacing: AppSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.editVehicle(v.id!)),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: _deleting ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(_deleting ? 'Deleting…' : 'Delete'),
                ),
              ],
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ResponsiveGrid(
                minItemWidth: 220,
                children: [
                  DetailField(label: 'Status', child: StatusBadge(status: v.status)),
                  DetailField(label: 'Company', child: Text(v.company)),
                  DetailField(label: 'Type', child: VehicleTypeLabel(type: v.type)),
                  DetailField(label: 'Brand', child: Text(v.brand)),
                  DetailField(label: 'Model', child: Text(v.model)),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _driverCard(v),
          const SizedBox(height: AppSpacing.lg),
          MaintenanceSection(
              maintenance: widget.maintenance,
              vehicle: v,
              onSetToMaintenance: _setToMaintenance,
              onChanged: _activityChanged),
          const SizedBox(height: AppSpacing.lg),
          DocumentsSection(documents: widget.documents, files: widget.files, vehicle: v, onChanged: _activityChanged),
          const SizedBox(height: AppSpacing.lg),
          ActivitySection(dashboard: widget.dashboard, vehicleId: v.id!, version: _activityVersion),
        ],
      ),
    );
  }

  Widget _driverCard(Vehicle v) {
    final text = Theme.of(context).textTheme;
    final driver = v.driver;
    final canAssign = v.status == VehicleStatus.active;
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
                Semantics(header: true, child: Text('Driver', style: text.titleMedium)),
                if (driver == null)
                  FilledButton.icon(
                    onPressed: canAssign && !_busy ? _chooseDriver : null,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: const Text('Assign driver'),
                  )
                else
                  Wrap(spacing: AppSpacing.sm, children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _chooseDriver,
                      icon: const Icon(Icons.swap_horiz, size: 18),
                      label: const Text('Change driver'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _unassign,
                      icon: const Icon(Icons.person_remove_outlined, size: 18),
                      label: const Text('Unassign'),
                    ),
                  ]),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (driver == null) ...[
              Text('No driver assigned', style: text.bodyLarge),
              if (!canAssign)
                Text('Only Active vehicles can have a driver. Set this vehicle to Active first.',
                    style: text.bodyMedium?.copyWith(color: AppTheme.slate)),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: Tooltip(
                  message: 'Open ${driver.fullName}',
                  child: TextButton(
                    onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.driver(driver.id)),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(driver.fullName, style: text.titleSmall?.copyWith(color: AppTheme.navy)),
                  ),
                ),
              ),
            const Divider(height: AppSpacing.xl),
            Semantics(header: true, child: Text('Assignment history', style: text.titleSmall)),
            const SizedBox(height: AppSpacing.sm),
            AssignmentHistory(
              load: (page) => widget.assignments.historyOfVehicle(v.id!, page: page),
              showVehicle: false,
              version: _historyVersion,
            ),
          ],
        ),
      ),
    );
  }
}
