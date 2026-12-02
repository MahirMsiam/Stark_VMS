import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A small caption above a value: one fact on a detail page.
class DetailField extends StatelessWidget {
  const DetailField({super.key, required this.label, required this.child});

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
