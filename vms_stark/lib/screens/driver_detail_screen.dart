import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/assignment_repository.dart';
import '../data/driver_repository.dart';
import '../models/dates.dart';
import '../models/driver.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/assignment_history.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/detail_field.dart';
import '../widgets/licence_badge.dart';
import '../widgets/page_header.dart';
import '../widgets/record_loader.dart';
import '../widgets/responsive_grid.dart';

/// One driver's page (`/drivers/{id}`): details, the vehicle they drive now and their assignment history, with
/// Edit and Delete. Loads by id, so it works after a refresh. Assigning is done from the vehicle's page.
class DriverDetailScreen extends StatelessWidget {
  const DriverDetailScreen({super.key, required this.drivers, required this.assignments, required this.id});

  final DriverRepository drivers;
  final AssignmentRepository assignments;
  final int id;

  @override
  Widget build(BuildContext context) => RecordLoader<Driver>(
        load: () => drivers.getById(id),
        noun: 'driver',
        backLabel: 'Back to drivers',
        backRoute: AppRoutes.drivers,
        selectedNav: 2,
        builder: (driver) => _DriverDetail(drivers: drivers, assignments: assignments, driver: driver),
      );
}

class _DriverDetail extends StatefulWidget {
  const _DriverDetail({required this.drivers, required this.assignments, required this.driver});

  final DriverRepository drivers;
  final AssignmentRepository assignments;
  final Driver driver;

  @override
  State<_DriverDetail> createState() => _DriverDetailState();
}

class _DriverDetailState extends State<_DriverDetail> {
  bool _deleting = false;

  void _backToList() => Navigator.pushReplacementNamed(context, AppRoutes.drivers);

  Future<void> _confirmDelete() async {
    final driver = widget.driver;
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete driver?',
      message: '${driver.fullName} will be permanently removed.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deleting = true);
    try {
      await widget.drivers.delete(driver.id!);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not delete ${driver.fullName}. ${userMessage(e)}')));
      if (mounted) setState(() => _deleting = false);
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text('${driver.fullName} deleted')));
    if (mounted) _backToList();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.driver;
    final vehicle = d.currentVehicle;
    final text = Theme.of(context).textTheme;
    return AppShell(
      selectedIndex: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _backToList,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back to drivers'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          PageHeader(
            title: d.fullName,
            subtitle: 'Licence ${d.licenceNumber}',
            action: Wrap(
              spacing: AppSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.editDriver(d.id!)),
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
                  DetailField(
                      label: 'Licence',
                      child: d.licenceStatus == null ? const Text('—') : LicenceBadge(status: d.licenceStatus!)),
                  DetailField(label: 'Licence expires', child: Text(formatDate(d.licenceExpiry))),
                  DetailField(label: 'Status', child: Text(d.status.label)),
                  DetailField(label: 'Phone', child: Text(d.phone)),
                  DetailField(label: 'Licence number', child: Text(d.licenceNumber)),
                  DetailField(label: 'Address', child: Text(d.address ?? '—')),
                  DetailField(
                    label: 'Drives now',
                    child: vehicle == null
                        ? const Text('No vehicle')
                        : TextButton(
                            onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.vehicle(vehicle.id)),
                            style: TextButton.styleFrom(padding: EdgeInsets.zero),
                            child: Text(vehicle.vehicleNumber, style: const TextStyle(color: AppTheme.navy)),
                          ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(header: true, child: Text('Assignment history', style: text.titleMedium)),
                  const SizedBox(height: AppSpacing.sm),
                  AssignmentHistory(
                    load: (page) => widget.assignments.historyOfDriver(d.id!, page: page),
                    showVehicle: true,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
