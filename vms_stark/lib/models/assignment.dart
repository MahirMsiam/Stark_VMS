/// One line of a vehicle's assignment history: who drove it, from when to when, and who made the change.
class Assignment {
  const Assignment({
    required this.id,
    required this.vehicleId,
    required this.vehicleNumber,
    required this.driverId,
    required this.driverName,
    required this.assignedAt,
    this.endedAt,
    required this.assignedBy,
    this.endedBy,
  });

  final int id;
  final int vehicleId;
  final String vehicleNumber;
  final int driverId;
  final String driverName;

  /// Instants (UTC). Show them with `formatDateTime`, which converts to the viewer's time zone.
  final DateTime assignedAt;
  final DateTime? endedAt;
  final String assignedBy;
  final String? endedBy;

  /// The assignment that is in force now.
  bool get isCurrent => endedAt == null;
}
