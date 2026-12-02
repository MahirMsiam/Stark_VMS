import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/driver_repository.dart';
import '../models/dates.dart';
import '../models/driver.dart';
import '../models/driver_query.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/empty_state.dart';
import '../widgets/licence_badge.dart';
import '../widgets/page_header.dart';
import '../widgets/pager_bar.dart';

/// The driver list. Search, filters, sorting and paging all happen on the server ([DriverRepository.search]).
///
/// shortcut: the load / debounce / stale-answer logic below repeats VehicleListScreen's; extract one shared
/// controller when a third paged list appears (the history tables are paged but have no search).
class DriverListScreen extends StatefulWidget {
  const DriverListScreen({super.key, required this.drivers});

  final DriverRepository drivers;

  @override
  State<DriverListScreen> createState() => _DriverListScreenState();
}

class _DriverListScreenState extends State<DriverListScreen> {
  static const _searchPause = Duration(milliseconds: 300);

  /// Sortable columns by their position in the table (licence number, phone and actions are not sortable).
  static const _sortable = {
    0: DriverSortField.fullName,
    2: DriverSortField.licenceExpiry,
    4: DriverSortField.status,
  };

  final _searchController = TextEditingController();
  Timer? _searchTimer;
  DriverQuery _query = const DriverQuery();

  DriverPage? _page; // null until the first load finishes
  String? _loadError;
  bool _loading = false;
  int _requestNumber = 0; // lets a late answer to an old query be recognised and dropped

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPage() async {
    final request = ++_requestNumber;
    setState(() {
      _loadError = null;
      _loading = true;
    });
    try {
      final page = await widget.drivers.search(_query);
      if (!mounted || request != _requestNumber) return; // a newer query was sent meanwhile: drop this answer
      final lastPage = math.max(0, page.totalPages - 1);
      if (_query.page > lastPage) {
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

  void _apply(DriverQuery next) {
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

  @override
  Widget build(BuildContext context) {
    return AppShell(
      selectedIndex: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Drivers',
            subtitle: 'Licences, contact details and who drives which vehicle',
            action: _registerButton(),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFilters(),
                if (_loading && _page != null) const LinearProgressIndicator(minHeight: 2) else const Divider(),
                _buildBody(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _registerButton() => FilledButton.icon(
        onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.newDriver),
        icon: const Icon(Icons.add),
        label: const Text('Register driver'),
      );

  Widget _buildBody() {
    final page = _page;
    if (_loadError != null) return _buildLoadError();
    if (page == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading drivers')),
      );
    }
    if (page.items.isEmpty) return _buildEmptyState(listIsEmpty: !_query.hasFilters);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTable(page.items),
        const Divider(),
        PagerBar(page: page, noun: 'drivers', busy: _loading, onPage: (n) => _apply(_query.copyWith(page: n))),
      ],
    );
  }

  Widget _buildLoadError() => Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          children: [
            Icon(Icons.cloud_off, size: 32, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: AppSpacing.md),
            Text('Could not load drivers', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(_loadError ?? '',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate)),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(onPressed: _loadPage, icon: const Icon(Icons.refresh), label: const Text('Try again')),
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
                labelText: 'Search drivers',
                hintText: 'Name or licence number',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: const Text('All'),
            selected: _query.licence == null,
            onSelected: (_) => _apply(_query.copyWith(licence: () => null, page: 0)),
          ),
          for (final l in LicenceStatus.values)
            ChoiceChip(
              label: Text(l.label),
              selected: _query.licence == l,
              onSelected: (selected) => _apply(_query.copyWith(licence: () => selected ? l : null, page: 0)),
            ),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<DriverStatus?>(
              // The key rebuilds the field when "Clear filters" resets the value from outside.
              key: ValueKey('status-${_query.status}'),
              initialValue: _query.status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status', isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('All statuses')),
                for (final s in DriverStatus.values) DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (s) => _apply(_query.copyWith(status: () => s, page: 0)),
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

  Widget _buildEmptyState({required bool listIsEmpty}) {
    final filters = [
      if (_query.text.trim().isNotEmpty) '"${_query.text.trim()}"',
      if (_query.licence != null) 'licence ${_query.licence!.label.toLowerCase()}',
      if (_query.status != null) 'status ${_query.status!.label}',
    ].join(' with ');
    return listIsEmpty
        ? EmptyState(
            icon: Icons.badge_outlined,
            title: 'No drivers registered yet',
            message: 'Register your first driver to track licences and assignments.',
            action: _registerButton(),
          )
        : EmptyState(
            icon: Icons.search_off,
            title: 'No matching drivers',
            message: 'Nothing matches $filters. Try a different search or clear the filters.',
            action: OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.close),
              label: const Text('Clear filters'),
            ),
          );
  }

  Widget _buildTable(List<Driver> drivers) {
    final sortIndex = _sortable.entries.where((e) => e.value == _query.sort).map((e) => e.key).firstOrNull;
    const headings = ['NAME', 'LICENCE NUMBER', 'LICENCE EXPIRY', 'PHONE', 'STATUS'];
    // Fills the card on desktop; scrolls sideways on narrower tablets.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: DataTable(
            dataRowMinHeight: 56,
            dataRowMaxHeight: 56,
            columnSpacing: 28,
            sortColumnIndex: sortIndex, // the default order (oldest first) shows no arrow
            sortAscending: _query.ascending,
            columns: [
              for (final (i, heading) in headings.indexed)
                DataColumn(
                  label: Text(heading),
                  onSort: _sortable.containsKey(i)
                      ? (_, ascending) =>
                          _apply(_query.copyWith(sort: _sortable[i], ascending: ascending, page: 0))
                      : null,
                ),
              const DataColumn(label: Text('ACTIONS')),
            ],
            rows: [
              for (final (i, d) in drivers.indexed)
                DataRow(
                  color: WidgetStatePropertyAll(i.isOdd ? AppTheme.background : Colors.white),
                  cells: [
                    DataCell(Tooltip(
                      message: 'Open ${d.fullName}',
                      child: TextButton(
                        onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.driver(d.id!)),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                        child: Text(d.fullName,
                            style: const TextStyle(color: AppTheme.navy, fontWeight: FontWeight.w700)),
                      ),
                    )),
                    DataCell(Text(d.licenceNumber)),
                    DataCell(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(formatDate(d.licenceExpiry)),
                        const SizedBox(width: AppSpacing.sm),
                        if (d.licenceStatus != null) LicenceBadge(status: d.licenceStatus!),
                      ],
                    )),
                    DataCell(Text(d.phone)),
                    DataCell(Text(d.status.label)),
                    DataCell(Tooltip(
                      message: 'Edit ${d.fullName}',
                      child: TextButton.icon(
                        onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.editDriver(d.id!)),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit'),
                      ),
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
