import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/services/grade_calculation_service.dart';
import 'package:gradecraft/state/app_state.dart';

Activity _activity({String date = '2030-01-15'}) => Activity(
      id: 'act-1',
      title: 'Essay',
      categoryName: 'Assignments',
      hps: 100,
      date: date,
      period: GradingPeriod.midterm,
      sectionId: 'sec-1',
    );

void main() {
  setUp(() => GradeCalculationService.settings = kDefaultGradingSettings);

  test('a comment keeps the score and appends to the turn-in', () {
    final state = AppStateController()..addActivity(_activity());
    state.saveStudentScore('stu1', 'act-1', 88);
    state.addSubmissionComment('stu1', 'act-1', 'Good thesis.');
    state.addSubmissionComment('stu1', 'act-1', 'Tighten the conclusion.');

    final rec =
        state.scores.firstWhere((s) => s.studentId == 'stu1' && s.activityId == 'act-1');
    expect(rec.rawScore, 88);
    expect(
      rec.answers
          .where((a) => a.questionId == kCommentQuestionId)
          .map((a) => a.answerText),
      ['Good thesis.', 'Tighten the conclusion.'],
    );
  });

  test('a comment alone is not treated as a submitted answer', () {
    final result = GradeCalculationService.calculateTerm(
      studentId: 'stu1',
      sectionId: 'sec-1',
      period: GradingPeriod.midterm,
      categories: const [
        GradingCategory(name: 'Assignments', weight: 1.0, period: GradingPeriod.midterm),
      ],
      activities: [_activity()],
      scores: const [
        GradeRecord(
          studentId: 'stu1',
          activityId: 'act-1',
          rawScore: 0,
          answers: [QuizSubmissionAnswer(questionId: kCommentQuestionId, answerText: 'Nice.')],
        ),
      ],
    );
    expect(result.categoryNamed('Assignments')!.percentage, isNull);
  });
}
