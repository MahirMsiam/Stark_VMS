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
