import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/activities_view.dart';

void main() {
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
