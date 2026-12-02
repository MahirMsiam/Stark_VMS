import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Centered icon, title, explanation and one action: for an empty list or a search that matches nothing.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, required this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl, horizontal: AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(color: AppTheme.surfaceMuted, shape: BoxShape.circle),
                child: ExcludeSemantics(child: Icon(icon, size: 32, color: AppTheme.navyLight)),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(title, style: text.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(message,
                  textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(color: AppTheme.slate)),
              const SizedBox(height: AppSpacing.lg),
              action,
            ],
          ),
        ),
      ),
    );
  }
}
