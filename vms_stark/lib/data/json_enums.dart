/// Dart `inUse` <-> API `IN_USE` (camelCase to SNAKE_CASE). One rule for every enum the API sends.
String apiName(Enum value) =>
    value.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase();

T parseEnum<T extends Enum>(List<T> values, Object? json) => values.firstWhere(
      (v) => apiName(v) == json,
      orElse: () => throw FormatException('Unknown value from API: $json'),
    );
