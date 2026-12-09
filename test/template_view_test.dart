import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/state/app_state.dart';
import 'package:gradecraft/views/template_view.dart';

/// The weight inputs, told apart from the transmutation table's fields further
/// down the page by their "%" suffix.
final weightFields = find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.suffixText == '%',
);

/// Without SUPABASE_URL / SUPABASE_ANON_KEY dart-defines the service stays in
/// local mock mode, so the controller can be built here without touching a
/// network. That is also exactly the state the app lands in when it is launched
/// without its keys — the case that left the sheet empty on screen.
Future<AppStateController> pumpTemplate(WidgetTester tester) async {
  final state = AppStateController();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: TemplateView(state: state)),
  ));
  // Let startup settle so the screen can tell "loading" from "no database".
  await tester.pump();
  await tester.pump();
  return state;
}

/// A saved template that differs from the standard one, so a test can prove the
/// rows came from the database rather than from the offline fallback.
const _savedTemplate = [
  GradingCategory(name: 'Quizzes', weight: 0.40, period: GradingPeriod.midterm),
  GradingCategory(name: 'Recitations', weight: 0.00, period: GradingPeriod.midterm),
  GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.midterm),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.midterm),
  GradingCategory(name: 'Prelim Exam', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Midterm Exam', weight: 0.25, period: GradingPeriod.midterm),
  GradingCategory(name: 'Quizzes', weight: 0.40, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Recitations', weight: 0.00, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Final Exam', weight: 0.35, period: GradingPeriod.finalPeriod),
];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('without a database the sheet still shows every field', (tester) async {
    await pumpTemplate(tester);

    // It says why, rather than spinning on a template that is never coming.
    expect(
      find.text('Not connected to the database — showing the standard template'),
      findsOneWidget,
    );
    expect(find.text('Loading the grading template…'), findsNothing);

    // Every field of the sheet is present, once per grading period.
    for (final label in ['QUIZ', 'RECITATION', 'ATTENDANCE', 'ASSIGNMENT', 'TOTAL CS']) {
      expect(find.text(label), findsNWidgets(2), reason: '$label is missing');
    }
    expect(find.text('PRELIM'), findsOneWidget);
    expect(find.text('MIDTERM'), findsOneWidget);
    expect(find.text('FINAL EXAM'), findsOneWidget);

    // TOTAL CS reads 65% in both periods, and each period totals 100%.
    expect(find.text('65%'), findsNWidgets(2));
    expect(find.text('100%'), findsNWidgets(2));
  });

  testWidgets('a template arriving after the first frame replaces what is shown',
      (tester) async {
    final state = await pumpTemplate(tester);

    // The saved weights land late, the way the Supabase refresh does.
    state.saveGradingTemplate(_savedTemplate);
    await tester.pump(); // deliver the notification, run the post-frame callback
    await tester.pump(); // rebuild from the re-taken drafts

    // QUIZ now reads the saved 40%, not the standard 30%.
    expect(tester.widget<TextField>(weightFields.first).controller!.text, '40');
    expect(find.text('65%'), findsNWidgets(2));
  });

  testWidgets('only quiz, recitation and assignment take input', (tester) async {
    await pumpTemplate(tester);

    // Quizzes, Recitations, Assignments and Projects are typeable in each period;
    // Attendance and the examinations are not. 4 + 4 editable fields in total.
    expect(weightFields, findsNWidgets(8));

    // The fixed weights render as plain values with a lock: Attendance twice,
    // plus the Prelim, Midterm and Final examinations.
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(5));
    expect(find.text('5%'), findsNWidgets(2));
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('a late refresh never overwrites unsaved edits', (tester) async {
    final state = await pumpTemplate(tester);

    // The teacher zeroes Recitation, meaning to move the 10 points elsewhere.
    final recitation = weightFields.at(1);
    await tester.enterText(recitation, '0');
    await tester.pump();

    // A background refresh arrives mid-edit.
    state.saveGradingTemplate(kDefaultGradingCategories);
    await tester.pump();
    await tester.pump();

    expect(tester.widget<TextField>(recitation).controller!.text, '0');
    // 30 + 0 + 20 + 0 + 5 = 55, so the sheet asks for the missing 10 points.
    expect(find.text('Allocate 10% more to reach a TOTAL CS of 65%.'), findsOneWidget);
  });

  testWidgets('split evenly is removed and editable categories can be renamed', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await pumpTemplate(tester);

    expect(find.text('Split evenly'), findsNothing);

    // Rename Midterm QUIZ -> Seatwork and save.
    final quizNameField = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == 'QUIZ',
    );
    expect(quizNameField, findsNWidgets(2));
    await tester.enterText(quizNameField.first, 'Seatwork');
    await tester.pump();

    await tester.ensureVisible(find.text('Save & Apply Template'));
    await tester.tap(find.text('Save & Apply Template'));
    await tester.pump();
    await tester.pump();

    final midtermNames = state
        .categoriesForPeriod(GradingPeriod.midterm)
        .map((c) => c.name)
        .toList();
    expect(midtermNames, contains('Seatwork'));
    expect(midtermNames, isNot(contains('Quizzes')));
  });
}
