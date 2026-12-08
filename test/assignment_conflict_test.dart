import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';

Course _course({
  required String id,
  required String subject,
  required String schedule,
  String semester = '1st Semester',
  String schoolYear = '2026-2027',
  bool isArchived = false,
}) =>
    Course(
      id: id,
      subject: subject,
      section: '301',
      semester: semester,
      schoolYear: schoolYear,
      schedule: schedule,
      inviteCode: 'CODE',
      enrolledStudentIds: const [],
      modules: const [],
      lessons: const [],
      attendanceSessions: const [],
      activities: const [],
      gradeTemplate: const GradeTemplate(id: 'd', name: 'd', categories: [], rules: []),
      isArchived: isArchived,
    );

void main() {
  test('detects conflict for same subject and class time in the same term', () {
    final a = _course(id: 'c1', subject: 'Discrete Mathematics', schedule: 'MW 9:00 AM - 10:30 AM');
    final b = _course(id: 'c2', subject: ' discrete mathematics ', schedule: 'mw  9:00 am - 10:30 am');
    expect(AppStateController.coursesConflict(a, b), isTrue);
  });

  test('detects conflict when assigning the exact same active course ID', () {
    final a = _course(id: 'math201', subject: 'Discrete Math', schedule: 'MW 9:00 AM');
    expect(AppStateController.coursesConflict(a, a), isTrue);
  });

  test('allows same subject at a different class time', () {
    final a = _course(id: 'c1', subject: 'Discrete Mathematics', schedule: 'MW 9:00 AM - 10:30 AM');
    final b = _course(id: 'c2', subject: 'Discrete Mathematics', schedule: 'TTh 1:00 PM - 2:30 PM');
    expect(AppStateController.coursesConflict(a, b), isFalse);
  });

  test('ignores archived courses from past terms', () {
    final a = _course(id: 'c1', subject: 'Discrete Mathematics', schedule: 'MW 9:00 AM', isArchived: true);
    final b = _course(id: 'c2', subject: 'Discrete Mathematics', schedule: 'MW 9:00 AM');
    expect(AppStateController.coursesConflict(a, b), isFalse);
  });
}
