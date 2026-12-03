import 'page.dart';
import 'vehicle.dart';

/// Columns the list can be sorted by. [apiName] is the backend's `sort` value (allow-list in vms-backend/API.md).
enum VehicleSortField {
  id('id'),
  vehicleNumber('vehicleNumber'),
  status('status'),
  company('company'),
  type('type'),
  brand('brand'),
  model('model');

  const VehicleSortField(this.apiName);
  final String apiName;
}

/// What the list is asking the server for: search text, filters, sort and page. Immutable; use [copyWith].
class VehicleQuery {
  const VehicleQuery({
    this.text = '',
    this.status,
    this.type,
    this.company,
    this.sort = VehicleSortField.id,
    this.ascending = true,
    this.page = 0,
    this.size = 20,
  });

  final String text;
  final VehicleStatus? status;
  final VehicleType? type;
  final String? company;
  final VehicleSortField sort;
  final bool ascending;

  /// Zero-based.
  final int page;
  final int size;

  /// True when search text or any filter narrows the list.
  bool get hasFilters => text.trim().isNotEmpty || status != null || type != null || company != null;

  /// The three filters are nullable, so they are passed as getters: `status: () => null` clears one.
  VehicleQuery copyWith({
    String? text,
    VehicleStatus? Function()? status,
    VehicleType? Function()? type,
    String? Function()? company,
    VehicleSortField? sort,
    bool? ascending,
    int? page,
  }) =>
      VehicleQuery(
        text: text ?? this.text,
        status: status != null ? status() : this.status,
        type: type != null ? type() : this.type,
        company: company != null ? company() : this.company,
        sort: sort ?? this.sort,
        ascending: ascending ?? this.ascending,
        page: page ?? this.page,
        size: size,
      );

  /// The same search and filters with no sort or page: for "clear filters".
  VehicleQuery withoutFilters() => VehicleQuery(sort: sort, ascending: ascending, size: size);
}

/// One page of vehicles.
typedef VehiclePage = ListPage<Vehicle>;

/// Fleet totals shown in the cards above the list (not affected by search or filters).
class VehicleSummary {
  const VehicleSummary({required this.total, required this.byStatus});

  final int total;
  final Map<VehicleStatus, int> byStatus;

  int count(VehicleStatus status) => byStatus[status] ?? 0;
}
