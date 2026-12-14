import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/views/admin_accounts_view.dart';

void main() {
  test('paginateItems slices pages and clamps out-of-range pages', () {
    final items = List.generate(14, (i) => 'student-$i');

    final p0 = paginateItems(items, 0, 10);
    expect(p0.items.length, 10);
    expect(p0.page, 0);
    expect(p0.totalPages, 2);
    expect(p0.startIndex, 0);
    expect(p0.endIndex, 10);

    final p1 = paginateItems(items, 1, 10);
    expect(p1.items, ['student-10', 'student-11', 'student-12', 'student-13']);
    expect(p1.page, 1);
    expect(p1.startIndex, 10);
    expect(p1.endIndex, 14);

    // Out-of-bounds page (e.g. after deleting last row on final page) clamps cleanly
    final clamped = paginateItems(items, 5, 10);
    expect(clamped.page, 1);
    expect(clamped.items.length, 4);

    final empty = paginateItems(<String>[], 0, 10);
    expect(empty.items, isEmpty);
    expect(empty.page, 0);
    expect(empty.totalPages, 1);
  });

  test('inferYearLevelFromSectionName extracts 1..4 year levels', () {
    expect(inferYearLevelFromSectionName('IT101'), 1);
    expect(inferYearLevelFromSectionName('IT204'), 2);
    expect(inferYearLevelFromSectionName('IT301'), 3);
    expect(inferYearLevelFromSectionName('BSCS-4A'), 4);
    expect(inferYearLevelFromSectionName('302'), 3);
    expect(inferYearLevelFromSectionName('Template'), isNull);
    expect(inferYearLevelFromSectionName(''), isNull);
  });

  test('formatLoginHours formats seconds into compact durations', () {
    expect(formatLoginHours(0), '0h');
    expect(formatLoginHours(-10), '0h');
    expect(formatLoginHours(45), '< 1m');
    expect(formatLoginHours(60), '1m');
    expect(formatLoginHours(2700), '45m');
    expect(formatLoginHours(3600), '1h');
    expect(formatLoginHours(8100), '2h 15m');
  });

  test('formatLastLogin formats relative and absolute timestamps', () {
    final now = DateTime(2026, 12, 14, 23, 54);
    expect(formatLastLogin(null, now: now), 'Never');
    expect(formatLastLogin(now.subtract(const Duration(seconds: 20)), now: now), 'Just now');
    expect(formatLastLogin(now.subtract(const Duration(minutes: 15)), now: now), '15m ago');
    expect(formatLastLogin(now.subtract(const Duration(hours: 4)), now: now), '4h ago');
    expect(formatLastLogin(now.subtract(const Duration(days: 3)), now: now), '3d ago');
    expect(
      formatLastLogin(DateTime(2026, 12, 1, 9, 5), now: now),
      'Dec 1, 2026 at 9:05 AM',
    );
  });
}
