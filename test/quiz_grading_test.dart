import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';

void main() {
  test('multiple_select awards full points only when exact set matches', () {
    const q = QuizQuestion(
      id: 'q1',
      type: 'multiple_select',
      questionText: 'Select primes',
      points: 4.0,
      options: ['2', '3', '4', '5'],
      correctAnswer: '2||3||5',
    );
    expect(q.gradeAnswer('5||2||3'), (score: 4.0, isGraded: true));
    expect(q.gradeAnswer('2||3'), (score: 0.0, isGraded: true));
  });

  test('fill_blank accepts pipe-separated variants case-insensitively', () {
    const q = QuizQuestion(
      id: 'q2',
      type: 'fill_blank',
      questionText: 'Chemical formula of water is ___',
      points: 2.0,
      correctAnswer: 'H2O | water',
    );
    expect(q.gradeAnswer('h2o'), (score: 2.0, isGraded: true));
    expect(q.gradeAnswer('  Water '), (score: 2.0, isGraded: true));
    expect(q.gradeAnswer('CO2'), (score: 0.0, isGraded: true));
  });

  test('matching awards proportional credit per matched pair', () {
    const q = QuizQuestion(
      id: 'q3',
      type: 'matching',
      questionText: 'Match terms',
      points: 10.0,
      options: ['AND => Conjunction', 'OR => Disjunction'],
    );
    expect(q.gradeAnswer('AND => Conjunction||OR => Disjunction'), (score: 10.0, isGraded: true));
    expect(q.gradeAnswer('AND => Conjunction||OR => Conjunction'), (score: 5.0, isGraded: true));
  });

  test('enumeration awards proportional credit regardless of order', () {
    const q = QuizQuestion(
      id: 'q4',
      type: 'enumeration',
      questionText: 'List 3 primary colors',
      points: 6.0,
      options: ['Red', 'Blue', 'Yellow'],
    );
    expect(q.gradeAnswer('yellow\nred\nblue'), (score: 6.0, isGraded: true));
    expect(q.gradeAnswer('Red, Green, Blue'), (score: 4.0, isGraded: true));
  });

  test('essay and file_upload are flagged for manual teacher grading', () {
    const essay = QuizQuestion(id: 'q5', type: 'essay', questionText: 'Explain', points: 10.0);
    const upload = QuizQuestion(id: 'q6', type: 'file_upload', questionText: 'Upload PDF', points: 10.0);
    expect(essay.gradeAnswer('My answer'), (score: 0.0, isGraded: false));
    expect(upload.gradeAnswer('https://example.com/file.pdf'), (score: 0.0, isGraded: false));
  });
}
