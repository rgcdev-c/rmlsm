import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/lessons_view.dart';

Future<void> pumpLessons(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final state = AppStateController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: LessonsView(state: state)),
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
}
