import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/curriculum_view.dart';

Future<void> pumpCurriculum(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  String searchQuery = '',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final state = AppStateController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: CurriculumView(state: state, onNavigate: (_) {}, searchQuery: searchQuery),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('master subject cards render at desktop width', (tester) async {
    await pumpCurriculum(tester);

    expect(find.text('Master Subject Templates'), findsOneWidget);
    expect(find.text('New Master Subject'), findsOneWidget);
    expect(find.text('Introduction to Computing'), findsOneWidget);
    expect(find.text('LEC + LAB'), findsWidgets);
    expect(find.text('0 Syllabus Modules'), findsWidgets);
    expect(find.text('0 Deployed'), findsWidgets);
    expect(find.text('Deploy Version to Teacher'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards fit mobile width and search filters the grid', (tester) async {
    await pumpCurriculum(tester, size: const Size(400, 800), searchQuery: 'zzzz');

    expect(find.text('No subjects match "zzzz" in 1st Year.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
