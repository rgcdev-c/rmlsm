import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/services/load_assignment_parser.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/activities_view.dart';
import 'package:gradecraft/views/student_view.dart';

void main() {
  test('Activity publishAt round-trips through JSON and gates isLive / countsTowardGrade', () {
    final futureIso = DateTime.now().add(const Duration(hours: 6)).toIso8601String();
    final pastIso = DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String();

    final scheduled = Activity(
      id: 'act_100_sec1',
      title: 'Assignment: Lab 1',
      categoryName: 'Assignments',
      hps: 50,
      date: DateTime.now().add(const Duration(days: 3)).toIso8601String(),
      period: GradingPeriod.midterm,
      sectionId: 'sec1',
      publishAt: futureIso,
      isPublished: true,
    );

    final roundTripped = Activity.fromJson(scheduled.toJson());
    expect(roundTripped.publishAt, futureIso);
    expect(roundTripped.isScheduled, isTrue);
    expect(roundTripped.isLive, isFalse);
    expect(roundTripped.countsTowardGrade, isFalse);

    final alreadyPosted = roundTripped.copyWith(publishAt: pastIso);
    expect(alreadyPosted.isScheduled, isFalse);
    expect(alreadyPosted.isLive, isTrue);
    expect(alreadyPosted.countsTowardGrade, isTrue);
  });

  testWidgets(
      'editing a section activity locks Assign To to that section and leaves other sections untouched',
      (tester) async {
    final state = AppStateController();
    await state.importLoadAssignmentSections(const [
      ParsedLoadSection(
        subjectCode: 'ADVMOB',
        subjectTitle: 'Advanced Mobile Computing',
        sectionName: 'IT305',
        lecSchedId: '50305',
      ),
      ParsedLoadSection(
        subjectCode: 'ADVMOB',
        subjectTitle: 'Advanced Mobile Computing',
        sectionName: 'IT306',
        lecSchedId: '50306',
      ),
    ]);

    final sec305 = state.sections.firstWhere((s) => s.name == 'IT305');
    final sec306 = state.sections.firstWhere((s) => s.name == 'IT306');
    final dueIso = DateTime.now().add(const Duration(days: 2)).toIso8601String();

    await state.addActivity(Activity(
      id: 'act_999_${sec305.id}',
      title: 'Assignment: Lab 1',
      categoryName: 'Assignments',
      hps: 50,
      date: dueIso,
      period: GradingPeriod.midterm,
      sectionId: sec305.id,
      instructions: 'Original instructions',
      activityType: 'Assignment',
    ));
    await state.addActivity(Activity(
      id: 'act_999_${sec306.id}',
      title: 'Assignment: Lab 1',
      categoryName: 'Assignments',
      hps: 50,
      date: dueIso,
      period: GradingPeriod.midterm,
      sectionId: sec306.id,
      instructions: 'Original instructions',
      activityType: 'Assignment',
    ));

    state.setActiveSection(sec305.id);

    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ActivitiesView(state: state)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Evaluate & Grade'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit Settings'));
    await tester.pumpAndSettle();

    // Step 2: Schedule & Options — section must be locked to IT305, not Everyone.
    await tester.tap(find.text('2. Schedule & Options'));
    await tester.pumpAndSettle();

    expect(find.text('Everyone'), findsNothing);
    expect(find.text('Add Assign To Override'), findsNothing);
    expect(find.text('IT305'), findsOneWidget);
    expect(find.text('Schedule Post'), findsOneWidget);

    // Switch to Schedule Post and save on Step 3.
    await tester.tap(find.text('Schedule Post'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('3. Questions'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    final act305 = state.allActivities.firstWhere((a) => a.id == 'act_999_${sec305.id}');
    final act306 = state.allActivities.firstWhere((a) => a.id == 'act_999_${sec306.id}');
    expect(act305.isScheduled, isTrue);
    expect(act305.isLive, isFalse);
    // Sibling section IT306 was NOT modified or deleted.
    expect(act306.isScheduled, isFalse);
    expect(act306.isLive, isTrue);
  });

  testWidgets('scheduled activity stays hidden from StudentView until published live',
      (tester) async {
    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'c1',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'IT305',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: 'M 8:00 AM - 10:00 AM',
      inviteCode: '50305',
    );
    await state.addSection(id: 'sec-1', name: 'IT305', courseId: 'c1', inviteCode: '50305');
    await state.registerStudentProfile(
      studentId: '2026-0305',
      firstName: 'Juan',
      lastName: 'Cruz',
      sectionId: 'sec-1',
      email: 'juan@grc.edu.ph',
    );

    await state.addActivity(Activity(
      id: 'act_sched_sec-1',
      title: 'Assignment: Scheduled Lab',
      categoryName: 'Assignments',
      hps: 100,
      date: DateTime.now().add(const Duration(days: 5)).toIso8601String(),
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
      publishAt: DateTime.now().add(const Duration(hours: 12)).toIso8601String(),
      isPublished: true,
    ));

    state.setActiveSection('sec-1');
    state.setPreviewStudent('2026-0305');

    tester.view.physicalSize = const Size(580, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: state,
          builder: (_, __) => StudentView(state: state, onNavigate: (_) {}),
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('Assignment: Scheduled Lab'), findsNothing);
    expect(find.text('0 tasks'), findsOneWidget);

    // Teacher publishes early -> immediately visible to student.
    state.setActivityPublished('act_sched_sec-1', true);
    await tester.pump();

    expect(find.text('Assignment: Scheduled Lab'), findsOneWidget);
    expect(find.text('1 task'), findsOneWidget);
  });
}
