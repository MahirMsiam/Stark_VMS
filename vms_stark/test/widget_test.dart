import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:vms_stark/app.dart';
import 'package:vms_stark/auth/auth_service.dart';
import 'package:vms_stark/data/assignment_repository.dart';
import 'package:vms_stark/data/company_repository.dart';
import 'package:vms_stark/data/dashboard_repository.dart';
import 'package:vms_stark/data/document_repository.dart';
import 'package:vms_stark/data/driver_repository.dart';
import 'package:vms_stark/data/file_access.dart';
import 'package:vms_stark/data/maintenance_repository.dart';
import 'package:vms_stark/data/vehicle_repository.dart';
import 'package:vms_stark/models/dashboard.dart';
import 'package:vms_stark/models/driver.dart';
import 'package:vms_stark/models/maintenance.dart';
import 'package:vms_stark/models/vehicle.dart';
import 'package:vms_stark/models/vehicle_document.dart';
import 'package:vms_stark/models/vehicle_query.dart';
import 'package:vms_stark/widgets/licence_badge.dart';
import 'package:vms_stark/widgets/service_due_badge.dart';
import 'package:vms_stark/widgets/activity_section.dart';
import 'package:vms_stark/widgets/documents_section.dart';
import 'package:vms_stark/widgets/page_header.dart';
import 'package:vms_stark/widgets/stat_card.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_assignment_repository.dart';
import 'support/fake_company_repository.dart';
import 'support/fake_dashboard_repository.dart';
import 'support/fake_document_repository.dart';
import 'support/fake_driver_repository.dart';
import 'support/fake_file_access.dart';
import 'support/fake_maintenance_repository.dart';
import 'support/fake_vehicle_repository.dart';

/// Each test gets its own fresh repository and auth, so tests never depend on each other.
/// Signed in by default (most tests are about vehicle screens).
Future<VehicleRepository> _pumpApp(WidgetTester tester,
    {String? route,
    String? url,
    Size size = const Size(1400, 900),
    VehicleRepository? repository,
    CompanyRepository? companies,
    DriverRepository? drivers,
    AssignmentRepository? assignments,
    MaintenanceRepository? maintenance,
    DocumentRepository? documents,
    FileAccess? files,
    DashboardRepository? dashboard,
    AuthService? auth}) async {
  tester.view.physicalSize = size; // desktop-sized window by default
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (url != null) {
    // What a browser refresh does: the app starts on the path in the address bar.
    tester.binding.platformDispatcher.defaultRouteNameTestValue = url;
    addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
  }
  final vehicles = repository ?? FakeVehicleRepository();
  final driverRepository = drivers ?? FakeDriverRepository();
  await tester.pumpWidget(VmsApp(
      auth: auth ?? FakeAuthService(signedIn: true),
      vehicles: vehicles,
      companies: companies ?? FakeCompanyRepository(),
      drivers: driverRepository,
      maintenance: maintenance ?? FakeMaintenanceRepository(),
      documents: documents ?? FakeDocumentRepository(),
      files: files ?? FakeFileAccess(),
      dashboard: dashboard ?? FakeDashboardRepository(),
      assignments: assignments ??
          // Assignments change vehicles and drivers together, so the default one shares the fakes in use.
          FakeAssignmentRepository(
              vehicles is FakeVehicleRepository ? vehicles : FakeVehicleRepository(),
              driverRepository is FakeDriverRepository ? driverRepository : FakeDriverRepository())));
  await tester.pumpAndSettle();
  if (route != null) {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
  }
  return vehicles;
}

/// Reads work; saves fail with a backend field error and deletes with "not found".
class _RejectingRepository extends FakeVehicleRepository {
  @override
  Future<Vehicle> update(Vehicle vehicle) async => throw const VehicleValidationException(
      'Validation failed', {'brand': 'Brand must be 40 characters or fewer'});

  @override
  Future<void> delete(int id) async => throw DataException('Vehicle $id not found');
}

/// Saves fail because someone else changed the vehicle first.
class _StaleRepository extends FakeVehicleRepository {
  @override
  Future<Vehicle> update(Vehicle vehicle) async => throw StaleVehicleException();
}

/// The company list fails to load while [failing] is true (the test switches it off before retrying).
class _FlakyCompanies implements CompanyRepository {
  bool failing = true;

  @override
  Future<List<String>> getAll() async {
    if (failing) throw const DataException('Cannot reach the server.');
    return ['Stark Motors'];
  }
}

/// Answers searches only when the test says so, and in the order the test chooses (after [manual] is set).
class _ManualRepository extends FakeVehicleRepository {
  _ManualRepository();

  bool manual = false;
  final pending = <(VehicleQuery, Completer<VehiclePage>)>[];

  @override
  Future<VehiclePage> search(VehicleQuery query) {
    if (!manual) return super.search(query);
    final answer = Completer<VehiclePage>();
    pending.add((query, answer));
    return answer.future;
  }
}

/// [n] vehicles FLEET-0001.. so paging has something to page through.
List<Vehicle> _fleetOf(int n) => [
      for (var i = 1; i <= n; i++)
        Vehicle(
            id: i,
            vehicleNumber: 'FLEET-${i.toString().padLeft(4, '0')}',
            company: 'Stark Motors',
            type: VehicleType.car,
            brand: 'Toyota',
            model: 'Premio',
            status: VehicleStatus.active,
            version: 0),
    ];

VehiclePage _pageOfOne(String number) => VehiclePage(items: [
      Vehicle(
          id: 99,
          vehicleNumber: number,
          company: 'Stark Motors',
          type: VehicleType.car,
          brand: 'Toyota',
          model: 'Premio',
          status: VehicleStatus.active,
          version: 0)
    ], page: 0, size: 20, totalItems: 1, totalPages: 1);

/// True when [upper] is drawn above [lower].
bool _above(WidgetTester tester, String upper, String lower) =>
    tester.getTopLeft(find.text(upper)).dy < tester.getTopLeft(find.text(lower)).dy;

int _statValue(WidgetTester tester, String label) =>
    tester.widget<StatCard>(find.byWidgetPredicate((w) => w is StatCard && w.label == label)).value;


/// A vehicle repository that refuses to delete, the way the server does for a vehicle with assignment history.
class _VehiclesWithHistory extends FakeVehicleRepository {
  @override
  Future<void> delete(int id) async => throw const DataException(
      'Vehicle DHAKA METRO-GA-11-2345 has assignment history and cannot be deleted. Set it to Inactive instead.');
}

/// Every assignment is refused, as when another admin got the driver first.
class _RefusingAssignments extends FakeAssignmentRepository {
  _RefusingAssignments(super.vehicles, super.drivers);

  @override
  Future<Vehicle> assign({required int vehicleId, required int driverId, required int? vehicleVersion}) async =>
      throw AssignmentRefusedException('DRIVER_ALREADY_ASSIGNED',
          'Salma Begum already drives vehicle CHATTA METRO-GA-14-1022. Unassign them there first.');
}

/// A vehicle page with the shared fakes, so assignments made in the test show up everywhere.
Future<(FakeVehicleRepository, FakeDriverRepository, FakeAssignmentRepository)> _pumpFleet(WidgetTester tester,
    {required String route}) async {
  final vehicles = FakeVehicleRepository();
  final drivers = FakeDriverRepository();
  final assignments = FakeAssignmentRepository(vehicles, drivers);
  await _pumpApp(tester, repository: vehicles, drivers: drivers, assignments: assignments, route: route);
  return (vehicles, drivers, assignments);
}

/// Opens the assign dialog on the vehicle page and picks a driver by name.
Future<void> _assignThroughDialog(WidgetTester tester, String buttonLabel, String driverName) async {
  await tester.tap(find.widgetWithText(FilledButton, buttonLabel));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, driverName));
  await tester.pumpAndSettle();
}

/// A repository whose every call fails, to test error states.
class _FailingRepository implements VehicleRepository {
  @override
  Future<VehiclePage> search(VehicleQuery query) => Future.error(Exception('offline'));
  @override
  Future<VehicleSummary> summary() => Future.error(Exception('offline'));
  @override
  Future<Vehicle> getById(int id) => Future.error(Exception('offline'));
  @override
  Future<Vehicle> create(Vehicle vehicle) => Future.error(Exception('offline'));
  @override
  Future<Vehicle> update(Vehicle vehicle) => Future.error(Exception('offline'));
  @override
  Future<void> delete(int id) => Future.error(Exception('offline'));
}

/// Opens the add-record dialog and fills it. The service date stays at its default (today).
Future<void> _fillRecord(WidgetTester tester,
    {String type = 'Oil change', String cost = '1500.50', String vendor = 'Dhaka Motors', bool nextDue = false}) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Add record'));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<MaintenanceType>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(type).last);
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Cost (BDT)'), cost);
  await tester.enterText(find.widgetWithText(TextFormField, 'Workshop or vendor'), vendor);
  if (nextDue) {
    await tester.ensureVisible(find.byTooltip('Choose next service date'));
    await tester.tap(find.byTooltip('Choose next service date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // the picker opens 90 days ahead
    await tester.pumpAndSettle();
  }
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Saving is refused until [refuse] is switched off.
class _FlakyMaintenance extends FakeMaintenanceRepository {
  bool refuse = false;
  bool failLoading = false;

  @override
  Future<void> create(int vehicleId, MaintenanceRecord record) async {
    if (refuse) throw const DataException('Service date cannot be in the future');
    return super.create(vehicleId, record);
  }

  @override
  Future<MaintenanceHistory> historyOfVehicle(int vehicleId, {int page = 0}) async {
    if (failLoading) throw const DataException('Cannot reach the server.');
    return super.historyOfVehicle(vehicleId, page: page);
  }
}

/// Uploads are refused, loading or downloading fails, or an upload waits for [gate], as switched.
class _FlakyDocuments extends FakeDocumentRepository {
  bool refuse = false;
  bool failLoading = false;
  bool failDownload = false;
  Completer<void>? gate;

  @override
  Future<void> upload(int vehicleId, DocumentDraft document, PickedFile file) async {
    if (refuse) {
      uploads++;
      throw const DataException('Only PDF, JPEG and PNG files are allowed');
    }
    await gate?.future;
    return super.upload(vehicleId, document, file);
  }

  @override
  Future<List<VehicleDocument>> listOfVehicle(int vehicleId) async {
    if (failLoading) throw const DataException('Cannot reach the server.');
    return super.listOfVehicle(vehicleId);
  }

  @override
  Future<Uint8List> download(int vehicleId, int documentId) async {
    if (failDownload) throw const DataException('Document not found');
    return super.download(vehicleId, documentId);
  }
}

final _pdf = Uint8List.fromList('%PDF-1.7 scan'.codeUnits);

/// Opens the upload dialog, picks the type and (when [files] has one ready) the file.
Future<void> _startUpload(WidgetTester tester, {String type = 'Insurance', bool chooseFile = true}) async {
  await _press(tester, find.widgetWithText(FilledButton, 'Upload document'));
  await tester.tap(find.byType(DropdownButtonFormField<DocumentType>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(type).last);
  await tester.pumpAndSettle();
  if (chooseFile) await _press(tester, find.widgetWithText(OutlinedButton, 'Choose file'));
}

Finder _inDocuments(Finder finder) => find.descendant(of: find.byType(DocumentsSection), matching: finder);

void main() {
  testWidgets('login validates, then valid credentials open the dashboard', (tester) async {
    await _pumpApp(tester, auth: FakeAuthService());

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), ' ${FakeAuthService.validEmail} ');
    await tester.enterText(find.byType(TextFormField).at(1), FakeAuthService.validPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(PageHeader, 'Dashboard'), findsOneWidget);
    expect(find.text(FakeAuthService.validEmail), findsOneWidget); // top bar shows the user
  });

  testWidgets('invalid credentials show a clear error and clear the password', (tester) async {
    await _pumpApp(tester, auth: FakeAuthService());

    await tester.enterText(find.byType(TextFormField).at(0), FakeAuthService.validEmail);
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong-password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(find.text('wrong-password'), findsNothing);
    expect(find.text('Sign in'), findsWidgets); // still on login
  });

  testWidgets('refreshing on a vehicle address opens that vehicle with nothing underneath', (tester) async {
    await _pumpApp(tester, url: '/vehicles/3');

    expect(find.text('CHATTA METRO-GA-14-1022'), findsWidgets); // vehicle 3's detail page
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsNothing);
    // No login or list page was pushed underneath: back has nowhere to go.
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  });

  testWidgets('the edit address loads the vehicle by id, with its current details', (tester) async {
    await _pumpApp(tester, url: '/vehicles/2/edit');

    expect(find.text('Edit Vehicle'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'DHAKA METRO-KHA-12-8890'), findsOneWidget);
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  });

  testWidgets('an address for a vehicle that does not exist says so and leads back', (tester) async {
    await _pumpApp(tester, url: '/vehicles/999');

    expect(find.text('Vehicle not found'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Back to vehicles'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Showing'), findsOneWidget);
  });

  testWidgets('a signed-out visitor on a vehicle address gets the login page, not the vehicle', (tester) async {
    await _pumpApp(tester, auth: FakeAuthService(), url: '/vehicles/3');

    expect(find.text('CHATTA METRO-GA-14-1022'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('a vehicle number in the list opens its detail page', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.tap(find.widgetWithText(TextButton, 'DHAKA METRO-GA-11-2345'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(OutlinedButton, 'Back to vehicles'), findsOneWidget);
    expect(find.text('Tata'), findsOneWidget); // its brand, shown as a detail
    expect(find.widgetWithText(FilledButton, 'Edit'), findsOneWidget);
  });

  testWidgets('saving an edit returns to the detail page showing the new values', (tester) async {
    await _pumpApp(tester, route: AppRoutes.editVehicle(1));

    await tester.enterText(find.widgetWithText(TextFormField, 'Tata'), 'Tata Motors');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Vehicle'), findsNothing);
    expect(find.text('Tata Motors'), findsOneWidget);
  });

  testWidgets('deleting from the detail page returns to the list without that vehicle', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicle(1));

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Showing 1–9 of 9 vehicles'), findsOneWidget);
    expect(find.text('DHAKA METRO-GA-11-2345'), findsNothing);
  });

  testWidgets('signed-out users cannot open vehicle pages', (tester) async {
    await _pumpApp(tester, auth: FakeAuthService(), route: AppRoutes.vehicles);

    expect(find.text('DHAKA METRO-GA-11-2345'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('log out returns to login; expired session explains why', (tester) async {
    final auth = FakeAuthService(signedIn: true);
    await _pumpApp(tester, auth: auth, route: AppRoutes.vehicles);

    await tester.tap(find.byTooltip('Log out'));
    await tester.pumpAndSettle();
    expect(auth.session, isNull);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);

    // Sign in again, then the server rejects the token (what ApiClient triggers on 401).
    await auth.signIn(FakeAuthService.validEmail, FakeAuthService.validPassword);
    await _pumpApp(tester, auth: auth, route: AppRoutes.vehicles);
    await auth.signOut(expired: true);
    await tester.pumpAndSettle();
    expect(find.text('Your session has expired. Please sign in again.'), findsOneWidget);
  });

  testWidgets('register form validates only after first save', (tester) async {
    await _pumpApp(tester, route: AppRoutes.newVehicle);
    expect(find.text('Enter the vehicle number'), findsNothing); // no errors before saving

    await tester.tap(find.text('Register vehicle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Some details need attention'), findsOneWidget);
    expect(find.text('Enter the vehicle number'), findsOneWidget);
    expect(find.text('Choose the company that owns this vehicle'), findsOneWidget);
    expect(find.text('Choose a vehicle type'), findsOneWidget);
    expect(find.text('Enter the brand'), findsOneWidget);
    expect(find.text('Enter the model'), findsOneWidget);
  });

  testWidgets('duplicate number rejected by the repository shows on the field', (tester) async {
    final second = sampleVehicles[1]; // edit vehicle 2, try to take vehicle 1's number
    await _pumpApp(tester, route: AppRoutes.editVehicle(second.id!));

    // Typed in lower case with extra spaces: normalized before saving, still a duplicate.
    await tester.enterText(find.byType(TextFormField).first, ' dhaka metro-ga-11-2345 ');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('DHAKA METRO-GA-11-2345 is already registered'), findsOneWidget);
    expect(find.text('Edit Vehicle'), findsOneWidget); // stayed on the form

    // Editing the number clears the message.
    await tester.enterText(find.byType(TextFormField).first, 'NEW-9999');
    await tester.pumpAndSettle();
    expect(find.textContaining('already registered'), findsNothing);
  });

  testWidgets('backend validation messages appear under the matching field', (tester) async {
    await _pumpApp(tester,
        repository: _RejectingRepository(), route: AppRoutes.editVehicle(1));

    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Brand must be 40 characters or fewer'), findsOneWidget);
    expect(find.text('Edit Vehicle'), findsOneWidget); // stayed on the form, values kept

    await tester.enterText(find.widgetWithText(TextFormField, 'Brand'), 'Tata Motors');
    await tester.pumpAndSettle();
    expect(find.text('Brand must be 40 characters or fewer'), findsNothing);
  });

  testWidgets('register form offers the companies the backend returns', (tester) async {
    await _pumpApp(tester,
        route: AppRoutes.newVehicle, companies: FakeCompanyRepository(names: ['Alpha Co', 'Beta Co']));

    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Company'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha Co'), findsWidgets);
    expect(find.text('Beta Co'), findsWidgets);
    expect(find.text('Stark Motors'), findsNothing); // nothing is hard-coded in the app
  });

  testWidgets('a failed company list can be retried', (tester) async {
    final companies = _FlakyCompanies();
    await _pumpApp(tester, route: AppRoutes.newVehicle, companies: companies);

    expect(find.textContaining('Could not load the company list'), findsOneWidget);
    companies.failing = false; // the connection is back
    await tester.tap(find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load the company list'), findsNothing);

    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Company'));
    await tester.pumpAndSettle();
    expect(find.text('Stark Motors'), findsWidgets);
  });

  testWidgets('stale save keeps the form open and explains', (tester) async {
    await _pumpApp(tester,
        repository: _StaleRepository(), route: AppRoutes.editVehicle(1));

    await tester.enterText(find.widgetWithText(TextFormField, 'Brand'), 'Tata Motors');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Someone else changed this vehicle'), findsOneWidget);
    expect(find.textContaining('already registered'), findsNothing);
    expect(find.text('Edit Vehicle'), findsOneWidget); // stayed on the form
    expect(find.widgetWithText(TextFormField, 'Tata Motors'), findsOneWidget); // typed values kept
    expect(find.text('Save changes'), findsOneWidget); // can retry: not stuck on "Saving…"
  });

  testWidgets('failed delete keeps the row and explains why', (tester) async {
    await _pumpApp(tester, repository: _RejectingRepository(), route: AppRoutes.vehicles);

    final deleteButton = find.widgetWithText(TextButton, 'Delete').first;
    await tester.ensureVisible(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Could not delete DHAKA METRO-GA-11-2345. Vehicle 1 not found'), findsOneWidget);
    expect(find.text('Showing 1–10 of 10 vehicles'), findsOneWidget);
  });

  testWidgets('list shows a retry option when loading fails', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles, repository: _FailingRepository());

    expect(find.text('Could not load vehicles'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Try again'), findsOneWidget);
  });

  test('fake repository assigns ids and enforces unique numbers', () async {
    final repo = FakeVehicleRepository(seed: []);
    const draft = Vehicle(vehicleNumber: 'KA-01', company: 'Stark Motors', type: VehicleType.car,
        brand: 'Toyota', model: 'Premio', status: VehicleStatus.active);

    final saved = await repo.create(draft);
    expect(saved.id, 1);
    expect(() => repo.create(draft), throwsA(isA<DuplicateVehicleNumberException>()));
    final updated = await repo.update(saved); // keeping its own number is fine
    expect(updated.version, saved.version! + 1);
    await expectLater(repo.update(saved), throwsA(isA<StaleVehicleException>())); // saved is now out of date
  });

  testWidgets('cancel with unsaved changes asks before discarding', (tester) async {
    await _pumpApp(tester, route: AppRoutes.newVehicle);

    await tester.enterText(find.byType(TextFormField).first, 'TEST-1234');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Register Vehicle'), findsWidgets); // still on the form

    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Showing'), findsOneWidget); // back on the list
  });

  testWidgets('status filter narrows the list', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Inactive'));
    await tester.pumpAndSettle();
    expect(find.text('SYLHET-HA-12-5508'), findsOneWidget);
    expect(find.text('DHAKA METRO-GA-11-2345'), findsNothing);
  });

  testWidgets('tablet width renders list and form without overflow', (tester) async {
    for (final route in [AppRoutes.login, AppRoutes.vehicles, AppRoutes.newVehicle]) {
      await _pumpApp(tester, route: route, size: const Size(800, 1000));
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('no-match empty state explains filters and clears them', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pump(const Duration(milliseconds: 350)); // search waits for a pause in typing
    await tester.pumpAndSettle();
    expect(find.text('No matching vehicles'), findsOneWidget);
    expect(find.textContaining('"zzz"'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1–10 of 10 vehicles'), findsOneWidget);
  });

  testWidgets('delete asks for confirmation, then removes the row', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    final deleteButton = find.widgetWithText(TextButton, 'Delete').first;
    await tester.ensureVisible(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1–9 of 9 vehicles'), findsOneWidget);
  });

  testWidgets('typing searches the server after a short pause, not on every key', (tester) async {
    final repo = _ManualRepository();
    await _pumpApp(tester, route: AppRoutes.vehicles, repository: repo);
    repo.manual = true;

    await tester.enterText(find.byType(TextField).first, 'premio');
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.pending, isEmpty); // still within the pause
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.pending.single.$1.text, 'premio');
    expect(repo.pending.single.$1.page, 0);
  });

  testWidgets('a slow, older search response never replaces a newer one', (tester) async {
    final repo = _ManualRepository();
    await _pumpApp(tester, route: AppRoutes.vehicles, repository: repo);
    repo.manual = true;

    await tester.enterText(find.byType(TextField).first, 'a');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextField).first, 'ab');
    await tester.pump(const Duration(milliseconds: 350));
    expect(repo.pending, hasLength(2));

    repo.pending[1].$2.complete(_pageOfOne('NEWER-0001')); // the answer to "ab" arrives first
    await tester.pumpAndSettle();
    repo.pending[0].$2.complete(_pageOfOne('OLDER-0001')); // then the late answer to "a"
    await tester.pumpAndSettle();

    expect(find.text('NEWER-0001'), findsOneWidget);
    expect(find.text('OLDER-0001'), findsNothing);
  });

  testWidgets('next and previous page move through the list', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles, repository: FakeVehicleRepository(seed: _fleetOf(25)));
    expect(find.text('Showing 1–20 of 25 vehicles'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 21–25 of 25 vehicles'), findsOneWidget);
    expect(find.text('FLEET-0025'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Previous page'));
    await tester.tap(find.byTooltip('Previous page'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1–20 of 25 vehicles'), findsOneWidget);
  });

  testWidgets('clicking a column header sorts by it and clicking again reverses', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.ensureVisible(find.text('BRAND')); // the table scrolls sideways at this width
    await tester.tap(find.text('BRAND'));
    await tester.pumpAndSettle();
    expect(_above(tester, 'DHAKA METRO-BA-11-0921', 'DHAKA METRO-GA-11-2345'), isTrue); // Ashok Leyland before Tata

    await tester.ensureVisible(find.text('BRAND')); // the table scrolls sideways at this width
    await tester.tap(find.text('BRAND'));
    await tester.pumpAndSettle();
    expect(_above(tester, 'DHAKA METRO-GA-11-2345', 'DHAKA METRO-BA-11-0921'), isTrue); // Tata before Ashok Leyland
  });

  testWidgets('deleting the only row on the last page steps back a page and refreshes the totals', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles, repository: FakeVehicleRepository(seed: _fleetOf(21)));
    expect(_statValue(tester, 'Total vehicles'), 21);

    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 21–21 of 21 vehicles'), findsOneWidget);

    final deleteButton = find.widgetWithText(TextButton, 'Delete');
    await tester.ensureVisible(deleteButton);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Showing 1–20 of 20 vehicles'), findsOneWidget); // not an empty page 2
    expect(_statValue(tester, 'Total vehicles'), 20);
  });

  testWidgets('the type filter narrows the list', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.tap(find.widgetWithText(DropdownButtonFormField<VehicleType?>, 'Type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Motorcycle').last);
    await tester.pumpAndSettle();
    expect(find.text('Showing 1–1 of 1 vehicles'), findsOneWidget);
    expect(find.text('SYLHET-HA-12-5508'), findsOneWidget);
  });

  // ---------------- Drivers ----------------

  testWidgets('the drivers list shows licence status as text, not colour alone', (tester) async {
    await _pumpApp(tester, route: AppRoutes.drivers);

    Finder badge(String text) => find.descendant(of: find.byType(LicenceBadge), matching: find.text(text));
    expect(badge('Expired'), findsOneWidget);
    expect(badge('Expiring soon'), findsOneWidget);
    expect(badge('Valid'), findsNWidgets(2));
    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  testWidgets('the licence filter narrows the drivers list', (tester) async {
    await _pumpApp(tester, route: AppRoutes.drivers);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Expired'));
    await tester.pumpAndSettle();
    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.text('Karim Mia'), findsNothing);
  });

  testWidgets('the sidebar opens the drivers list', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicles);

    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.text('Rahim Uddin'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Register driver'), findsOneWidget);
  });

  testWidgets('register driver validates, takes a picked date, and saves', (tester) async {
    await _pumpApp(tester, route: AppRoutes.newDriver);

    await tester.tap(find.widgetWithText(FilledButton, 'Register driver'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(find.text('Enter the phone number'), findsOneWidget);
    expect(find.text('Enter the licence number'), findsOneWidget);
    expect(find.text('Choose the licence expiry date'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Nasima Akter');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone'), '+880 1711-999888');
    await tester.enterText(find.widgetWithText(TextFormField, 'Licence number'), 'dk 7777');
    await tester.tap(find.byTooltip('Choose licence expiry date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Register driver'));
    await tester.pumpAndSettle();

    expect(find.text('Nasima Akter'), findsOneWidget); // back on the list, from the repository
  });

  testWidgets('a duplicate licence number shows under the licence field and keeps the form', (tester) async {
    await _pumpApp(tester, route: AppRoutes.newDriver);

    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Nasima Akter');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone'), '01711999888');
    await tester.enterText(find.widgetWithText(TextFormField, 'Licence number'), ' dk 1002 '); // karim's, other spelling
    await tester.tap(find.byTooltip('Choose licence expiry date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Register driver'));
    await tester.pumpAndSettle();

    expect(find.text('DK1002 is already registered'), findsOneWidget);
    expect(find.text('Register Driver'), findsWidgets); // still on the form
  });

  testWidgets('refreshing on a driver address opens that driver with nothing underneath', (tester) async {
    await _pumpApp(tester, url: '/drivers/3');

    expect(find.text('Salma Begum'), findsWidgets);
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  });

  testWidgets('the driver edit address loads the driver by id', (tester) async {
    await _pumpApp(tester, url: '/drivers/2/edit');

    expect(find.text('Edit Driver'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Karim Mia'), findsOneWidget);
  });

  testWidgets('a driver address that does not exist says so and leads back', (tester) async {
    await _pumpApp(tester, url: '/drivers/999');

    expect(find.text('Driver not found'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Back to drivers'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Showing'), findsOneWidget);
  });

  testWidgets('saving a driver edit returns to the detail page with the new values', (tester) async {
    await _pumpApp(tester, route: AppRoutes.editDriver(3));

    await tester.enterText(find.widgetWithText(TextFormField, 'Address'), 'Flat 4B, Dhanmondi');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Driver'), findsNothing);
    expect(find.text('Flat 4B, Dhanmondi'), findsOneWidget);
  });

  testWidgets('deleting from the driver page returns to the list without that driver', (tester) async {
    await _pumpApp(tester, route: AppRoutes.driver(4));

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Jamal Hossain'), findsNothing);
    expect(find.text('Rahim Uddin'), findsOneWidget);
  });

  // ---------------- Assignment ----------------

  testWidgets('a vehicle without a driver shows that and offers to assign one', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicle(1));

    expect(find.text('No driver assigned'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Assign driver'), findsOneWidget);
    expect(find.text('No assignments yet'), findsOneWidget);
  });

  testWidgets('a vehicle that is not Active cannot be given a driver, and says why', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicle(3)); // vehicle 3 is in maintenance

    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Assign driver')).onPressed, isNull);
    expect(find.textContaining('Only Active vehicles can have a driver'), findsOneWidget);
  });

  testWidgets('the assign dialog offers active drivers, disables expired licences, and saves the choice', (tester) async {
    await _pumpFleet(tester, route: AppRoutes.vehicle(1));

    await tester.tap(find.widgetWithText(FilledButton, 'Assign driver'));
    await tester.pumpAndSettle();
    expect(find.text('Salma Begum'), findsOneWidget);
    expect(find.text('Jamal Hossain'), findsNothing); // inactive drivers are not offered
    final expired = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Rahim Uddin'));
    expect(expired.enabled, isFalse);
    expect(find.text('Licence expired'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Salma Begum'));
    await tester.pumpAndSettle();

    expect(find.text('No driver assigned'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Change driver'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Unassign'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget); // the history row of the open assignment
  });

  testWidgets('changing the driver closes the old assignment into the history', (tester) async {
    await _pumpFleet(tester, route: AppRoutes.vehicle(1));
    await _assignThroughDialog(tester, 'Assign driver', 'Salma Begum');

    await _assignThroughDialog(tester, 'Change driver', 'Karim Mia');

    expect(find.text('Current'), findsOneWidget);
    // Both drivers are in the history table; only the new one is "Current".
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Salma Begum')), findsOneWidget);
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Karim Mia')), findsOneWidget);
  });

  testWidgets('a driver who already drives another vehicle is disabled in the dialog', (tester) async {
    final (_, _, assignments) = await _pumpFleet(tester, route: AppRoutes.vehicle(1));
    await assignments.assign(vehicleId: 2, driverId: 3, vehicleVersion: 0); // Salma drives vehicle 2

    await tester.tap(find.widgetWithText(FilledButton, 'Assign driver'));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Salma Begum')).enabled, isFalse);
    expect(find.textContaining('Drives DHAKA METRO-KHA-12-8890'), findsOneWidget);
  });

  testWidgets('a refused assignment explains why and changes nothing', (tester) async {
    final vehicles = FakeVehicleRepository();
    final drivers = FakeDriverRepository();
    await _pumpApp(tester,
        repository: vehicles,
        drivers: drivers,
        assignments: _RefusingAssignments(vehicles, drivers),
        route: AppRoutes.vehicle(1));

    await _assignThroughDialog(tester, 'Assign driver', 'Salma Begum');

    expect(find.textContaining('Salma Begum already drives vehicle CHATTA METRO-GA-14-1022'), findsOneWidget);
    expect(find.text('No driver assigned'), findsOneWidget);
  });

  testWidgets('unassigning asks first, then removes the driver and keeps the history', (tester) async {
    await _pumpFleet(tester, route: AppRoutes.vehicle(1));
    await _assignThroughDialog(tester, 'Assign driver', 'Salma Begum');

    await tester.tap(find.widgetWithText(OutlinedButton, 'Unassign'));
    await tester.pumpAndSettle();
    expect(find.text('Unassign driver?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Unassign'));
    await tester.pumpAndSettle();

    expect(find.text('No driver assigned'), findsOneWidget);
    expect(find.text('Current'), findsNothing); // the row is closed...
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Salma Begum')), findsOneWidget); // ...but kept
  });

  testWidgets('the driver page links to the vehicle they drive', (tester) async {
    final vehicles = FakeVehicleRepository();
    final drivers = FakeDriverRepository();
    final assignments = FakeAssignmentRepository(vehicles, drivers);
    await assignments.assign(vehicleId: 1, driverId: 2, vehicleVersion: 0);
    await _pumpApp(tester, repository: vehicles, drivers: drivers, assignments: assignments, route: AppRoutes.driver(2));

    // The number is a link twice on this page: under "Drives now" and in the history table. The first is "Drives now".
    expect(find.widgetWithText(TextButton, 'DHAKA METRO-GA-11-2345'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(TextButton, 'DHAKA METRO-GA-11-2345').first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Change driver'), findsOneWidget); // on that vehicle's page now
  });

  testWidgets('the vehicle list shows each vehicle\'s driver', (tester) async {
    final vehicles = FakeVehicleRepository();
    final drivers = FakeDriverRepository();
    final assignments = FakeAssignmentRepository(vehicles, drivers);
    await assignments.assign(vehicleId: 1, driverId: 2, vehicleVersion: 0);
    await _pumpApp(tester, repository: vehicles, drivers: drivers, assignments: assignments, route: AppRoutes.vehicles);

    expect(find.text('DRIVER'), findsOneWidget);
    expect(find.descendant(of: find.byType(DataTable), matching: find.text('Karim Mia')), findsOneWidget);
  });

  testWidgets('setting an assigned vehicle Inactive shows the unassign message, not a duplicate-number error', (tester) async {
    final vehicles = FakeVehicleRepository();
    final drivers = FakeDriverRepository();
    final assignments = FakeAssignmentRepository(vehicles, drivers);
    await assignments.assign(vehicleId: 1, driverId: 2, vehicleVersion: 0);
    await _pumpApp(tester, repository: vehicles, drivers: drivers, assignments: assignments, route: AppRoutes.editVehicle(1));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Inactive'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Unassign the driver before setting the vehicle to Inactive'), findsOneWidget);
    expect(find.textContaining('already registered'), findsNothing);
    expect(find.text('Edit Vehicle'), findsOneWidget); // stayed on the form, nothing lost
  });

  testWidgets('editing a vehicle does not unassign its driver', (tester) async {
    final vehicles = FakeVehicleRepository();
    final drivers = FakeDriverRepository();
    final assignments = FakeAssignmentRepository(vehicles, drivers);
    await assignments.assign(vehicleId: 1, driverId: 2, vehicleVersion: 0);
    await _pumpApp(tester, repository: vehicles, drivers: drivers, assignments: assignments, route: AppRoutes.editVehicle(1));

    await tester.enterText(find.widgetWithText(TextFormField, 'Model'), 'LPT 1618');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Karim Mia'), findsWidgets); // back on the vehicle page, still driven by Karim
    expect(find.text('No driver assigned'), findsNothing);
  });

  testWidgets('deleting a vehicle with history shows the server\'s reason and keeps the vehicle', (tester) async {
    await _pumpApp(tester, repository: _VehiclesWithHistory(), route: AppRoutes.vehicle(1));

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.textContaining('has assignment history and cannot be deleted'), findsOneWidget);
    expect(find.text('Edit'), findsWidgets); // still on the vehicle's page
  });

  // ---------------- Maintenance ----------------

  testWidgets('adding a maintenance record shows it with the total and the next service', (tester) async {
    final maintenance = FakeMaintenanceRepository();
    final vehicles = await _pumpApp(tester, maintenance: maintenance, route: AppRoutes.vehicle(1));
    expect(find.text('No maintenance recorded yet'), findsOneWidget);

    await _fillRecord(tester, nextDue: true);
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));

    expect(find.text('Total cost: BDT 1,500.50'), findsOneWidget);
    expect(find.text('Dhaka Motors'), findsOneWidget);
    expect(find.textContaining('Next service: Oil change'), findsOneWidget);
    expect(find.widgetWithText(ServiceDueBadge, 'Scheduled'), findsOneWidget);
    expect(find.text('Maintenance record saved'), findsOneWidget);
    // The box was not ticked: the vehicle is untouched.
    expect((await vehicles.getById(1)).status, VehicleStatus.active);
  });

  testWidgets('ticking the box also sets the vehicle to Maintenance', (tester) async {
    final vehicles = await _pumpApp(tester, route: AppRoutes.vehicle(1));

    await _fillRecord(tester);
    await _press(tester, find.widgetWithText(CheckboxListTile, 'Set vehicle to Maintenance'));
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));

    expect((await vehicles.getById(1)).status, VehicleStatus.maintenance);
    expect(find.textContaining('is now in Maintenance'), findsOneWidget);
    expect(find.textContaining('Only Active vehicles can have a driver'), findsOneWidget); // the page shows the new status
  });

  testWidgets('a status change that fails says so and keeps the record', (tester) async {
    final maintenance = FakeMaintenanceRepository();
    await _pumpApp(tester, repository: _StaleRepository(), maintenance: maintenance, route: AppRoutes.vehicle(1));

    await _fillRecord(tester);
    await _press(tester, find.widgetWithText(CheckboxListTile, 'Set vehicle to Maintenance'));
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));

    expect(find.textContaining('The record was saved, but the vehicle status was not changed.'), findsOneWidget);
    expect(maintenance.recordsOf(1), hasLength(1));
  });

  testWidgets('a vehicle that is not Active is not offered the status change', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicle(3)); // already in maintenance

    await _press(tester, find.widgetWithText(FilledButton, 'Add record'));

    expect(find.text('Add maintenance record'), findsOneWidget);
    expect(find.text('Set vehicle to Maintenance'), findsNothing);
  });

  testWidgets('an incomplete record is not saved and each problem is named', (tester) async {
    final maintenance = FakeMaintenanceRepository();
    await _pumpApp(tester, maintenance: maintenance, route: AppRoutes.vehicle(1));
    await _press(tester, find.widgetWithText(FilledButton, 'Add record'));

    await tester.enterText(find.widgetWithText(TextFormField, 'Cost (BDT)'), '1.005');
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));

    expect(find.text('Choose the type'), findsOneWidget);
    expect(find.text('Enter an amount such as 1500 or 1500.50'), findsOneWidget);
    expect(find.text('Enter the workshop or vendor'), findsOneWidget);
    expect(maintenance.recordsOf(1), isEmpty);
  });

  testWidgets('a refused save keeps the dialog and what was typed', (tester) async {
    final maintenance = _FlakyMaintenance()..refuse = true;
    await _pumpApp(tester, maintenance: maintenance, route: AppRoutes.vehicle(1));

    await _fillRecord(tester);
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));

    expect(find.text('Service date cannot be in the future'), findsOneWidget);
    expect(find.text('Add maintenance record'), findsOneWidget);
    expect(find.text('Dhaka Motors'), findsOneWidget);

    maintenance.refuse = false;
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));
    expect(find.text('Add maintenance record'), findsNothing);
    expect(maintenance.recordsOf(1), hasLength(1));
  });

  testWidgets('a record can be edited, and deleting it asks first', (tester) async {
    final maintenance = FakeMaintenanceRepository();
    await maintenance.create(
        1, MaintenanceRecord(serviceDate: DateTime(2026, 1, 3), type: MaintenanceType.repair, cost: 100, vendor: 'Old Garage'));
    await _pumpApp(tester, maintenance: maintenance, route: AppRoutes.vehicle(1));

    await _press(tester, find.byTooltip('Edit Repair of 3 Jan 2026'));
    expect(find.text('Edit maintenance record'), findsOneWidget);
    expect(find.text('Set vehicle to Maintenance'), findsNothing); // only offered when adding
    await tester.enterText(find.widgetWithText(TextFormField, 'Cost (BDT)'), '250');
    await _press(tester, find.widgetWithText(FilledButton, 'Save record'));
    expect(find.text('Total cost: BDT 250.00'), findsOneWidget);

    await _press(tester, find.byTooltip('Delete Repair of 3 Jan 2026'));
    await _press(tester, find.widgetWithText(TextButton, 'Cancel'));
    expect(maintenance.recordsOf(1), hasLength(1));

    await _press(tester, find.byTooltip('Delete Repair of 3 Jan 2026'));
    await _press(tester, find.widgetWithText(FilledButton, 'Delete record'));
    expect(maintenance.recordsOf(1), isEmpty);
    expect(find.text('No maintenance recorded yet'), findsOneWidget);
  });

  testWidgets('a history that cannot load says why and can be retried', (tester) async {
    final maintenance = _FlakyMaintenance()..failLoading = true;
    await _pumpApp(tester, maintenance: maintenance, route: AppRoutes.vehicle(1));
    expect(find.textContaining('Could not load the maintenance history. Cannot reach the server.'), findsOneWidget);

    maintenance.failLoading = false;
    await _press(tester, find.widgetWithText(TextButton, 'Try again'));

    expect(find.text('No maintenance recorded yet'), findsOneWidget);
  });

  // ---------------- Documents ----------------

  testWidgets('uploading a document adds a row with its badge', (tester) async {
    final documents = FakeDocumentRepository();
    final files = FakeFileAccess()..next = PickedFile('insurance.pdf', _pdf);
    await _pumpApp(tester, documents: documents, files: files, route: AppRoutes.vehicle(1));
    expect(find.text('No documents uploaded yet'), findsOneWidget);

    await _startUpload(tester);
    expect(find.text('insurance.pdf (13 bytes)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Document number (optional)'), 'INS-77');
    await _press(tester, find.byTooltip('Choose expiry date'));
    await _press(tester, find.text('OK')); // the picker opens a year ahead
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));

    expect(find.text('Upload a document'), findsNothing);
    expect(find.text('Document uploaded'), findsOneWidget);
    expect(_inDocuments(find.text('INS-77')), findsOneWidget);
    expect(_inDocuments(find.text('insurance.pdf')), findsOneWidget);
    expect(_inDocuments(find.text('Valid')), findsOneWidget);
    expect(documents.documentsOf(1).single.type, DocumentType.insurance);
  });

  testWidgets('each document shows its state in words', (tester) async {
    final documents = FakeDocumentRepository();
    final today = DateUtils.dateOnly(DateTime.now());
    Future<void> add(DocumentType type, DateTime? expiry) =>
        documents.upload(1, DocumentDraft(type: type, expiryDate: expiry), PickedFile('a.pdf', _pdf));
    await add(DocumentType.registration, today.add(const Duration(days: 200)));
    await add(DocumentType.taxToken, today.add(const Duration(days: 10)));
    await add(DocumentType.fitness, today.subtract(const Duration(days: 1)));
    await add(DocumentType.insurance, today.subtract(const Duration(days: 40)));
    await add(DocumentType.insurance, today.add(const Duration(days: 300))); // the renewal
    await add(DocumentType.other, null);
    await _pumpApp(tester, documents: documents, route: AppRoutes.vehicle(1));

    expect(_inDocuments(find.text('Valid')), findsNWidgets(2));
    expect(_inDocuments(find.text('Expiring soon')), findsOneWidget);
    expect(_inDocuments(find.text('Expired')), findsOneWidget);
    expect(_inDocuments(find.text('Replaced')), findsOneWidget);
    expect(_inDocuments(find.text('No expiry date')), findsOneWidget);
  });

  testWidgets('a cancelled picker changes nothing, and a file is required', (tester) async {
    final documents = FakeDocumentRepository();
    await _pumpApp(tester, documents: documents, files: FakeFileAccess(), route: AppRoutes.vehicle(1));

    await _startUpload(tester); // the picker returns nothing
    expect(find.text('No file chosen'), findsOneWidget);
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));

    expect(find.text('Choose a file'), findsOneWidget);
    expect(documents.uploads, 0);
  });

  testWidgets('a file that is too big or of the wrong type is refused before sending', (tester) async {
    final documents = FakeDocumentRepository();
    final files = FakeFileAccess()..next = PickedFile('big.pdf', Uint8List(5 * 1024 * 1024 + 1));
    await _pumpApp(tester, documents: documents, files: files, route: AppRoutes.vehicle(1));

    await _startUpload(tester);
    expect(find.text('The file must be 5 MB or smaller'), findsOneWidget);
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));
    expect(documents.uploads, 0);

    files.next = PickedFile('photo.heic', _pdf);
    await _press(tester, find.widgetWithText(OutlinedButton, 'Choose file'));
    expect(find.text('Only PDF, JPEG and PNG files are allowed'), findsOneWidget);
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));
    expect(documents.uploads, 0);

    files.next = PickedFile('exactly.PDF', Uint8List(5 * 1024 * 1024));
    await _press(tester, find.widgetWithText(OutlinedButton, 'Choose file'));
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));
    expect(documents.uploads, 1);
  });

  testWidgets('a refused upload keeps the dialog, the file and what was typed', (tester) async {
    final documents = _FlakyDocuments()..refuse = true;
    final files = FakeFileAccess()..next = PickedFile('scan.pdf', _pdf);
    await _pumpApp(tester, documents: documents, files: files, route: AppRoutes.vehicle(1));

    await _startUpload(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Document number (optional)'), 'TT-9');
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));

    expect(find.text('Only PDF, JPEG and PNG files are allowed'), findsOneWidget);
    expect(find.text('Upload a document'), findsOneWidget);
    expect(find.text('scan.pdf (13 bytes)'), findsOneWidget);
    expect(find.text('TT-9'), findsOneWidget);

    documents.refuse = false;
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));
    expect(find.text('Upload a document'), findsNothing);
    expect(documents.documentsOf(1).single.documentNumber, 'TT-9');
  });

  testWidgets('a second click while uploading does nothing', (tester) async {
    final documents = _FlakyDocuments()..gate = Completer<void>();
    final files = FakeFileAccess()..next = PickedFile('scan.pdf', _pdf);
    await _pumpApp(tester, documents: documents, files: files, route: AppRoutes.vehicle(1));

    await _startUpload(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Upload'));
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Uploading…'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Uploading…'));
    await tester.pump();

    documents.gate!.complete();
    await tester.pumpAndSettle();
    expect(documents.documentsOf(1), hasLength(1));
  });

  testWidgets('downloading saves the file under its name; a failure says why', (tester) async {
    final documents = _FlakyDocuments();
    await documents.upload(1, const DocumentDraft(type: DocumentType.fitness), PickedFile('বীমা.pdf', _pdf));
    final files = FakeFileAccess();
    await _pumpApp(tester, documents: documents, files: files, route: AppRoutes.vehicle(1));

    await _press(tester, find.byTooltip('Download Fitness (বীমা.pdf)'));
    expect(files.saved.single.$1, 'বীমা.pdf');
    expect(files.saved.single.$2, _pdf);

    documents.failDownload = true;
    await _press(tester, find.byTooltip('Download Fitness (বীমা.pdf)'));
    expect(find.text('Could not download the document. Document not found'), findsOneWidget);
    expect(files.saved, hasLength(1));
  });

  testWidgets('deleting a document asks first', (tester) async {
    final documents = FakeDocumentRepository();
    await documents.upload(1, const DocumentDraft(type: DocumentType.insurance), PickedFile('scan.pdf', _pdf));
    await _pumpApp(tester, documents: documents, route: AppRoutes.vehicle(1));

    await _press(tester, find.byTooltip('Delete Insurance (scan.pdf)'));
    await _press(tester, find.widgetWithText(TextButton, 'Cancel'));
    expect(documents.documentsOf(1), hasLength(1));

    await _press(tester, find.byTooltip('Delete Insurance (scan.pdf)'));
    await _press(tester, find.widgetWithText(FilledButton, 'Delete document'));
    expect(documents.documentsOf(1), isEmpty);
    expect(find.text('No documents uploaded yet'), findsOneWidget);
  });

  testWidgets('documents that cannot load say why and can be retried', (tester) async {
    final documents = _FlakyDocuments()..failLoading = true;
    await _pumpApp(tester, documents: documents, route: AppRoutes.vehicle(1));
    expect(find.textContaining('Could not load the documents. Cannot reach the server.'), findsOneWidget);

    documents.failLoading = false;
    await _press(tester, _inDocuments(find.widgetWithText(TextButton, 'Try again')));
    expect(find.text('No documents uploaded yet'), findsOneWidget);
  });

  testWidgets('the documents card fits an 800 px window', (tester) async {
    final documents = FakeDocumentRepository();
    await documents.upload(1, DocumentDraft(type: DocumentType.routePermit, documentNumber: 'RP-${'9' * 40}',
        issueDate: DateTime(2026, 1, 1), expiryDate: DateTime(2027, 1, 1)), PickedFile('${'long name ' * 9}.pdf', _pdf));
    await _pumpApp(tester, documents: documents, route: AppRoutes.vehicle(1), size: const Size(800, 1000));
    expect(tester.takeException(), isNull);
    await _startUpload(tester, chooseFile: false);
    expect(tester.takeException(), isNull);
  });

  // ---------- dashboard ----------

  FakeDashboardRepository busyDashboard() {
    final now = DateTime.now();
    final repo = FakeDashboardRepository();
    repo.dashboard = Dashboard(
      vehicles: VehicleSummary(
          total: 10, byStatus: {VehicleStatus.active: 7, VehicleStatus.maintenance: 2, VehicleStatus.inactive: 1}),
      documents: DueList(expired: 1, expiringSoon: 0, items: [
        DocumentDue(
            vehicleId: 3,
            vehicleNumber: 'CHATTA METRO-GA-14-1022',
            documentId: 11,
            type: DocumentType.insurance,
            expiryDate: DateTime(2026, 11, 30),
            status: LicenceStatus.expired),
      ]),
      licences: DueList(expired: 25, expiringSoon: 0, items: [
        for (var i = 0; i < 20; i++)
          LicenceDue(
              driverId: 1,
              fullName: i == 0 ? 'Rahim Uddin' : 'Driver $i',
              licenceExpiry: DateTime(2026, 11, 1),
              status: LicenceStatus.expired),
      ]),
      services: const DueList(expired: 0, expiringSoon: 0, items: []),
      costByMonth: [
        for (var m = 7; m <= 12; m++) MonthCost(month: DateTime(2026, m), total: m == 12 ? 12500 : 0),
      ],
      recentActivity: [
        ActivityEvent(
            id: 2,
            occurredAt: now,
            action: 'DOWNLOAD',
            entity: 'document',
            entityId: 11,
            vehicleId: 3,
            vehicleNumber: 'CHATTA METRO-GA-14-1022'),
        ActivityEvent(
            id: 1,
            occurredAt: now.subtract(const Duration(hours: 1)),
            actor: 'admin@stark.local',
            action: 'DELETE',
            entity: 'vehicle',
            entityId: 99,
            vehicleId: 99),
      ],
    );
    return repo;
  }

  testWidgets('the dashboard shows fleet counts, what is due, costs and recent activity', (tester) async {
    final semantics = tester.ensureSemantics(); // the chart's bars are read by their labels
    await _pumpApp(tester, dashboard: busyDashboard());

    expect(find.byType(StatCard), findsNWidgets(4));
    expect(find.text('CHATTA METRO-GA-14-1022'), findsWidgets);
    expect(find.text('1 expired'), findsOneWidget);
    expect(find.text('Showing 20 of 25'), findsOneWidget);
    expect(find.text('Nothing due in the next 30 days'), findsOneWidget); // services
    // Six bars, each with its value as text, zero months included.
    for (final month in ['July', 'August', 'September', 'October', 'November']) {
      expect(find.bySemanticsLabel('$month 2026: BDT 0.00'), findsOneWidget, reason: month);
    }
    expect(find.bySemanticsLabel('December 2026: BDT 12,500.00'), findsOneWidget);
    // A viewer's feed has no actor; a deleted vehicle is named as such.
    expect(find.textContaining('Someone downloaded a document of CHATTA METRO-GA-14-1022'), findsOneWidget);
    expect(find.text('admin@stark.local deleted a vehicle'), findsOneWidget);
    semantics.dispose(); // in the body: the end-of-test check runs before tear-downs
  });

  testWidgets('dashboard card titles are headings of their own, not the whole card', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpApp(tester, dashboard: busyDashboard());
    for (final title in ['Documents', 'Driving licences', 'Services', 'Recent activity']) {
      expect(tester.getSemantics(find.text(title)), isSemantics(label: title, isHeader: true), reason: title);
    }
    expect(tester.getSemantics(find.text('Maintenance cost, last 6 months (BDT)')),
        isSemantics(label: 'Maintenance cost, last 6 months (BDT)', isHeader: true));
    semantics.dispose();
  });

  testWidgets('a due document opens its vehicle', (tester) async {
    await _pumpApp(tester, dashboard: busyDashboard());

    await tester.tap(find.byTooltip('Open CHATTA METRO-GA-14-1022'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Back to vehicles'), findsOneWidget);
    expect(find.text('L200'), findsOneWidget); // vehicle 3's model, shown as a detail
  });

  testWidgets('a due licence opens its driver', (tester) async {
    await _pumpApp(tester, dashboard: busyDashboard());
    await tester.tap(find.byTooltip('Open Rahim Uddin'));
    await tester.pumpAndSettle();
    expect(find.text('DK1001'), findsWidgets);
  });

  testWidgets('an event of a deleted vehicle has no link', (tester) async {
    await _pumpApp(tester, dashboard: busyDashboard());
    final deleted = find.text('admin@stark.local deleted a vehicle');
    await tester.ensureVisible(deleted); // the feed sits below the fold
    await tester.pumpAndSettle();
    await tester.tap(deleted);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PageHeader, 'Dashboard'), findsOneWidget);
  });

  testWidgets('a failed dashboard load explains and can be retried', (tester) async {
    final repo = busyDashboard()..failure = const DataException('Server is down');
    await _pumpApp(tester, dashboard: repo);
    expect(find.textContaining('Server is down'), findsOneWidget);

    repo.failure = null;
    await tester.tap(find.widgetWithText(TextButton, 'Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(StatCard), findsNWidgets(4));
  });

  testWidgets('the sidebar highlights the page you are on', (tester) async {
    int selected() => tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex!;
    await _pumpApp(tester);
    expect(selected(), 0);
    await _pumpApp(tester, route: AppRoutes.vehicles);
    expect(selected(), 1);
    await _pumpApp(tester, route: AppRoutes.newVehicle);
    expect(selected(), 2);
    await _pumpApp(tester, route: AppRoutes.drivers);
    expect(selected(), 3);
    await _pumpApp(tester, route: AppRoutes.driver(1));
    expect(selected(), 3);
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PageHeader, 'Dashboard'), findsOneWidget);
  });

  testWidgets('the dashboard fits a tablet without overflow', (tester) async {
    await _pumpApp(tester, dashboard: busyDashboard(), size: const Size(800, 1000));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the sidebar is a drawer that navigates', (tester) async {
    await _pumpApp(tester, dashboard: busyDashboard(), size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PageHeader, 'Drivers'), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the main pages fit a phone without overflow', (tester) async {
    for (final route in [AppRoutes.vehicles, AppRoutes.newVehicle, AppRoutes.vehicle(1), AppRoutes.driver(1)]) {
      await _pumpApp(tester, route: route, size: const Size(390, 844));
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  // ---------- activity on the vehicle page ----------

  ActivityEvent vehicleEvent(int id, DateTime at, String action, String entity) => ActivityEvent(
      id: id,
      occurredAt: at,
      actor: 'admin@stark.local',
      action: action,
      entity: entity,
      entityId: id,
      vehicleId: 1,
      vehicleNumber: 'DHAKA METRO-GA-11-2345');

  Finder inActivity(Finder finder) => find.descendant(of: find.byType(ActivitySection), matching: finder);

  testWidgets('a vehicle page lists its activity newest first, 20 at a time', (tester) async {
    final dashboard = FakeDashboardRepository();
    final start = DateTime(2026, 11, 1, 9);
    dashboard.activity[1] = [
      for (var i = 1; i <= 21; i++) vehicleEvent(i, start.add(Duration(minutes: i)), 'UPDATE', 'vehicle'),
    ];
    dashboard.activity[1]!.first = vehicleEvent(1, start, 'CREATE', 'vehicle');
    await _pumpApp(tester, dashboard: dashboard, route: AppRoutes.vehicle(1));

    expect(inActivity(find.text('admin@stark.local updated vehicle DHAKA METRO-GA-11-2345')), findsNWidgets(20));
    expect(inActivity(find.text('admin@stark.local registered vehicle DHAKA METRO-GA-11-2345')), findsNothing);
    await tester.ensureVisible(inActivity(find.byTooltip('Next page')));
    await tester.pumpAndSettle();
    await tester.tap(inActivity(find.byTooltip('Next page')));
    await tester.pumpAndSettle();
    expect(inActivity(find.text('admin@stark.local registered vehicle DHAKA METRO-GA-11-2345')), findsOneWidget);
  });

  testWidgets('a vehicle with no stored activity says so', (tester) async {
    await _pumpApp(tester, route: AppRoutes.vehicle(1));
    expect(inActivity(find.text('No activity recorded yet')), findsOneWidget);
  });

  testWidgets('uploading a document reloads the activity', (tester) async {
    final dashboard = FakeDashboardRepository();
    dashboard.activity[1] = [vehicleEvent(1, DateTime(2026, 11, 1), 'CREATE', 'vehicle')];
    final files = FakeFileAccess()..next = PickedFile('insurance.pdf', _pdf);
    await _pumpApp(tester, dashboard: dashboard, files: files, route: AppRoutes.vehicle(1));
    expect(inActivity(find.textContaining('uploaded a document')), findsNothing);

    dashboard.activity[1]!.add(vehicleEvent(2, DateTime(2026, 11, 2), 'CREATE', 'document')); // what the server records
    await _startUpload(tester);
    await _press(tester, find.widgetWithText(FilledButton, 'Upload'));

    expect(inActivity(find.text('admin@stark.local uploaded a document for DHAKA METRO-GA-11-2345')), findsOneWidget);
  });
}
