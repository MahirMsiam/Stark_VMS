/// Calendar dates without a time of day (licence expiry etc.). The API speaks `YYYY-MM-DD`.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Reads `YYYY-MM-DD` as midnight local time. Throws [FormatException] for anything else.
DateTime parseIsoDate(String s) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (match == null) throw FormatException('Not a date: $s');
  return DateTime(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// For people: "1 May 2028".
String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// An instant from the API (ISO 8601 in UTC). Java may send more than microsecond digits; Dart reads only six.
DateTime parseInstant(String s) =>
    DateTime.parse(s.replaceFirstMapped(RegExp(r'(\.\d{6})\d+'), (m) => m[1]!));

/// For people, in the viewer's own time zone: "3 Dec 2026, 12:05".
String formatDateTime(DateTime instant) {
  final t = instant.toLocal();
  final minute = t.minute.toString().padLeft(2, '0');
  return '${formatDate(t)}, ${t.hour.toString().padLeft(2, '0')}:$minute';
}
