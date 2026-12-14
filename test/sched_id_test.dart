import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  test('Sched ID must be exactly 5 numbers', () {
    final state = AppStateController();
    expect(state.validateSchedId('12345'), isNull);
    expect(state.validateSchedId(' 12345 '), isNull);
    expect(state.validateSchedId('1234'), isNotNull);
    expect(state.validateSchedId('123456'), isNotNull);
    expect(state.validateSchedId('12a45'), isNotNull);
    expect(state.validateSchedId(''), isNotNull);
  });

  test('resolveJoinSectionCode rejects invalid/archived codes and matches valid Sched ID', () async {
    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'advmob',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT303',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'M 8:00 AM - 10:00 AM',
      inviteCode: '41234',
    );
    await state.addSection(id: 'sec_advmob', courseId: 'advmob', name: 'IT303', inviteCode: '41234');

    expect(state.resolveJoinSectionCode('IT303').error, isNotNull);
    expect(state.resolveJoinSectionCode('99999').error, isNotNull);
    expect(state.resolveJoinSectionCode('41234').error, isNull);
    expect(state.resolveJoinSectionCode('41234').section?.name, 'IT303');

    await state.archiveCourse('advmob');
    expect(state.resolveJoinSectionCode('41234').error, contains('archived'));
  });

  test('deferred sign-in keeps LoginView mounted until Sched ID join finishes, and admin section enroll preserves prior classes', () async {
    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'sysarch',
      subject: 'SYSARCH: Systems Architecture',
      sectionList: 'IT303',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'T 8:00 AM - 10:00 AM',
      inviteCode: '50001',
    );
    await state.addSection(id: 'sec_sysarch', courseId: 'sysarch', name: 'IT303', inviteCode: '50001');
    final firstSecId = state.sections.first.id;

    await state.addCourse(
      id: 'advmob',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT303',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'F 8:00 AM - 10:00 AM',
      inviteCode: '50002',
    );
    await state.addSection(id: 'sec_advmob', courseId: 'advmob', name: 'IT303', inviteCode: '50002');
    final secondSecId = state.sections.last.id;

    await state.registerStudentProfile(
      studentId: '2024-07-00999',
      firstName: 'Juan',
      lastName: 'Dela Cruz',
      sectionId: '',
      email: 'juan@grc.edu.ph',
      completeSignIn: false,
    );
    expect(state.isAuthenticated, isFalse);

    final err = await state.joinSectionByCode('50001', studentIdOverride: '2024-07-00999');
    expect(err, isNull);
    state.completeStudentSignIn();
    expect(state.isAuthenticated, isTrue);
    expect(state.isStudentInSection('2024-07-00999', firstSecId), isTrue);

    // Switch to Super Admin and enroll the student into ADVMOB without losing SYSARCH.
    await state.handleTeacherSignIn(userId: 'sa', email: kSuperAdminEmail, displayName: 'Admin');
    expect(state.isSuperAdmin, isTrue);

    final ok = await state.moveStudentToSection('2024-07-00999', secondSecId);
    expect(ok, isTrue);
    expect(state.isStudentInSection('2024-07-00999', firstSecId), isTrue);
    expect(state.isStudentInSection('2024-07-00999', secondSecId), isTrue);
    expect(state.enrolledSectionIdsFor('2024-07-00999'), containsAll([firstSecId, secondSecId]));
  });

  test('Student View preview enrolls unenrolled student and prefers active teacher-assigned section over archived/orphan copies', () async {
    final state = AppStateController();
    state.setRole('program_head');

    // Stale/archived or unassigned older course sharing the same Sched ID 41234
    await state.addCourse(
      id: 'advmob_old',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'Template',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'M 8:00 AM - 10:00 AM',
      inviteCode: '41234',
    );
    await state.addSection(id: 'sec_old', courseId: 'advmob_old', name: 'IT303', inviteCode: '41234');

    // Active assigned teacher course with Sched ID 41234
    await state.addCourse(
      id: 'advmob_live',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT303',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'F 8:00 AM - 10:00 AM',
      inviteCode: '41234',
    );
    await state.addSection(id: 'sec_live', courseId: 'advmob_live', name: 'IT303', inviteCode: '41234');
    await state.addTeacherAccount(name: 'Romark Cacho', email: 'romark@grc.edu.ph');
    await state.setTeacherCourses(state.teachers.single.id, ['advmob_live']);

    // Register a student with 0 classes
    await state.registerStudentProfile(
      studentId: '2024-07-00888',
      firstName: 'Maria',
      lastName: 'Santos',
      sectionId: '',
      email: 'maria@grc.edu.ph',
    );

    // Super Admin switches to Student View to test enrolling Maria by Sched ID
    await state.handleTeacherSignIn(userId: 'sa', email: kSuperAdminEmail, displayName: 'Admin');
    state.setPersona('student');
    state.setPreviewStudent('2024-07-00888');
    expect(state.courses, isEmpty);

    final err = await state.joinSectionByCode('41234');
    expect(err, isNull);
    expect(state.activeStudentId, '2024-07-00888');
    expect(state.activeCourseId, 'advmob_live');
    expect(state.isStudentInSection('2024-07-00888', 'sec_live'), isTrue);
    expect(state.isStudentInSection('2024-07-00888', 'sec_old'), isFalse);
  });
}
