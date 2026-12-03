import 'driver.dart';
import 'page.dart';

/// Values match the backend's MaintenanceType (ROUTINE_SERVICE, ...).
enum MaintenanceType {
  routineService('Routine service'),
  oilChange('Oil change'),
  tyres('Tyres'),
  battery('Battery'),
  repair('Repair'),
  bodyWork('Body work'),
  inspection('Inspection'),
  other('Other');

  const MaintenanceType(this.label);
  final String label;
}

/// One piece of work done on a vehicle.
class MaintenanceRecord {
  const MaintenanceRecord({
    this.id,
    required this.serviceDate,
    required this.type,
    required this.cost,
    required this.vendor,
    this.notes,
    this.nextServiceDue,
    this.version,
  });

  final int? id;

  /// Date only.
  final DateTime serviceDate;
  final MaintenanceType type;

  /// In BDT. Shown and sent back, never added up here: the server does the sums.
  final double cost;
  final String vendor;
  final String? notes;
  final DateTime? nextServiceDue;

  /// Sent back on edit so a change made by someone else meanwhile is refused.
  final int? version;
}

/// The next service a vehicle needs. [status] reads like a licence: expired = overdue.
class NextService {
  const NextService({required this.type, required this.dueDate, required this.status});

  final MaintenanceType type;
  final DateTime dueDate;
  final LicenceStatus status;
}

/// One page of a vehicle's history plus the figures that cover all of it.
class MaintenanceHistory {
  const MaintenanceHistory({required this.records, required this.totalCost, this.nextService});

  final ListPage<MaintenanceRecord> records;
  final double totalCost;
  final NextService? nextService;
}

/// 1234567.5 -> "1,234,567.50".
String formatMoney(double amount) {
  final parts = amount.toStringAsFixed(2).split('.');
  final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
  return '$grouped.${parts[1]}';
}
