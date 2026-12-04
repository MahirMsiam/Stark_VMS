import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../auth/auth_service.dart';
import '../theme/app_theme.dart';
import 'brand_mark.dart';

/// The layout every logged-in screen sits inside: dark sidebar, top bar, page area.
/// On phones (under 600 px) the sidebar moves into a drawer.
/// Each screen wraps its content in `AppShell(selectedIndex: ..., child: ...)`.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.selectedIndex, required this.child});

  /// Which nav item is highlighted. Use null for pages not in the nav (e.g. Edit).
  final int? selectedIndex;
  final Widget child;

  static const _destinations = [
    (icon: Icons.space_dashboard_outlined, selected: Icons.space_dashboard, label: 'Dashboard', route: AppRoutes.dashboard),
    (icon: Icons.directions_car_outlined, selected: Icons.directions_car, label: 'Vehicles', route: AppRoutes.vehicles),
    (icon: Icons.add_circle_outline, selected: Icons.add_circle, label: 'Register Vehicle', route: AppRoutes.newVehicle),
    (icon: Icons.badge_outlined, selected: Icons.badge, label: 'Drivers', route: AppRoutes.drivers),
  ];

  @override
  Widget build(BuildContext context) {
    // Desktop: sidebar with labels. Tablet: icons only (labels stay as tooltips/semantics).
    // Phone: no sidebar; the same list, with labels, opens as a drawer.
    final width = MediaQuery.sizeOf(context).width;
    final isPhone = width < phoneBreakpoint;
    final padding = isPhone ? AppSpacing.md : AppSpacing.lg;

    return Scaffold(
      drawer: isPhone
          ? Drawer(
              width: 256,
              backgroundColor: AppTheme.navy,
              child: SafeArea(child: _rail(context, extended: true)),
            )
          : null,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isPhone) _rail(context, extended: width >= 1100),
          Expanded(
            child: Column(
              children: [
                _TopBar(isPhone: isPhone),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(padding),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1400),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rail(BuildContext context, {required bool extended}) => NavigationRail(
        extended: extended,
        minExtendedWidth: 240,
        scrollable: true, // short landscape screens
        selectedIndex: selectedIndex,
        leading: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          // Width matches the extended rail minus its padding.
          child: extended
              ? const SizedBox(width: 208, child: BrandMark())
              : const BrandMark(showName: false),
        ),
        destinations: [
          for (final d in _destinations)
            NavigationRailDestination(
              icon: Tooltip(message: d.label, child: Icon(d.icon)),
              selectedIcon: Icon(d.selected),
              label: Text(d.label),
            ),
        ],
        onDestinationSelected: (i) =>
            Navigator.pushReplacementNamed(context, _destinations[i].route),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.isPhone});

  final bool isPhone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final auth = AuthScope.of(context);
    final email = auth.session?.email ?? '';
    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: isPhone ? AppSpacing.sm : AppSpacing.lg),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          if (isPhone) ...[
            IconButton(
              tooltip: 'Open menu',
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            Image.asset('assets/logo.png', width: 32, height: 32, excludeFromSemantics: true),
          ],
          // Takes the free space, so the account sits on the right and a long address is cut off, not overflowed.
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.navy,
                  child: Text(email.isEmpty ? '?' : email[0].toUpperCase(),
                      style: text.labelLarge?.copyWith(color: Colors.white)),
                ),
                // No room for the address on a phone; the initial stays.
                if (!isPhone) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(email, style: text.titleSmall, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: auth.signOut, // the app then returns to the login screen
          ),
        ],
      ),
    );
  }
}
