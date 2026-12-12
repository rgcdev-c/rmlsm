import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';

Future<AppStateController> _programHeadWithSubject({String id = 'c1'}) async {
  final state = AppStateController();
  state.setRole('program_head');
  await state.addCourse(
    id: id,
    subject: 'ADVMOB: Advanced Mobile Computing',
    sectionList: 'IT301',
    semester: '2nd Semester',
    schoolYear: '2026-2027',
    schedule: 'LEC: F 12:00 PM - 2:00 PM',
    inviteCode: '43167',
  );
  return state;
}

void main() {
  test('an assigned teacher can rename the subject; blank titles are ignored', () async {
    final state = await _programHeadWithSubject();
    state.setRole('teacher');

    await state.updateCourseSubject('c1', '  ADVMOB: Mobile Computing 2  ');
    expect(state.courses.single.subject, 'ADVMOB: Mobile Computing 2');

    await state.updateCourseSubject('c1', '   ');
    expect(state.courses.single.subject, 'ADVMOB: Mobile Computing 2');
  });

  test('renaming the master carries down to the deployed teacher copy', () async {
    final state = await _programHeadWithSubject();
    await state.addTeacherAccount(name: 'Romark Cacho', email: 'romark@grc.edu.ph');
    final deployed = await state.postCourseVersionForTeacher(
      teacherId: state.teachers.single.id,
      sourceCourseId: 'c1',
    );
    expect(deployed.course, isNotNull);

    await state.updateCourseSubject('c1', 'ADVMOB: Mobile Computing 2');

    final copies = state.allCourses.where((c) => c.sourceCourseId == 'c1');
    expect(copies, hasLength(1));
    expect(copies.single.subject, 'ADVMOB: Mobile Computing 2');
  });
}
