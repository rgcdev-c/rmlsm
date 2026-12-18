import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  test('Student.fromJson and formatRosterName normalize names to LAST NAME, FIRST NAME', () {
    final fromFields = Student.fromJson({
      'student_id': '2026-0001',
      'name': 'Juan Dela Cruz',
      'first_name': 'Juan',
      'last_name': 'Dela Cruz',
    });
    expect(fromFields.name, 'DELA CRUZ, JUAN');

    // Legacy row without first_name / last_name columns populated.
    final legacy = Student.fromJson({
      'student_id': '2026-0002',
      'name': 'Sarah Jane Abancio',
    });
    expect(legacy.name, 'ABANCIO, SARAH JANE');

    // Already formatted row stays clean.
    final already = Student.fromJson({
      'student_id': '2026-0003',
      'name': 'santos ,  maria ',
    });
    expect(already.name, 'SANTOS, MARIA');
  });

  test('student names include the middle initial and repair legacy swapped rows', () {
    final withInitial = Student.fromJson({
      'student_id': '2026-0010',
      'first_name': 'RONELLE JANE',
      'last_name': 'AGUNDIS',
      'middle_initial': 'A',
    });
    expect(withInitial.name, 'AGUNDIS, RONELLE JANE, A.');

    // Google "LAST, FIRST" + MI parked in the last-name field.
    final parkedInitial = Student.fromJson({
      'student_id': '2026-0011',
      'first_name': 'AGUNDIS, RONELLE JANE',
      'last_name': 'A.',
    });
    expect(parkedInitial.name, 'AGUNDIS, RONELLE JANE, A.');
    expect(parkedInitial.lastName, 'AGUNDIS');
    expect(parkedInitial.middleInitial, 'A');

    // First/last swapped with a trailing comma: first "ANZURES,", last "ACE JAN".
    final swapped = Student.fromJson({
      'student_id': '2026-0012',
      'first_name': 'ANZURES,',
      'last_name': 'ACE JAN',
    });
    expect(swapped.name, 'ANZURES, ACE JAN');

    // Trailing middle initial on the given name.
    final initialInFirst = Student.fromJson({
      'student_id': '2026-0013',
      'first_name': 'ADRIAN A.',
      'last_name': 'TATEL',
    });
    expect(initialInFirst.name, 'TATEL, ADRIAN, A.');

    // Legacy raw name with MI first.
    final raw = Student.fromJson({
      'student_id': '2026-0014',
      'name': 'A., AGUNDIS, RONELLE JANE',
    });
    expect(raw.name, 'AGUNDIS, RONELLE JANE, A.');
  });

  test('student rosters sort alphabetically A-Z by LAST NAME, FIRST NAME across getters', () async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: 'IT305', courseId: 'c1', inviteCode: '50305');

    await state.registerStudentProfile(
      studentId: '2026-0003',
      firstName: 'Maria',
      lastName: 'Santos',
      sectionId: 'sec-1',
      email: 'maria@grc.edu.ph',
    );
    await state.registerStudentProfile(
      studentId: '2026-0001',
      firstName: 'Sarah Jane',
      lastName: 'Abancio',
      sectionId: 'sec-1',
      email: 'sarah@grc.edu.ph',
    );
    await state.registerStudentProfile(
      studentId: '2026-0004',
      firstName: 'Zack',
      lastName: 'Abancio',
      sectionId: 'sec-1',
      email: 'zack@grc.edu.ph',
    );
    await state.registerStudentProfile(
      studentId: '2026-0002',
      firstName: 'Juan',
      lastName: 'Dela Cruz',
      sectionId: 'sec-1',
      email: 'juan@grc.edu.ph',
    );

    state.setActiveSection('sec-1');

    const expected = [
      'ABANCIO, SARAH JANE',
      'ABANCIO, ZACK',
      'DELA CRUZ, JUAN',
      'SANTOS, MARIA',
    ];

    expect(state.students.map((s) => s.name).toList(), expected);
    expect(state.studentsInSection('sec-1').map((s) => s.name).toList(), expected);
    expect(state.studentsForSheet(isLab: false).map((s) => s.name).toList(), expected);
    expect(state.allStudents.map((s) => s.name).toList(), expected);
  });
}
