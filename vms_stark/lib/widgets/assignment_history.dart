import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/data_exception.dart';
import '../models/assignment.dart';
import '../models/dates.dart';
import '../models/page.dart';
import '../theme/app_theme.dart';
import 'pager_bar.dart';

/// The assignment history of a vehicle or a driver: who, from when, to when, set by whom. Newest first, paged.
/// Changing [version] (after an assign or unassign) reloads it from the first page.
class AssignmentHistory extends StatefulWidget {
  const AssignmentHistory({super.key, required this.load, required this.showVehicle, this.version = 0});

  final Future<ListPage<Assignment>> Function(int page) load;

  /// A driver's history lists vehicles; a vehicle's history lists drivers.
  final bool showVehicle;
  final int version;

  @override
  State<AssignmentHistory> createState() => _AssignmentHistoryState();
}

class _AssignmentHistoryState extends State<AssignmentHistory> {
  ListPage<Assignment>? _page;
  String? _error;
  bool _loading = false;
  int _requestNumber = 0; // a late answer to an older request is dropped

  @override
  void initState() {
    super.initState();
    _go(0);
  }

  @override
  void didUpdateWidget(AssignmentHistory old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _go(0);
  }

  Future<void> _go(int page) async {
    final request = ++_requestNumber;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.load(page);
      if (mounted && request == _requestNumber) {
        setState(() {
          _page = result;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && request == _requestNumber) {
        setState(() {
          _error = userMessage(e);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(children: [
          Expanded(child: Text('Could not load the history. $_error')),
          TextButton(onPressed: () => _go(page?.page ?? 0), child: const Text('Try again')),
        ]),
      );
    }
    if (page == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading history')),
      );
    }
    if (page.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text('No assignments yet', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The old rows stay while a newer answer loads; this thin bar says they may be out of date.
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 28,
            columns: [
              DataColumn(label: Text(widget.showVehicle ? 'VEHICLE' : 'DRIVER')),
              const DataColumn(label: Text('FROM')),
              const DataColumn(label: Text('TO')),
              const DataColumn(label: Text('ASSIGNED BY')),
            ],
            rows: [
              for (final a in page.items)
                DataRow(cells: [
                  DataCell(TextButton(
                    onPressed: () => Navigator.pushReplacementNamed(
                        context, widget.showVehicle ? AppRoutes.vehicle(a.vehicleId) : AppRoutes.driver(a.driverId)),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                    child: Text(widget.showVehicle ? a.vehicleNumber : a.driverName),
                  )),
                  DataCell(Text(formatDateTime(a.assignedAt))),
                  DataCell(a.isCurrent
                      ? const Text('Current', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.navy))
                      : Text(formatDateTime(a.endedAt!))),
                  DataCell(Text(a.assignedBy)),
                ]),
            ],
          ),
        ),
        if (page.totalPages > 1) ...[
          const Divider(),
          PagerBar(page: page, noun: 'assignments', busy: _loading, onPage: _go),
        ],
      ],
    );
  }
}
