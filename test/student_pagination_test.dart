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
}
