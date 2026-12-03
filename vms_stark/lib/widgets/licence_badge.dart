import 'package:material_ui/material_ui.dart';

import '../models/driver.dart';

/// Pill showing how close a licence is to expiry. Always shows text and an icon, so colour is never the only cue.
class LicenceBadge extends StatelessWidget {
  const LicenceBadge({super.key, required this.status});

  final LicenceStatus status;

  /// (background, text, icon) per state.
  static (Color, Color, IconData) styleFor(LicenceStatus status) => switch (status) {
        LicenceStatus.valid => (const Color(0xFFECFDF3), const Color(0xFF027A48), Icons.check_circle_outline),
        LicenceStatus.expiringSoon => (const Color(0xFFFFFAEB), const Color(0xFFB54708), Icons.schedule),
        LicenceStatus.expired => (const Color(0xFFFEF3F2), const Color(0xFFB42318), Icons.error_outline),
      };

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = styleFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 14, color: fg)),
          const SizedBox(width: 6),
          Text(status.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}
