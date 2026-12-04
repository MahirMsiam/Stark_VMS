import 'package:material_ui/material_ui.dart';

import '../models/dashboard.dart';
import '../models/dates.dart';
import '../theme/app_theme.dart';

/// One row of a [DueListCard]: what it is, when it is due, its badge, and the page that opens on tap.
class DueRow {
  const DueRow({required this.title, required this.detail, required this.date, required this.badge, required this.route});

  final String title;
  final String detail;
  final DateTime date;
  final Widget badge;
  final String route;
}

/// A dashboard card listing what is overdue or due within 30 days: the full counts, the most urgent rows (each opens
/// its record), and "Showing 20 of 25" when the server sent only the first ones.
class DueListCard<T> extends StatelessWidget {
  const DueListCard({super.key, required this.title, required this.icon, required this.list, required this.row});

  final String title;
  final IconData icon;
  final DueList<T> list;
  final DueRow Function(T item) row;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppTheme.slate);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              ExcludeSemantics(child: Icon(icon, size: 20, color: AppTheme.navyLight)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Semantics(header: true, container: true, child: Text(title, style: text.titleMedium))),
            ]),
            const SizedBox(height: AppSpacing.xs),
            if (list.total == 0)
              Text('Nothing due in the next 30 days', style: muted)
            else
              Wrap(spacing: AppSpacing.md, children: [
                if (list.expired > 0) Text('${list.expired} expired', style: text.bodyMedium),
                if (list.expiringSoon > 0) Text('${list.expiringSoon} due soon', style: text.bodyMedium),
              ]),
            for (final item in list.items) _tile(context, row(item)),
            if (list.total > list.items.length)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text('Showing ${list.items.length} of ${list.total}', style: muted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, DueRow r) => Tooltip(
        message: 'Open ${r.title}',
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(r.title, overflow: TextOverflow.ellipsis),
          subtitle: Text('${r.detail} · ${formatDate(r.date)}'),
          trailing: r.badge,
          onTap: () => Navigator.pushNamed(context, r.route),
        ),
      );
}
