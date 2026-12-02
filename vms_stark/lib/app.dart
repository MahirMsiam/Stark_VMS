import 'package:material_ui/material_ui.dart';

import 'auth/auth_service.dart';
import 'data/company_repository.dart';
import 'data/vehicle_repository.dart';
import 'screens/login_screen.dart';
import 'screens/vehicle_detail_screen.dart';
import 'screens/vehicle_form_screen.dart';
import 'screens/vehicle_list_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/vehicle_loader.dart';

/// All route names live here so screens never hard-code strings.
class AppRoutes {
  static const login = '/';
  static const vehicles = '/vehicles';
  static const newVehicle = '/vehicles/new';

  /// One vehicle's page and its edit form. Addresses, so a refresh or a pasted link opens the same page.
  static String vehicle(int id) => '/vehicles/$id';
  static String editVehicle(int id) => '/vehicles/$id/edit';

  /// `/vehicles/12` -> (12, false); `/vehicles/12/edit` -> (12, true); anything else -> null.
  static (int id, bool edit)? parseVehicle(String? name) {
    final match = RegExp(r'^/vehicles/(\d{1,10})(/edit)?$').firstMatch(name ?? '');
    return match == null ? null : (int.parse(match[1]!), match[2] != null);
  }
}

class VmsApp extends StatefulWidget {
  const VmsApp({super.key, required this.auth, required this.vehicles, required this.companies});

  /// Injected by main() (or a test), then handed to the screens that need them.
  final AuthService auth;
  final VehicleRepository vehicles;
  final CompanyRepository companies;

  @override
  State<VmsApp> createState() => _VmsAppState();
}

class _VmsAppState extends State<VmsApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late bool _signedIn = widget.auth.session != null;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  /// Signed out (logout button or expired token): go to login and drop the history.
  void _onAuthChanged() {
    final signedIn = widget.auth.session != null;
    if (_signedIn && !signedIn) {
      _navigator.currentState?.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    }
    _signedIn = signedIn;
  }

  @override
  Widget build(BuildContext context) {
    return AuthScope(
      auth: widget.auth,
      child: MaterialApp(
        title: 'Stark Group VMS',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        navigatorKey: _navigator,
        initialRoute: _signedIn ? AppRoutes.vehicles : AppRoutes.login,
        // Only the page asked for. Flutter's default would also stack every parent address ("/", "/vehicles")
        // underneath on a browser refresh, leaving the login or list page behind a vehicle page.
        onGenerateInitialRoutes: (name) => [_onGenerateRoute(RouteSettings(name: name))],
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }

  Route<void> _onGenerateRoute(RouteSettings settings) {
    final vehicles = widget.vehicles;
    final login = LoginScreen(auth: widget.auth);
    // Route guard: every page except login needs a session.
    final Widget page = widget.auth.session == null
        ? login
        : switch (settings.name) {
            AppRoutes.vehicles => VehicleListScreen(vehicles: vehicles, companies: widget.companies),
            AppRoutes.newVehicle => VehicleFormScreen(vehicles: vehicles, companies: widget.companies),
            _ => switch (AppRoutes.parseVehicle(settings.name)) {
                (final id, true) => VehicleLoader(
                    vehicles: vehicles,
                    id: id,
                    builder: (vehicle) =>
                        VehicleFormScreen(vehicles: vehicles, companies: widget.companies, vehicle: vehicle),
                  ),
                (final id, false) => VehicleDetailScreen(vehicles: vehicles, id: id),
                null => login,
              },
          };
    // No slide animation: feels more like a desktop web app.
    return PageRouteBuilder(
      settings: settings,
      pageBuilder: (_, _, _) => page,
    );
  }
}
