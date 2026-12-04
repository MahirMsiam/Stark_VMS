import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/driver_repository.dart';
import '../models/dates.dart';
import '../models/driver.dart';
import '../models/driver_query.dart';
import '../theme/app_theme.dart';
import 'licence_badge.dart';

/// Lets the admin pick a driver for a vehicle. Returns the chosen driver, or null if cancelled.
/// Drivers who cannot be assigned right now are listed but disabled, each with the reason.
/// [currentDriverId] is the vehicle's present driver (shown as such, not selectable again).
Future<Driver?> showAssignDriverDialog(BuildContext context,
        {required DriverRepository drivers, int? currentDriverId, required String vehicleNumber}) =>
    showDialog<Driver>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Assign a driver'),
        content: SizedBox(
          width: 480,
          height: 420,
          child: _DriverPicker(drivers: drivers, currentDriverId: currentDriverId, vehicleNumber: vehicleNumber),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      ),
    );

class _DriverPicker extends StatefulWidget {
  const _DriverPicker({required this.drivers, required this.currentDriverId, required this.vehicleNumber});

  final DriverRepository drivers;
  final int? currentDriverId;
  final String vehicleNumber;

  @override
  State<_DriverPicker> createState() => _DriverPickerState();
}

class _DriverPickerState extends State<_DriverPicker> {
  final _search = TextEditingController();
  Timer? _timer;
  DriverPage? _page;
  String? _error;
  int _requestNumber = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Only active drivers are offered; the rest of the rules are shown per row, from what the server says.
  Future<void> _load() async {
    final request = ++_requestNumber;
    setState(() => _error = null);
    try {
      final page = await widget.drivers.search(DriverQuery(text: _search.text, status: DriverStatus.active));
      if (mounted && request == _requestNumber) setState(() => _page = page);
    } catch (e) {
      if (mounted && request == _requestNumber) setState(() => _error = userMessage(e));
    }
  }

  /// Why this driver cannot be picked, or null if they can.
  String? _reasonDisabled(Driver d) {
    if (d.id == widget.currentDriverId) return 'Current driver';
    if (d.licenceStatus == LicenceStatus.expired) return 'Licence expired';
    final vehicle = d.currentVehicle;
    if (vehicle != null) return 'Drives ${vehicle.vehicleNumber}';
    return null;
  }

  Widget _driverTile(Driver d) {
    final reason = _reasonDisabled(d);
    final detail = Text(reason ?? 'Licence expires ${formatDate(d.licenceExpiry)}');
    final badge = d.licenceStatus == null ? null : LicenceBadge(status: d.licenceStatus!);
    // On a phone a badge beside the name squeezes it into a thin column, so it goes underneath.
    final isPhone = MediaQuery.sizeOf(context).width < phoneBreakpoint;
    return ListTile(
      enabled: reason == null,
      title: Text(d.fullName),
      subtitle: isPhone && badge != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [detail, const SizedBox(height: AppSpacing.xs), badge],
            )
          : detail,
      trailing: isPhone ? null : badge,
      onTap: reason == null ? () => Navigator.pop(context, d) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('For vehicle ${widget.vehicleNumber}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _search,
          decoration: const InputDecoration(
              labelText: 'Search drivers', hintText: 'Name', prefixIcon: Icon(Icons.search), isDense: true),
          onChanged: (_) {
            _timer?.cancel();
            _timer = Timer(const Duration(milliseconds: 300), _load);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: _error != null
              ? Center(child: Text('Could not load drivers. $_error'))
              : page == null
                  ? const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading drivers'))
                  : page.items.isEmpty
                      ? const Center(child: Text('No active drivers match.'))
                      : ListView(
                          children: [
                            for (final d in page.items) _driverTile(d),
                          ],
                        ),
        ),
      ],
    );
  }
}
