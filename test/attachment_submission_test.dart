import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/services/grade_calculation_service.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  GradeRecord recordFor(AppStateController state, String studentId, String activityId) =>
      state.scores.singleWhere((s) => s.studentId == studentId && s.activityId == activityId);

  test('links-only flag survives Activity JSON with snake_case DB columns', () {
    final act = Activity(
      id: 'a1',
      title: 'a1',
      categoryName: 'Assignments',
      hps: 100,
      date: '2026-12-20',
      period: GradingPeriod.midterm,
      sectionId: 'sec1',
      allowOnlineSubmission: true,
      linksOnlySubmission: true,
    );
    final row = Map<String, dynamic>.from(act.toJson())
      ..remove('linksOnlySubmission')
      ..['links_only_submission'] = true;
    final parsed = Activity.fromJson(row);
    expect(parsed.linksOnlySubmission, isTrue);
    expect(parsed.copyWith(title: 'b').linksOnlySubmission, isTrue);
  });

  test('turn in stores attachments and survives score-only grading', () {
    final state = AppStateController();
    state.submitWork('stu1', 'act1', [
      'https://drive.example.com/paper.pdf',
      ' https://youtu.be/x ',
    ]);

    var record = recordFor(state, 'stu1', 'act1');
    expect(record.answers.map((a) => a.answerText),
        ['https://drive.example.com/paper.pdf', 'https://youtu.be/x']);
    expect(record.answers.every((a) => a.questionId == kAttachmentQuestionId), isTrue);
    // Turn-in time is stored so teachers can order submissions.
    expect(record.answers.every((a) => DateTime.tryParse(a.submittedAt ?? '') != null), isTrue);

    // Gradebook/rubric saves pass no answers; they must not wipe attachments.
    state.saveStudentScore('stu1', 'act1', 80);
    record = recordFor(state, 'stu1', 'act1');
    expect(record.rawScore, 80);
    expect(record.answers.length, 2);

    // Re-turn-in replaces attachments but keeps the posted grade.
    state.submitWork('stu1', 'act1', ['https://example.com/v2.pdf']);
    record = recordFor(state, 'stu1', 'act1');
    expect(record.rawScore, 80);
    expect(record.answers.single.answerText, 'https://example.com/v2.pdf');

    // Unsubmit after grading keeps the grade, drops the attachments.
    state.unsubmitWork('stu1', 'act1');
    record = recordFor(state, 'stu1', 'act1');
    expect(record.rawScore, 80);
    expect(record.answers, isEmpty);
  });

  test('editing an activity keeps posted scores and submissions', () async {
    final state = AppStateController();
    const original = Activity(
      id: 'act_1_sec1',
      title: 'Recitation: Activity #1',
      categoryName: 'Recitations',
      hps: 100,
      date: '2026-12-12T17:10:00',
      period: GradingPeriod.midterm,
      sectionId: 'sec1',
    );
    state.addActivity(original, targetSectionId: 'sec1');
    state.submitWork('stu1', 'act_1_sec1', ['https://example.com/a.pdf']);
    state.saveStudentScore('stu1', 'act_1_sec1', 90);

    // Editing saves the same section copy in place instead of delete + recreate.
    await state.updateActivity(original.copyWith(title: 'Recitation: Activity #1 (edited)'));

    final record = recordFor(state, 'stu1', 'act_1_sec1');
    expect(record.rawScore, 90);
    expect(record.answers.single.answerText, 'https://example.com/a.pdf');
  });

  test('unsubmit of ungraded work removes the record', () {    final state = AppStateController();
    state.submitWork('stu1', 'act1', ['https://example.com/a.pdf']);
    state.unsubmitWork('stu1', 'act1');
    expect(state.scores.where((s) => s.studentId == 'stu1'), isEmpty);
  });

  test('link-only turn-in stores a marker and survives score-only grading', () {
    final state = AppStateController();
    state.submitWork('stu1', 'act1', const []);
    var record = recordFor(state, 'stu1', 'act1');
    expect(record.answers.single.questionId, kTurnInMarkerId);
    expect(record.answers.single.submittedAt, isNotNull);

    state.saveStudentScore('stu1', 'act1', 90);
    record = recordFor(state, 'stu1', 'act1');
    expect(record.rawScore, 90);
    expect(record.answers.single.questionId, kTurnInMarkerId);

    state.unsubmitWork('stu1', 'act1');
    expect(recordFor(state, 'stu1', 'act1').answers, isEmpty);
  });

  test('attachment-only work is not a zero before its due date, but counts after', () {
    Activity act(String date) => Activity(
          id: 'a1',
          title: 'a1',
          categoryName: 'Assignments',
          hps: 100,
          date: date,
          period: GradingPeriod.midterm,
          sectionId: 'sec1',
        );
    final record = GradeRecord(
      studentId: 'stu1',
      activityId: 'a1',
      rawScore: 0,
      answers: const [
        QuizSubmissionAnswer(
            questionId: kAttachmentQuestionId, answerText: 'https://example.com/a.pdf'),
      ],
    );
    CategoryResult run(String date) => GradeCalculationService.calculateCategory(
          studentId: 'stu1',
          sectionId: 'sec1',
          categoryName: 'Assignments',
          weight: 0.2,
          period: GradingPeriod.midterm,
          activities: [act(date)],
          scores: [record],
        );

    expect(run('2999-01-15').percentage, isNull);
    expect(run('2020-01-15').percentage, closeTo(50.0, 0.001));

    // Same rule for a link-only turn-in (marker answer, no attachments).
    final markerRecord = GradeRecord(
      studentId: 'stu1',
      activityId: 'a1',
      rawScore: 0,
      answers: const [QuizSubmissionAnswer(questionId: kTurnInMarkerId, answerText: '')],
    );
    CategoryResult runMarker(String date) => GradeCalculationService.calculateCategory(
          studentId: 'stu1',
          sectionId: 'sec1',
          categoryName: 'Assignments',
          weight: 0.2,
          period: GradingPeriod.midterm,
          activities: [act(date)],
          scores: [markerRecord],
        );
    expect(runMarker('2999-01-15').percentage, isNull);
    expect(runMarker('2020-01-15').percentage, closeTo(50.0, 0.001));
  });
}
