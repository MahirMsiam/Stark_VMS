import 'package:material_ui/material_ui.dart';

import '../data/dashboard_repository.dart';
import '../models/dashboard.dart';
import '../models/page.dart';
import '../theme/app_theme.dart';
import 'activity_feed.dart';
import 'pager_bar.dart';

/// The Activity card of a vehicle's page: its stored audit events, newest first, 20 at a time.
/// Changing [version] (after a change made on the page) reloads it from the first page.
class ActivitySection extends StatefulWidget {
  const ActivitySection({super.key, required this.dashboard, required this.vehicleId, this.version = 0});

  final DashboardRepository dashboard;
  final int vehicleId;
  final int version;

  @override
  State<ActivitySection> createState() => _ActivitySectionState();
}

class _ActivitySectionState extends State<ActivitySection> {
  ListPage<ActivityEvent>? _page;
  String? _error;
  bool _loading = false;
  int _requestNumber = 0; // a late answer to an older request is dropped

  @override
  void initState() {
    super.initState();
    _go(0);
  }

  @override
  void didUpdateWidget(ActivitySection old) {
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
      final result = await widget.dashboard.vehicleActivity(widget.vehicleId, page: page);
      if (!mounted || request != _requestNumber) return;
      setState(() {
        _page = result;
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final page = _page;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, container: true, child: Text('Activity', style: text.titleMedium)),
            const SizedBox(height: AppSpacing.sm),
            if (_error != null)
              Row(children: [
                Expanded(child: Text('Could not load the activity. $_error')),
                TextButton(onPressed: () => _go(page?.page ?? 0), child: const Text('Try again')),
              ])
            else if (page == null)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading activity')),
              )
            else if (page.items.isEmpty)
              Text('No activity recorded yet', style: text.bodyMedium?.copyWith(color: AppTheme.slate))
            else ...[
              if (_loading) const LinearProgressIndicator(minHeight: 2),
              ActivityFeed(events: page.items, linkVehicles: false),
              if (page.totalPages > 1) ...[
                const Divider(),
                PagerBar(page: page, noun: 'events', busy: _loading, onPage: _go),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
