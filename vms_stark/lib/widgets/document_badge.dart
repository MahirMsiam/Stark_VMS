import 'package:material_ui/material_ui.dart';

import '../models/vehicle_document.dart';
import 'licence_badge.dart';

/// A document's state: Valid / Expiring soon / Expired (as for licences), Replaced, or No expiry date.
/// Text and icon, never colour alone.
class DocumentBadge extends StatelessWidget {
  const DocumentBadge({super.key, required this.document});

  final VehicleDocument document;

  @override
  Widget build(BuildContext context) {
    final status = document.status;
    if (!document.replaced && status != null) return LicenceBadge(status: status);
    final (label, icon) = document.replaced ? ('Replaced', Icons.history) : ('No expiry date', Icons.remove);
    const fg = Color(0xFF475467);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: const Color(0xFFF2F4F7), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 14, color: fg)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}
