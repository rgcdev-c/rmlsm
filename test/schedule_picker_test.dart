import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/widgets/schedule_picker.dart';

void main() {
  test('a saved schedule reopens with its own days and times', () {
    final value = SchedulePickerValue.fromSchedule(
        'LEC: MW 9:00 AM - 10:30 AM | LAB: F 6:00 PM - 9:00 PM');

    expect(value.lecDays, {'M', 'W'});
    expect(value.lecStart, 9 * 60);
    expect(value.lecEnd, 10 * 60 + 30);
    expect(value.hasLab, isTrue);
    expect(value.labDays, {'F'});
    expect(value.labStart, 18 * 60);
    expect(value.labEnd, 21 * 60);
    expect(value.format(), 'LEC: MW 9:00 AM - 10:30 AM | LAB: F 6:00 PM - 9:00 PM');
  });

  test('Thursday, noon and midnight parse correctly', () {
    final thu = SchedulePickerValue.fromSchedule('LEC: Th 12:00 PM - 2:00 PM');
    expect(thu.lecDays, {'Th'});
    expect(thu.lecStart, 12 * 60);

    final midnight = SchedulePickerValue.fromSchedule('LEC: F 12:00 AM - 12:30 AM');
    expect(midnight.lecStart, 0);
    expect(midnight.lecEnd, 30);
  });
}
