/// "Dec 12, 2026 at 11:55 PM" for activity due/available timestamps.
String formatDateTime(DateTime dt) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
  final amPm = dt.hour >= 12 ? 'PM' : 'AM';
  final minute = dt.minute.toString().padLeft(2, '0');
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} at $hour:$minute $amPm';
}

/// Same as [formatDateTime] for stored ISO strings; date-only values mean end of day.
String formatRawDateTime(String raw) {
  final dt = DateTime.tryParse(raw.contains('T') ? raw : '${raw}T23:59:59');
  return dt == null ? raw : formatDateTime(dt);
}
