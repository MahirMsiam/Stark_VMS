import 'driver.dart';
import 'page.dart';

/// Columns the driver list can be sorted by. [apiName] is the backend's `sort` value.
enum DriverSortField {
  id('id'),
  fullName('fullName'),
  licenceExpiry('licenceExpiry'),
  status('status');

  const DriverSortField(this.apiName);
  final String apiName;
}

/// What the driver list is asking the server for. Immutable; use [copyWith].
class DriverQuery {
  const DriverQuery({
    this.text = '',
    this.status,
    this.licence,
    this.sort = DriverSortField.id,
    this.ascending = true,
    this.page = 0,
    this.size = 20,
  });

  final String text;
  final DriverStatus? status;
  final LicenceStatus? licence;
  final DriverSortField sort;
  final bool ascending;
  final int page;
  final int size;

  bool get hasFilters => text.trim().isNotEmpty || status != null || licence != null;

  /// The two filters are nullable, so they are passed as getters: `licence: () => null` clears one.
  DriverQuery copyWith({
    String? text,
    DriverStatus? Function()? status,
    LicenceStatus? Function()? licence,
    DriverSortField? sort,
    bool? ascending,
    int? page,
  }) =>
      DriverQuery(
        text: text ?? this.text,
        status: status != null ? status() : this.status,
        licence: licence != null ? licence() : this.licence,
        sort: sort ?? this.sort,
        ascending: ascending ?? this.ascending,
        page: page ?? this.page,
        size: size,
      );

  DriverQuery withoutFilters() => DriverQuery(sort: sort, ascending: ascending, size: size);
}

/// One page of drivers.
typedef DriverPage = ListPage<Driver>;
