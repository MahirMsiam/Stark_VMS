import 'driver.dart';
import 'maintenance.dart';
import 'vehicle_query.dart';
import 'vehicle_document.dart';

/// Full counts of what is overdue and what falls due within 30 days, plus the most urgent items (at most 20,
/// earliest first). Statuses read like a licence: expired = overdue.
class DueList<T> {
  const DueList({required this.expired, required this.expiringSoon, required this.items});

  final int expired;
  final int expiringSoon;
  final List<T> items;

  int get total => expired + expiringSoon;
}

class DocumentDue {
  const DocumentDue({
    required this.vehicleId,
    required this.vehicleNumber,
    required this.documentId,
    required this.type,
    required this.expiryDate,
    required this.status,
  });

  final int vehicleId;
  final String vehicleNumber;
  final int documentId;
  final DocumentType type;
  final DateTime expiryDate;
  final LicenceStatus status;
}

/// Name and date only: the API never sends licence numbers or phones here.
class LicenceDue {
  const LicenceDue({required this.driverId, required this.fullName, required this.licenceExpiry, required this.status});

  final int driverId;
  final String fullName;
  final DateTime licenceExpiry;
  final LicenceStatus status;
}

class ServiceDue {
  const ServiceDue({
    required this.vehicleId,
    required this.vehicleNumber,
    required this.recordId,
    required this.type,
    required this.dueDate,
    required this.status,
  });

  final int vehicleId;
  final String vehicleNumber;
  final int recordId;
  final MaintenanceType type;
  final DateTime dueDate;
  final LicenceStatus status;
}

/// Maintenance spend in one calendar month, in BDT. [month] is the month's first day.
class MonthCost {
  const MonthCost({required this.month, required this.total});

  final DateTime month;
  final double total;
}

/// One stored audit event. [actor] is null for viewers (only admins see who made a change); [vehicleNumber] is null
/// when the event concerns no vehicle or the vehicle has been deleted.
class ActivityEvent {
  const ActivityEvent({
    required this.id,
    required this.occurredAt,
    this.actor,
    required this.action,
    required this.entity,
    required this.entityId,
    this.vehicleId,
    this.vehicleNumber,
  });

  final int id;
  final DateTime occurredAt;
  final String? actor;

  /// CREATE, UPDATE, DELETE, ASSIGN, UNASSIGN or DOWNLOAD.
  final String action;

  /// vehicle, driver, maintenance or document.
  final String entity;
  final int entityId;
  final int? vehicleId;
  final String? vehicleNumber;
}

/// Everything the dashboard shows. [costByMonth] always has 6 months, oldest first.
class Dashboard {
  const Dashboard({
    required this.vehicles,
    required this.documents,
    required this.licences,
    required this.services,
    required this.costByMonth,
    required this.recentActivity,
  });

  final VehicleSummary vehicles;
  final DueList<DocumentDue> documents;
  final DueList<LicenceDue> licences;
  final DueList<ServiceDue> services;
  final List<MonthCost> costByMonth;
  final List<ActivityEvent> recentActivity;
}
