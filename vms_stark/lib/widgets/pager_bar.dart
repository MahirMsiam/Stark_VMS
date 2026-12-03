import 'package:material_ui/material_ui.dart';

import '../models/page.dart';
import '../theme/app_theme.dart';

/// "Showing 21–25 of 25 vehicles" with previous / next buttons. Both are disabled at the ends and while [busy].
class PagerBar extends StatelessWidget {
  const PagerBar({
    super.key,
    required this.page,
    required this.noun,
    required this.busy,
    required this.onPage,
  });

  final ListPage<Object?> page;

  /// Plural, lower case: "vehicles", "drivers".
  final String noun;
  final bool busy;

  /// Called with the zero-based page to go to.
  final void Function(int page) onPage;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing ${page.firstRow}–${page.lastRow} of ${page.totalItems} $noun',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.slate),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            icon: const Icon(Icons.chevron_left),
            onPressed: page.hasPrevious && !busy ? () => onPage(page.page - 1) : null,
          ),
          IconButton(
            tooltip: 'Next page',
            icon: const Icon(Icons.chevron_right),
            onPressed: page.hasNext && !busy ? () => onPage(page.page + 1) : null,
          ),
        ],
      ),
    );
  }
}
