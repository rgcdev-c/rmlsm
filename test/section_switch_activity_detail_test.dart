import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/activities_view.dart';
import 'package:gradecraft/views/student_view.dart';

void main() {
  testWidgets('hides synced attendance rows from Syllabus & Graded Activities and Student Tasks',
      (tester) async {
    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'c1',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: '301',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'M 8:00 AM - 10:00 AM',
      inviteCode: '11111',
    );
    await state.addSection(id: 'sec-1', name: '301', courseId: 'c1', inviteCode: '11111');
    await state.registerStudentProfile(
      studentId: '2026-0100',
      firstName: 'Test',
      lastName: 'Student',
      sectionId: 'sec-1',
      email: 'test@grc.edu.ph',
    );
    state.addActivity(const Activity(
      id: 'act-1',
      title: 'COR Upload',
      categoryName: 'Assignments',
      hps: 50,
      date: '2026-12-19',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
    ));
    state.addActivity(const Activity(
      id: 'att_sec-1_midterm',
      title: 'Attendance (1 sessions)',
      categoryName: 'Attendance',
      hps: 1,
      date: '2026-12-14',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
      activityType: 'Attendance-based activity',
    ));
    state.setActiveSection('sec-1');

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ActivitiesView(state: state)),
    ));
    await tester.pump();
    expect(find.text('COR Upload'), findsOneWidget);
    expect(find.text('Attendance (1 sessions)'), findsNothing);

    tester.view.physicalSize = const Size(580, 900);
    state.setPreviewStudent('2026-0100');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: StudentView(state: state, onNavigate: (_) {})),
    ));
    await tester.pump();
    expect(find.text('COR Upload'), findsOneWidget);
    expect(find.text('Attendance (1 sessions)'), findsNothing);
    expect(find.text('1 task'), findsOneWidget);
  });

  testWidgets('switching sections drops an activity open from the old section',
      (tester) async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: '301', courseId: 'c1', inviteCode: '11111');
    await state.addSection(id: 'sec-2', name: '302', courseId: 'c1', inviteCode: '22222');
    state.addActivity(const Activity(
      id: 'act-1',
      title: 'COR Upload',
      categoryName: 'Assignments',
      hps: 50,
      date: '2026-12-12',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
    ));
    state.setActiveSection('sec-1');

    // Wide enough for the two-column layout, so card overflows don't mask the
    // failure we're testing for.
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: state,
          builder: (_, __) => ActivitiesView(state: state),
        ),
      ),
    ));
    await tester.pump();

    await tester.tap(find.text('Evaluate & Grade'));
    await tester.pumpAndSettle();
    expect(find.text('Manual Grading Panel'), findsOneWidget);

    // The other section has no copy of this activity, so the detail view must
    // not stay open on a record that is not in the current section.
    state.setActiveSection('sec-2');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Manual Grading Panel'), findsNothing);
    expect(find.text('Syllabus & Graded Activities'), findsOneWidget);
  });
}
