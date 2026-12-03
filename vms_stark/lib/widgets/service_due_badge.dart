import 'package:material_ui/material_ui.dart';

import '../models/driver.dart';
import 'licence_badge.dart';

/// How close the next service is. Same colours and icons as the licence badge; text and icon, never colour alone.
class ServiceDueBadge extends StatelessWidget {
  const ServiceDueBadge({super.key, required this.status});

  final LicenceStatus status;

  static String labelFor(LicenceStatus status) => switch (status) {
        LicenceStatus.valid => 'Scheduled',
        LicenceStatus.expiringSoon => 'Due soon',
        LicenceStatus.expired => 'Overdue',
      };

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = LicenceBadge.styleFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 14, color: fg)),
          const SizedBox(width: 6),
          Text(labelFor(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}
