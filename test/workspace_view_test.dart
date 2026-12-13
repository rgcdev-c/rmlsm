import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/workspace_view.dart';

Future<void> pumpWorkspace(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final state = AppStateController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: WorkspaceView(onNavigate: (_) {}, state: state)),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('class page header card, tabs and announcement form render', (tester) async {
    await pumpWorkspace(tester, const Size(1440, 900));

    expect(find.text('Active Workspace'), findsOneWidget);
    expect(find.text('Post Section Announcement'), findsOneWidget);
    expect(find.text('Section Quick Stats'), findsOneWidget);
    expect(find.text('Course Sections & Codes'), findsOneWidget);
    expect(find.text('Announcements'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('class page fits mobile width', (tester) async {
    await pumpWorkspace(tester, const Size(400, 800));

    expect(find.text('Post Section Announcement'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
