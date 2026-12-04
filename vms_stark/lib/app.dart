import 'package:material_ui/material_ui.dart';

import 'auth/auth_service.dart';
import 'data/assignment_repository.dart';
import 'data/company_repository.dart';
import 'data/dashboard_repository.dart';
import 'data/document_repository.dart';
import 'data/driver_repository.dart';
import 'data/file_access.dart';
import 'data/maintenance_repository.dart';
import 'data/vehicle_repository.dart';
import 'models/driver.dart';
import 'models/vehicle.dart';
import 'screens/dashboard_screen.dart';
import 'screens/driver_detail_screen.dart';
import 'screens/driver_form_screen.dart';
import 'screens/driver_list_screen.dart';
import 'screens/login_screen.dart';
import 'screens/vehicle_detail_screen.dart';
import 'screens/vehicle_form_screen.dart';
import 'screens/vehicle_list_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/record_loader.dart';

/// All route names live here so screens never hard-code strings.
class AppRoutes {
  static const login = '/';
  static const dashboard = '/dashboard';
  static const vehicles = '/vehicles';
  static const newVehicle = '/vehicles/new';
  static const drivers = '/drivers';
  static const newDriver = '/drivers/new';

  /// One record's page and its edit form. Addresses, so a refresh or a pasted link opens the same page.
  static String vehicle(int id) => '/vehicles/$id';
  static String editVehicle(int id) => '/vehicles/$id/edit';
  static String driver(int id) => '/drivers/$id';
  static String editDriver(int id) => '/drivers/$id/edit';

  /// `/vehicles/12` -> (12, false); `/vehicles/12/edit` -> (12, true); anything else -> null.
  static (int id, bool edit)? parseVehicle(String? name) => _parse('vehicles', name);

  /// Same shape for `/drivers/3` and `/drivers/3/edit`.
  static (int id, bool edit)? parseDriver(String? name) => _parse('drivers', name);

  static (int id, bool edit)? _parse(String section, String? name) {
    final match = RegExp('^/$section/(\\d{1,10})(/edit)?\$').firstMatch(name ?? '');
    return match == null ? null : (int.parse(match[1]!), match[2] != null);
  }
}

class VmsApp extends StatefulWidget {
  const VmsApp({
    super.key,
    required this.auth,
    required this.vehicles,
    required this.companies,
    required this.drivers,
    required this.assignments,
    required this.maintenance,
    required this.documents,
    required this.files,
    required this.dashboard,
  });

  /// Injected by main() (or a test), then handed to the screens that need them.
  final AuthService auth;
  final VehicleRepository vehicles;
  final CompanyRepository companies;
  final DriverRepository drivers;
  final AssignmentRepository assignments;
  final MaintenanceRepository maintenance;
  final DocumentRepository documents;
  final FileAccess files;
  final DashboardRepository dashboard;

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
        initialRoute: _signedIn ? AppRoutes.dashboard : AppRoutes.login,
        // Only the page asked for. Flutter's default would also stack every parent address ("/", "/vehicles")
        // underneath on a browser refresh, leaving the login or list page behind a vehicle page.
        onGenerateInitialRoutes: (name) => [_onGenerateRoute(RouteSettings(name: name))],
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }

  Route<void> _onGenerateRoute(RouteSettings settings) {
    // Route guard: every page except login needs a session.
    final Widget page = widget.auth.session == null ? LoginScreen(auth: widget.auth) : _pageFor(settings.name);
    // No slide animation: feels more like a desktop web app.
    return PageRouteBuilder(
      settings: settings,
      pageBuilder: (_, _, _) => page,
    );
  }

  Widget _pageFor(String? name) {
    final vehicles = widget.vehicles;
    final drivers = widget.drivers;
    switch (name) {
      case AppRoutes.dashboard:
        return DashboardScreen(dashboard: widget.dashboard);
      case AppRoutes.vehicles:
        return VehicleListScreen(vehicles: vehicles, companies: widget.companies);
      case AppRoutes.newVehicle:
        return VehicleFormScreen(vehicles: vehicles, companies: widget.companies);
      case AppRoutes.drivers:
        return DriverListScreen(drivers: drivers);
      case AppRoutes.newDriver:
        return DriverFormScreen(drivers: drivers);
    }
    switch (AppRoutes.parseVehicle(name)) {
      case (final id, true):
        return RecordLoader<Vehicle>(
          load: () => vehicles.getById(id),
          noun: 'vehicle',
          backLabel: 'Back to vehicles',
          backRoute: AppRoutes.vehicles,
          builder: (vehicle) => VehicleFormScreen(vehicles: vehicles, companies: widget.companies, vehicle: vehicle),
        );
      case (final id, false):
        return VehicleDetailScreen(
            vehicles: vehicles,
            drivers: drivers,
            assignments: widget.assignments,
            maintenance: widget.maintenance,
            documents: widget.documents,
            files: widget.files,
            dashboard: widget.dashboard,
            id: id);
      case null:
        break;
    }
    switch (AppRoutes.parseDriver(name)) {
      case (final id, true):
        return RecordLoader<Driver>(
          load: () => drivers.getById(id),
          noun: 'driver',
          backLabel: 'Back to drivers',
          backRoute: AppRoutes.drivers,
          selectedNav: 3,
          builder: (driver) => DriverFormScreen(drivers: drivers, driver: driver),
        );
      case (final id, false):
        return DriverDetailScreen(drivers: drivers, assignments: widget.assignments, id: id);
      case null:
        break;
    }
    return LoginScreen(auth: widget.auth);
  }
}
