import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';

AppStateController _state() => AppStateController()..setActiveSection('sec-1');

void main() {
  test('official roster import adds students and skips header rows', () async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: 'IT301', courseId: 'c1', inviteCode: '43167');

    final result = await state.importOfficialRosterText(
      sectionId: 'sec-1',
      rawText: 'NO,STUDENT ID,LAST NAME,FIRST NAME\n'
          '1,2024-0001,DELA CRUZ,JUAN\n'
          '2,2024-0002,SANTOS,MARIA',
    );

    expect(result.added, 2);
    expect(result.skipped, 1); // the header line
    expect(state.allStudents.map((s) => s.studentId),
        containsAll(['2024-0001', '2024-0002']));
  });

  test('grade status override is per sheet and survives submit + approve', () {
    final state = _state()..setRole('teacher');

    state.setStudentGradeOverride('sec-1', '2024-0001', 'inc', isLab: false);
    expect(state.studentGradeOverride('sec-1', '2024-0001', isLab: false), 'INC');
    expect(state.studentGradeOverride('sec-1', '2024-0001', isLab: true), isNull);

    state.submitGradeSheet('sec-1', GradingPeriod.midterm, isLab: false);
    expect(state.isSheetLocked('sec-1', GradingPeriod.midterm, isLab: false), isTrue);
    expect(state.isSheetLocked('sec-1', GradingPeriod.midterm, isLab: true), isFalse);

    state.setRole('program_head');
    state.approveGradeSheet('sec-1', GradingPeriod.midterm, isLab: false);
    expect(state.sheetApprovalFor('sec-1', GradingPeriod.midterm, isLab: false).status,
        'approved');
    expect(state.departmentHeadNameFor(sectionId: 'sec-1', isLab: false), isNotEmpty);
  });

  test('three unexcused absences raise the absence warning', () {
    final state = _state()..setRole('teacher');

    void addSession(int n, AttendanceStatus status) => state.saveAttendanceSession(
          AttendanceSession(
            id: 'sess-$n',
            title: 'Session $n',
            date: '2026-05-0$n',
            period: GradingPeriod.midterm,
            records: {'2024-0001': status},
          ),
        );

    addSession(1, AttendanceStatus.absent);
    addSession(2, AttendanceStatus.absent);
    expect(state.hasAbsenceWarning('2024-0001'), isFalse);

    addSession(3, AttendanceStatus.absent);
    expect(state.studentAbsenceCount('2024-0001'), 3);
    expect(state.hasAbsenceWarning('2024-0001'), isTrue);
  });

  test('a submitted sheet blocks score edits until reopened', () {
    final state = _state()..setRole('teacher');
    state.addActivity(Activity(
      id: 'act-1',
      title: 'Quiz 1',
      categoryName: 'Quizzes',
      hps: 100,
      date: '2026-05-10',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
    ));
    state.saveStudentScore('2024-0001', 'act-1', 50);
    state.submitGradeSheet('sec-1', GradingPeriod.midterm, isLab: false);

    state.saveStudentScore('2024-0001', 'act-1', 100);

    expect(
      state.scores.firstWhere((s) => s.studentId == '2024-0001' && s.activityId == 'act-1').rawScore,
      50,
    );
  });

  test('LEC and LAB attendance build independent gradebook columns', () async {
    final state = AppStateController()..setRole('program_head');
    await state.addCourse(
      id: 'c1',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT301',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'LEC: F 1:00 PM - 2:00 PM\nLAB: M 9:00 AM - 10:30 AM',
      inviteCode: '43167',
    );
    state.setRole('teacher');

    AttendanceSession session(String id, String date, {bool isLab = false}) =>
        AttendanceSession(
          id: id,
          title: id,
          date: date,
          period: GradingPeriod.midterm,
          isLab: isLab,
          records: const {'2024-0001': AttendanceStatus.present},
        );

    state.saveAttendanceSession(session('lec-1', '2026-05-10'));
    state.saveAttendanceSession(session('lab-1', '2026-05-11', isLab: true));

    final ids = state.activities.map((a) => a.id).toList();
    expect(ids.where((id) => id.startsWith('att_lab_')), hasLength(1));
    expect(ids.where((id) => id.startsWith('att_') && !id.startsWith('att_lab_')), hasLength(1));
  });

  test('student todo items flag missing work and skip finished requirements', () async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: 'IT301', courseId: 'c1', inviteCode: '43167');
    state.setActiveSection('sec-1');
    await state.registerStudentProfile(
      studentId: '2024-0001',
      firstName: 'Juan',
      lastName: 'Dela Cruz',
      sectionId: 'sec-1',
      email: 'juan@grc.edu.ph',
    );
    state.setRole('teacher');
    state.addActivity(Activity(
      id: 'a1',
      title: 'Discrete Quiz 1',
      categoryName: 'Quizzes',
      hps: 50,
      date: '2020-01-01',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
      questions: const [
        QuizQuestion(id: 'q1', type: 'true_false', questionText: 'T or F?', points: 50),
      ],
    ));
    state.setRole('student');

    final items = state.studentTodoItems('2024-0001');
    expect(items, hasLength(1));
    expect(items.single.isMissing, isTrue);
    expect(items.single.activity.title, 'Discrete Quiz 1');

    state.setRole('teacher');
    state.saveStudentScore('2024-0001', 'a1', 45);
    expect(state.studentTodoItems('2024-0001'), isEmpty);
  });

  test('work turned in after the due date is flagged late, earlier is not', () {
    final state = _state();
    final activity = Activity(
      id: 'act-1',
      title: 'Lab 1',
      categoryName: 'Laboratory',
      hps: 100,
      date: '2026-05-10',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
    );

    GradeRecord turnedIn(String iso) => GradeRecord(
          studentId: '2024-0001',
          activityId: 'act-1',
          rawScore: 0,
          answers: [
            QuizSubmissionAnswer(
              questionId: kAttachmentQuestionId,
              answerText: 'file.pdf',
              submittedAt: iso,
            ),
          ],
        );

    expect(state.isWorkTurnedInLate(turnedIn('2026-05-10T08:00:00Z'), activity), isFalse);
    expect(state.isWorkTurnedInLate(turnedIn('2026-05-12T08:00:00Z'), activity), isTrue);
    expect(state.isWorkTurnedInLate(null, activity), isFalse);
  });
}
