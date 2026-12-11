import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/utils/date_format.dart';

void main() {
  test('activity timestamps render human readable', () {
    expect(formatDateTime(DateTime(2026, 12, 12, 23, 55)), 'Dec 12, 2026 at 11:55 PM');
    expect(formatDateTime(DateTime(2026, 1, 2, 0, 5)), 'Jan 2, 2026 at 12:05 AM');
    expect(formatDateTime(DateTime(2026, 6, 1, 12)), 'Jun 1, 2026 at 12:00 PM');

    // Stored ISO strings, including date-only values that mean end of day.
    expect(formatRawDateTime('2026-12-12T23:55:00.000'), 'Dec 12, 2026 at 11:55 PM');
    expect(formatRawDateTime('2026-12-12'), 'Dec 12, 2026 at 11:59 PM');
    expect(formatRawDateTime('not a date'), 'not a date');
  });
}
