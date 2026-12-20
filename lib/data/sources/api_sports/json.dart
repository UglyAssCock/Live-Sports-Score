/// Defensive JSON readers: provider payloads frequently contain nulls,
/// numbers encoded as strings and missing objects.
typedef Json = Map<String, dynamic>;

Json jMap(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

List<dynamic> jList(Object? v) => v is List ? v : const [];

int? jInt(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('$v'.replaceAll('%', '').trim());
}

double? jDouble(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v'.trim());
}

String? jStr(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

bool jBool(Object? v) => v == true || v == 1 || v == 'true';

/// Parses either a unix timestamp (seconds) or an ISO-8601 string to UTC.
DateTime? jDate(Object? timestamp, [Object? iso]) {
  final ts = jInt(timestamp);
  if (ts != null && ts > 0) return DateTime.fromMillisecondsSinceEpoch(ts * 1000, isUtc: true);
  final s = jStr(iso);
  if (s == null) return null;
  return DateTime.tryParse(s)?.toUtc();
}
