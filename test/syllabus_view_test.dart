import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradecraft/models/syllabus_model.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/syllabus_view.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('CourseSyllabus template serializes and round-trips through JSON', () {
    final tpl = CourseSyllabus.templateFor(
      courseCode: 'ADVMOB',
      courseTitle: 'Advanced Mobile Computing',
      prerequisite: 'BASCMOB',
      professor: 'Romark Cacho',
    );
    final decoded = CourseSyllabus.fromJson(tpl.toJson());
    expect(decoded.courseCode, 'ADVMOB');
    expect(decoded.courseTitle, 'Advanced Mobile Computing');
    expect(decoded.prerequisite, 'BASCMOB');
    expect(decoded.approvedBy, 'DR. RON LOUIE LIM');
    expect(decoded.programOutcomes.length, 6);
    expect(decoded.cloMappings.length, 4);
    expect(decoded.learningPlan.length, 3);
    expect(decoded.courseRequirements.length, 3);
  });

  testWidgets('SyllabusView tracks saved versions below the editor', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppStateController();
    state.setRole('program_head');
    await state.addCourse(
      id: 'advmob',
      subject: 'ADVMOB: Advanced Mobile Computing',
      sectionList: 'Template',
      semester: '2nd Semester',
      schoolYear: '2026-2027',
      schedule: '',
      inviteCode: 'ADVMOB',
    );
    state.setActiveCourse('advmob');

    final v1 = await state.saveSyllabusVersion(
      subjectCode: 'ADVMOB',
      courseId: 'advmob',
      data: CourseSyllabus.templateFor(
        courseCode: 'ADVMOB',
        courseTitle: 'Advanced Mobile Computing',
      ),
      changeNote: 'Initial master syllabus',
    );
    final v2 = await state.saveSyllabusVersion(
      subjectCode: 'ADVMOB',
      courseId: 'advmob',
      data: CourseSyllabus.templateFor(
        courseCode: 'ADVMOB',
        courseTitle: 'Advanced Mobile Computing',
      ),
      changeNote: 'Added Week 6 lab references',
    );

    expect(v1.versionNumber, 1);
    expect(v2.versionNumber, 2);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SyllabusView(state: state, onNavigate: (_) {})),
    ));
    await tester.pump();

    expect(find.text('Course Syllabus — Advanced Mobile Computing'), findsOneWidget);
    expect(find.text('Syllabus Version History (2)'), findsOneWidget);
    expect(find.text('Added Week 6 lab references'), findsOneWidget);
    expect(find.text('Initial master syllabus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
