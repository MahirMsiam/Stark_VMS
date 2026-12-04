import 'package:material_ui/material_ui.dart';

import '../data/data_exception.dart';
import '../theme/app_theme.dart';
import 'app_shell.dart';

/// Loads one record (a vehicle, a driver...) then builds [builder] with it. Used by pages that live at an address
/// (`/vehicles/12`, `/drivers/3/edit`), so they work after a browser refresh or a pasted link.
/// While loading, or if the record is gone or the server is unreachable, it shows that state inside the app shell.
class RecordLoader<T> extends StatefulWidget {
  const RecordLoader({
    super.key,
    required this.load,
    required this.noun,
    required this.backLabel,
    required this.backRoute,
    required this.builder,
    this.selectedNav = 1, // Vehicles
  });

  final Future<T> Function() load;

  /// Singular, lower case: "vehicle" -> "Vehicle not found" / "Could not load the vehicle".
  final String noun;
  final String backLabel;
  final String backRoute;
  final int selectedNav;
  final Widget Function(T record) builder;

  @override
  State<RecordLoader<T>> createState() => _RecordLoaderState<T>();
}

class _RecordLoaderState<T> extends State<RecordLoader<T>> {
  T? _record;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final record = await widget.load();
      if (mounted) setState(() => _record = record);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;
    if (record != null) return widget.builder(record);

    final error = _error;
    final notFound = error is NotFoundException;
    final capitalized = widget.noun[0].toUpperCase() + widget.noun.substring(1);
    return AppShell(
      selectedIndex: widget.selectedNav,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: error == null
              ? Center(child: CircularProgressIndicator(semanticsLabel: 'Loading ${widget.noun}'))
              : Column(
                  children: [
                    Icon(notFound ? Icons.search_off : Icons.cloud_off,
                        size: 32, color: notFound ? AppTheme.navyLight : Theme.of(context).colorScheme.error),
                    const SizedBox(height: AppSpacing.md),
                    Text(notFound ? '$capitalized not found' : 'Could not load the ${widget.noun}',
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
                          onPressed: () => Navigator.pushReplacementNamed(context, widget.backRoute),
                          child: Text(widget.backLabel),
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
