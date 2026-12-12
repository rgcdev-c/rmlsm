import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  test('an assigned teacher can rename the subject; blank titles are ignored', () async {
    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'c1',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT301',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'LEC: F 12:00 PM - 2:00 PM',
      inviteCode: '43167',
    );
    state.setRole('teacher');

    await state.updateCourseSubject('c1', '  ADVMOB: Mobile Computing 2  ');
    expect(state.courses.single.subject, 'ADVMOB: Mobile Computing 2');

    await state.updateCourseSubject('c1', '   ');
    expect(state.courses.single.subject, 'ADVMOB: Mobile Computing 2');
  });
}
