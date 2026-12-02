import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive_grid.dart';
import '../widgets/vehicle_badges.dart';
import '../widgets/record_loader.dart';

/// One vehicle's page (`/vehicles/{id}`): its details, with Edit and Delete.
/// Loads by id, so it works after a refresh. Documents, maintenance and the driver will get their own sections here.
class VehicleDetailScreen extends StatelessWidget {
  const VehicleDetailScreen({super.key, required this.vehicles, required this.id});

  final VehicleRepository vehicles;
  final int id;

  @override
  Widget build(BuildContext context) => RecordLoader<Vehicle>(
        load: () => vehicles.getById(id),
        noun: 'vehicle',
        backLabel: 'Back to vehicles',
        backRoute: AppRoutes.vehicles,
        builder: (vehicle) => _VehicleDetail(vehicles: vehicles, vehicle: vehicle),
      );
}

class _VehicleDetail extends StatefulWidget {
  const _VehicleDetail({required this.vehicles, required this.vehicle});

  final VehicleRepository vehicles;
  final Vehicle vehicle;

  @override
  State<_VehicleDetail> createState() => _VehicleDetailState();
}

class _VehicleDetailState extends State<_VehicleDetail> {
  bool _deleting = false;

  void _backToList() => Navigator.pushReplacementNamed(context, AppRoutes.vehicles);

  Future<void> _confirmDelete() async {
    final vehicle = widget.vehicle;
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

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    return AppShell(
      selectedIndex: 0,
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
                  _Field(label: 'Status', child: StatusBadge(status: v.status)),
                  _Field(label: 'Company', child: Text(v.company)),
                  _Field(label: 'Type', child: VehicleTypeLabel(type: v.type)),
                  _Field(label: 'Brand', child: Text(v.brand)),
                  _Field(label: 'Model', child: Text(v.model)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small caption above a value.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.bodySmall?.copyWith(color: AppTheme.slate)),
        const SizedBox(height: AppSpacing.xs),
        DefaultTextStyle.merge(style: text.titleSmall, child: child),
      ],
    );
  }
}
