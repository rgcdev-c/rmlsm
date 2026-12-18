import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/lessons_view.dart';

Future<void> pumpLessons(WidgetTester tester, Size size, {AppStateController? state}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final s = state ?? AppStateController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ListenableBuilder(
        listenable: s,
        builder: (_, __) => LessonsView(state: s),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('lessons stats, filters and groups render at desktop width', (tester) async {
    await pumpLessons(tester, const Size(1440, 900));

    expect(find.text('Course Modules & Materials'), findsOneWidget);
    expect(find.text('Total Modules'), findsOneWidget);
    expect(find.text('Completion'), findsOneWidget);
    expect(find.text('New Module'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lessons page fits mobile width', (tester) async {
    await pumpLessons(tester, const Size(400, 800));

    expect(find.text('Course Modules & Materials'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows linked quiz in Week 1 and dragging Week 2 into PRELIM updates week & quiz period',
      (tester) async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: 'IT301', courseId: 'c1', inviteCode: '11111');
    state.setActiveSection('sec-1');

    await state.addActivity(const Activity(
      id: 'q1_sec-1',
      title: 'Quiz: Material Widgets',
      categoryName: 'Quizzes',
      hps: 20,
      date: '2026-12-19',
      period: GradingPeriod.prelim,
      sectionId: 'sec-1',
      activityType: 'Quiz',
    ));
    await state.addActivity(const Activity(
      id: 'q2_sec-1',
      title: 'Quiz: Layouts & Navigation',
      categoryName: 'Quizzes',
      hps: 25,
      date: '2026-12-20',
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
      activityType: 'Quiz',
    ));

    await state.addLesson(const Lesson(
      id: 'les-w1',
      title: 'Lesson 1: Material component widgets',
      description: 'Study Material widgets',
      duration: 'Week 1',
      resources: [],
      period: GradingPeriod.prelim,
      sortOrder: 0,
      relatedActivityId: 'q1_sec-1',
      sectionId: 'sec-1',
      courseId: 'c1',
    ));
    await state.addLesson(const Lesson(
      id: 'les-w2',
      title: 'Lesson 2: Online Class',
      description: 'Online class link',
      duration: 'Week 2',
      resources: [],
      period: GradingPeriod.midterm,
      sortOrder: 1,
      relatedActivityId: 'q2_sec-1',
      sectionId: 'sec-1',
      courseId: 'c1',
    ));

    await pumpLessons(tester, const Size(1440, 900), state: state);

    expect(find.text('PRELIM PERIOD'), findsOneWidget);
    expect(find.text('MIDTERM PERIOD'), findsOneWidget);
    expect(find.text('FINALS PERIOD'), findsOneWidget);
    expect(find.text('1 Quiz'), findsNWidgets(2));
    expect(find.text('Quiz: Material Widgets'), findsOneWidget);
    expect(find.text('ASSIGNED QUIZ'), findsOneWidget);

    // Drag Week 2's handle up above Week 1 (into PRELIM PERIOD).
    final handles = find.byIcon(Icons.drag_indicator);
    expect(handles, findsNWidgets(2));
    final week1TopLeft = tester.getTopLeft(find.text('Week 1'));
    final week2HandleCenter = tester.getCenter(handles.at(1));
    final gesture = await tester.startGesture(week2HandleCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(Offset(week2HandleCenter.dx, week1TopLeft.dy - 12));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();

    final w2Lesson = state.lessons.firstWhere((l) => l.id == 'les-w2');
    final w1Lesson = state.lessons.firstWhere((l) => l.id == 'les-w1');
    final q2Activity = state.activities.firstWhere((a) => a.id == 'q2_sec-1');

    expect(w2Lesson.period, GradingPeriod.prelim);
    expect(w2Lesson.sortOrder, lessThan(w1Lesson.sortOrder));
    expect(q2Activity.period, GradingPeriod.prelim);
    expect(tester.getTopLeft(find.text('Week 2')).dy, lessThan(tester.getTopLeft(find.text('Week 1')).dy));
    expect(tester.takeException(), isNull);
  });

  test('Lesson keeps legacy single link and multiple linked activity ids in sync', () {
    const legacy = Lesson(
      id: 'les-legacy',
      title: 'Legacy',
      description: '',
      duration: 'Week 1',
      resources: [],
      relatedActivityId: 'q1',
    );
    expect(legacy.linkedActivityIds, ['q1']);

    final multi = legacy.copyWith(relatedActivityIds: ['q1', 'q2']);
    expect(multi.relatedActivityId, 'q1');
    expect(multi.linkedActivityIds, ['q1', 'q2']);

    final restored = Lesson.fromJson(multi.toJson());
    expect(restored.linkedActivityIds, ['q1', 'q2']);

    final cleared = multi.copyWith(relatedActivityId: '');
    expect(cleared.linkedActivityIds, isEmpty);
  });

  testWidgets('lesson renders two assigned activities and weekly count', (tester) async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: 'IT301', courseId: 'c1', inviteCode: '11111');
    state.setActiveSection('sec-1');

    await state.addActivity(const Activity(
      id: 'q1_sec-1',
      title: 'Quiz: Material Widgets',
      categoryName: 'Quizzes',
      hps: 20,
      date: '2026-12-19',
      period: GradingPeriod.prelim,
      sectionId: 'sec-1',
      activityType: 'Quiz',
    ));
    await state.addActivity(const Activity(
      id: 'q2_sec-1',
      title: 'Quiz: Layouts & Navigation',
      categoryName: 'Quizzes',
      hps: 25,
      date: '2026-12-20',
      period: GradingPeriod.prelim,
      sectionId: 'sec-1',
      activityType: 'Quiz',
    ));
    await state.addLesson(const Lesson(
      id: 'les-multi',
      title: 'Lesson 1: Material widgets',
      description: 'Two quizzes',
      duration: 'Week 1',
      resources: [],
      period: GradingPeriod.prelim,
      relatedActivityIds: ['q1_sec-1', 'q2_sec-1'],
      sectionId: 'sec-1',
      courseId: 'c1',
    ));

    await pumpLessons(tester, const Size(1440, 900), state: state);

    expect(find.text('2 Activities'), findsOneWidget);
    expect(find.text('Quiz: Material Widgets'), findsOneWidget);
    expect(find.text('Quiz: Layouts & Navigation'), findsOneWidget);
    expect(find.text('ASSIGNED QUIZ'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
