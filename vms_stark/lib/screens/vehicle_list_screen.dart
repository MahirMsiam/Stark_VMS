import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/company_repository.dart';
import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../models/vehicle_query.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive_grid.dart';
import '../widgets/stat_card.dart';
import '../widgets/vehicle_badges.dart';

/// The fleet list. Search, filters, sorting and paging all happen on the server ([VehicleRepository.search]),
/// so the list stays fast however many vehicles there are; this screen only holds the current [VehicleQuery].
class VehicleListScreen extends StatefulWidget {
  const VehicleListScreen({super.key, required this.vehicles, required this.companies});

  final VehicleRepository vehicles;
  final CompanyRepository companies;

  @override
  State<VehicleListScreen> createState() => _VehicleListScreenState();
}

class _VehicleListScreenState extends State<VehicleListScreen> {
  /// Search waits for a pause in typing, so each keystroke does not become a request.
  static const _searchPause = Duration(milliseconds: 300);

  /// Sortable columns, in the order they appear in the table (the ACTIONS column has no sort).
  static const _sortFields = [
    VehicleSortField.vehicleNumber,
    VehicleSortField.status,
    VehicleSortField.company,
    VehicleSortField.type,
    VehicleSortField.brand,
    VehicleSortField.model,
  ];
  static const _headings = ['VEHICLE NUMBER', 'STATUS', 'COMPANY', 'TYPE', 'BRAND', 'MODEL'];

  final _searchController = TextEditingController();
  Timer? _searchTimer;
  VehicleQuery _query = const VehicleQuery();

  VehiclePage? _page; // null until the first load finishes
  VehicleSummary? _summary; // null until loaded; cards stay hidden if it never loads
  List<String> _companies = const []; // for the company filter; empty if it could not be loaded
  String? _loadError; // user-facing message when the last page load failed
  bool _loading = false;
  int _requestNumber = 0; // lets a late answer to an old query be recognised and dropped
  final Set<int> _deleting = {}; // rows with a delete request in flight

  @override
  void initState() {
    super.initState();
    _loadPage();
    _loadSummary();
    _loadCompanies();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ---------- Loading ----------

  Future<void> _loadPage() async {
    final request = ++_requestNumber;
    setState(() {
      _loadError = null;
      _loading = true;
    });
    try {
      final page = await widget.vehicles.search(_query);
      if (!mounted || request != _requestNumber) return; // a newer query was sent meanwhile: drop this answer
      final lastPage = math.max(0, page.totalPages - 1);
      if (_query.page > lastPage) {
        // Rows were deleted (here or elsewhere) and this page no longer exists: step back to the last one.
        setState(() => _query = _query.copyWith(page: lastPage));
        await _loadPage();
        return;
      }
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (e) {
      if (mounted && request == _requestNumber) {
        setState(() {
          _loadError = userMessage(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadSummary() async {
    try {
      final summary = await widget.vehicles.summary();
      if (mounted) setState(() => _summary = summary);
    } catch (_) {
      // The cards are a convenience: keep the last numbers (or none) instead of failing the whole page.
    }
  }

  Future<void> _loadCompanies() async {
    try {
      final names = await widget.companies.getAll();
      if (mounted) setState(() => _companies = names);
    } catch (_) {
      // Without the list the company filter is simply not offered.
    }
  }

  // ---------- Changing the query ----------

  void _apply(VehicleQuery next) {
    setState(() => _query = next);
    _loadPage();
  }

  void _onSearchChanged(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(_searchPause, () => _apply(_query.copyWith(text: text, page: 0)));
    setState(() {}); // shows or hides "Clear filters" right away
  }

  bool get _showClearFilters => _searchController.text.isNotEmpty || _query.hasFilters;

  void _clearFilters() {
    _searchTimer?.cancel();
    _searchController.clear();
    _apply(_query.withoutFilters());
  }

  void _sortBy(VehicleSortField field, bool ascending) =>
      _apply(_query.copyWith(sort: field, ascending: ascending, page: 0));

  // ---------- Delete ----------

  Future<void> _confirmDelete(Vehicle vehicle) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete vehicle?',
      message: '${vehicle.vehicleNumber} will be permanently removed.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deleting.add(vehicle.id!));
    try {
      await widget.vehicles.delete(vehicle.id!);
      messenger.showSnackBar(SnackBar(content: Text('${vehicle.vehicleNumber} deleted')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('Could not delete ${vehicle.vehicleNumber}. ${userMessage(e)}')));
    }
    // The row disappears only now, from a fresh read of the store (the source of truth); totals refresh too.
    await Future.wait([_loadPage(), _loadSummary()]);
    if (mounted) setState(() => _deleting.remove(vehicle.id));
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return AppShell(
      selectedIndex: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Vehicles',
            subtitle: 'Fleet registry and operational status across Stark Group',
            action: _registerButton(),
          ),
          if (summary != null) ...[
            _buildStatCards(summary),
            const SizedBox(height: AppSpacing.lg),
          ],
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFilters(),
                // Old rows stay visible while a new query loads; this thin bar says something is happening.
                if (_loading && _page != null) const LinearProgressIndicator(minHeight: 2) else const Divider(),
                _buildBody(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCards(VehicleSummary summary) => ResponsiveGrid(
        minItemWidth: 220,
        children: [
          StatCard(label: 'Total vehicles', value: summary.total, icon: Icons.garage_outlined, color: AppTheme.navy),
          for (final s in VehicleStatus.values)
            StatCard(
              label: s.label,
              value: summary.count(s),
              icon: switch (s) {
                VehicleStatus.active => Icons.check_circle_outline,
                VehicleStatus.maintenance => Icons.build_outlined,
                VehicleStatus.inactive => Icons.block_outlined,
              },
              color: StatusBadge.colorsFor(s).$2,
            ),
        ],
      );

  Widget _buildBody() {
    final page = _page;
    if (_loadError != null) return _buildLoadError();
    if (page == null) return _buildLoading();
    if (page.items.isEmpty) return _buildEmptyState(fleetIsEmpty: !_query.hasFilters);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTable(page.items),
        const Divider(),
        _buildPager(page),
      ],
    );
  }

  Widget _buildLoading() => const Padding(
        padding: EdgeInsets.all(AppSpacing.xxl),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading vehicles'),
        ),
      );

  Widget _buildLoadError() => Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          children: [
            Icon(Icons.cloud_off, size: 32, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: AppSpacing.md),
            Text('Could not load vehicles', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(_loadError ?? '',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(
              onPressed: _loadPage,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      );

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                labelText: 'Search vehicles',
                hintText: 'Number, company, brand or model',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: const Text('All'),
            selected: _query.status == null,
            onSelected: (_) => _apply(_query.copyWith(status: () => null, page: 0)),
          ),
          for (final s in VehicleStatus.values)
            ChoiceChip(
              label: Text(s.label),
              selected: _query.status == s,
              onSelected: (selected) => _apply(_query.copyWith(status: () => selected ? s : null, page: 0)),
            ),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<VehicleType?>(
              // The key rebuilds the field when "Clear filters" resets the value from outside.
              key: ValueKey('type-${_query.type}'),
              initialValue: _query.type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Type', isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('All types')),
                for (final t in VehicleType.values) DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (t) => _apply(_query.copyWith(type: () => t, page: 0)),
            ),
          ),
          if (_companies.isNotEmpty)
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String?>(
                key: ValueKey('company-${_query.company}'),
                initialValue: _query.company,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Company', isDense: true),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All companies')),
                  for (final c in _companies) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (c) => _apply(_query.copyWith(company: () => c, page: 0)),
              ),
            ),
          if (_showClearFilters)
            TextButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.close),
              label: const Text('Clear filters'),
            ),
        ],
      ),
    );
  }

  Widget _registerButton() => FilledButton.icon(
        onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.newVehicle),
        icon: const Icon(Icons.add),
        label: const Text('Register vehicle'),
      );

  /// Two cases: the fleet is empty, or the filters hide everything.
  Widget _buildEmptyState({required bool fleetIsEmpty}) {
    final text = Theme.of(context).textTheme;
    final filters = [
      if (_query.text.trim().isNotEmpty) '"${_query.text.trim()}"',
      if (_query.status != null) 'status ${_query.status!.label}',
      if (_query.type != null) 'type ${_query.type!.label}',
      if (_query.company != null) 'company ${_query.company}',
    ].join(' with ');

    final (icon, title, message, action) = fleetIsEmpty
        ? (
            Icons.directions_car_outlined,
            'No vehicles registered yet',
            'Register your first vehicle to start the fleet registry.',
            _registerButton(),
          )
        : (
            Icons.search_off,
            'No matching vehicles',
            'Nothing matches $filters. Try a different search or clear the filters.',
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.close),
              label: const Text('Clear filters'),
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl, horizontal: AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: ExcludeSemantics(child: Icon(icon, size: 32, color: AppTheme.navyLight)),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(title, style: text.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(message,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: AppTheme.slate)),
              const SizedBox(height: AppSpacing.lg),
              action,
            ],
          ),
        ),
      ),
    );
  }

  /// "Showing 21–25 of 25 vehicles" with previous / next buttons.
  Widget _buildPager(VehiclePage page) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing ${page.firstRow}–${page.lastRow} of ${page.totalItems} vehicles',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            icon: const Icon(Icons.chevron_left),
            onPressed: page.hasPrevious && !_loading ? () => _apply(_query.copyWith(page: page.page - 1)) : null,
          ),
          IconButton(
            tooltip: 'Next page',
            icon: const Icon(Icons.chevron_right),
            onPressed: page.hasNext && !_loading ? () => _apply(_query.copyWith(page: page.page + 1)) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildTable(List<Vehicle> vehicles) {
    final error = Theme.of(context).colorScheme.error;
    final sortIndex = _sortFields.indexOf(_query.sort);
    // Fills the card on desktop; scrolls sideways on narrower tablets.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: DataTable(
            dataRowMinHeight: 56,
            dataRowMaxHeight: 56,
            columnSpacing: 28, // sort arrows widen the headings; keeps all columns on screen at laptop widths
            sortColumnIndex: sortIndex < 0 ? null : sortIndex, // the default order (oldest first) shows no arrow
            sortAscending: _query.ascending,
            // The two fields people look for first sit side by side on the left.
            columns: [
              for (final (i, heading) in _headings.indexed)
                DataColumn(
                  label: Text(heading),
                  onSort: (_, ascending) => _sortBy(_sortFields[i], ascending),
                ),
              const DataColumn(label: Text('ACTIONS')),
            ],
            rows: [
              for (final (i, v) in vehicles.indexed)
                DataRow(
                  // Zebra striping helps the eye follow a row across.
                  color: WidgetStatePropertyAll(
                      i.isOdd ? AppTheme.background : Colors.white),
                  cells: [
                    DataCell(Tooltip(
                      message: 'Open ${v.vehicleNumber}',
                      child: TextButton(
                        onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.vehicle(v.id!)),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                        child: Text(
                          v.vehicleNumber,
                          style: const TextStyle(
                            color: AppTheme.navy,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    )),
                    DataCell(StatusBadge(status: v.status)),
                    DataCell(Text(v.company)),
                    DataCell(VehicleTypeLabel(type: v.type)),
                    DataCell(Text(v.brand)),
                    DataCell(Text(v.model)),
                    DataCell(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Tooltips name the vehicle so screen readers don't hear "Edit" 10 times.
                        Tooltip(
                          message: 'Edit ${v.vehicleNumber}',
                          child: TextButton.icon(
                            onPressed: () =>
                                Navigator.pushReplacementNamed(context, AppRoutes.editVehicle(v.id!)),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Tooltip(
                          message: 'Delete ${v.vehicleNumber}',
                          child: TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: error),
                            // Disabled while its request runs: no double delete.
                            onPressed: _deleting.contains(v.id) ? null : () => _confirmDelete(v),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: Text(_deleting.contains(v.id) ? 'Deleting…' : 'Delete'),
                          ),
                        ),
                      ],
                    )),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
