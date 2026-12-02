import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import 'app_shell.dart';

/// Loads one vehicle by id, then builds [builder] with it. Used by pages that live at an address
/// (`/vehicles/12`, `/vehicles/12/edit`), so they work after a browser refresh or a pasted link.
/// While loading, or if the vehicle is gone or the server is unreachable, it shows that state inside the app shell.
class VehicleLoader extends StatefulWidget {
  const VehicleLoader({super.key, required this.vehicles, required this.id, required this.builder});

  final VehicleRepository vehicles;
  final int id;
  final Widget Function(Vehicle vehicle) builder;

  @override
  State<VehicleLoader> createState() => _VehicleLoaderState();
}

class _VehicleLoaderState extends State<VehicleLoader> {
  Vehicle? _vehicle;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final vehicle = await widget.vehicles.getById(widget.id);
      if (mounted) setState(() => _vehicle = vehicle);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = _vehicle;
    if (vehicle != null) return widget.builder(vehicle);

    final error = _error;
    final notFound = error is VehicleNotFoundException;
    return AppShell(
      selectedIndex: 0,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: error == null
              ? const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading vehicle'))
              : Column(
                  children: [
                    Icon(notFound ? Icons.search_off : Icons.cloud_off,
                        size: 32, color: notFound ? AppTheme.navyLight : Theme.of(context).colorScheme.error),
                    const SizedBox(height: AppSpacing.md),
                    Text(notFound ? 'Vehicle not found' : 'Could not load the vehicle',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(userMessage(error),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
                    const SizedBox(height: AppSpacing.lg),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.vehicles),
                          child: const Text('Back to vehicles'),
                        ),
                        if (!notFound)
                          FilledButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try again'),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
