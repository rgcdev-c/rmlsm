import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/services/grade_calculation_service.dart';

/// A due date safely in the past, so unsubmitted work is counted rather than
/// skipped by the "not yet due" rule.
const _past = '2020-01-15';

Activity act(
  String id, {
  required String category,
  required double hps,
  GradingPeriod period = GradingPeriod.midterm,
  String section = 'sec1',
  String date = _past,
  bool published = true,
  bool linked = true,
}) =>
    Activity(
      id: id,
      title: id,
      categoryName: category,
      hps: hps,
      date: date,
      period: period,
      sectionId: section,
      isPublished: published,
      isLinkedToGradebook: linked,
    );

GradeRecord score(String activityId, double raw, {String student = 'stu1'}) =>
    GradeRecord(studentId: student, activityId: activityId, rawScore: raw);

/// Mirrors the GF sheet of GRADESHEET TEMPLATE.xlsx.
const midtermTemplate = [
  GradingCategory(name: 'Quizzes', weight: 0.30, period: GradingPeriod.midterm),
  GradingCategory(name: 'Recitations', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.midterm),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.midterm),
  GradingCategory(name: 'Prelim Exam', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Midterm Exam', weight: 0.25, period: GradingPeriod.midterm),
];

TermResult run({
  required List<Activity> activities,
  required List<GradeRecord> scores,
  List<GradingCategory> categories = midtermTemplate,
  GradingPeriod period = GradingPeriod.midterm,
}) =>
    GradeCalculationService.calculateTerm(
      studentId: 'stu1',
      sectionId: 'sec1',
      period: period,
      categories: categories,
      activities: activities,
      scores: scores,
    );

void main() {
  setUp(() {
    // Every test starts from the institution defaults taken from the template.
    GradeCalculationService.settings = kDefaultGradingSettings;
  });

  group('category averaging', () {
    test('sums raw scores over summed HPS rather than forcing HPS to 100', () {
      // Quiz 1: 40/50, Quiz 2: 25/30 -> 65/80, transmuted: 0.8125*50+50
      final result = run(
        activities: [
          act('q1', category: 'Quizzes', hps: 50),
          act('q2', category: 'Quizzes', hps: 30),
        ],
        scores: [score('q1', 40), score('q2', 25)],
      );

      final quizzes = result.categoryNamed('Quizzes')!;
      expect(quizzes.percentage, closeTo(90.625, 0.001));
      expect(quizzes.totalHps, 80);
    });

    test('applies the sheet transmutation: raw/HPS*50+50', () {
      // A zero raw score is 50%, not 0%.
      final zero = run(
        activities: [act('q1', category: 'Quizzes', hps: 100)],
        scores: [score('q1', 0)],
      );
      expect(zero.categoryNamed('Quizzes')!.percentage, closeTo(50.0, 0.001));

      final perfect = run(
        activities: [act('q1', category: 'Quizzes', hps: 100)],
        scores: [score('q1', 100)],
      );
      expect(perfect.categoryNamed('Quizzes')!.percentage, closeTo(100.0, 0.001));
    });

    test('a base of zero collapses to a straight percentage', () {
      GradeCalculationService.settings = const GradingSettings(transmutationBase: 0);
      final result = run(
        activities: [act('q1', category: 'Quizzes', hps: 100)],
        scores: [score('q1', 40)],
      );
      expect(result.categoryNamed('Quizzes')!.percentage, closeTo(40.0, 0.001));
    });

    test('an ungraded category yields null, never a free 100%', () {
      final result = run(activities: const [], scores: const []);

      for (final c in result.categories) {
        expect(c.hasData, isFalse, reason: '${c.categoryName} should have no data');
        expect(c.percentage, isNull);
      }
      // Nothing graded at all means there is no grade yet, not a perfect one.
      expect(result.effectiveWeight, 0);
      expect(result.percentage, 0);
      expect(result.isComplete, isFalse);
    });

    test('a missing exam does not inflate the term grade', () {
      // Only quizzes graded, half marks -> transmutes to 75.
      final result = run(
        activities: [act('q1', category: 'Quizzes', hps: 100)],
        scores: [score('q1', 50)],
      );

      // 75% of the 30-point quiz weight = 22.5 points out of the 30 graded.
      expect(result.earnedPoints, closeTo(22.5, 0.001));
      expect(result.effectiveWeight, closeTo(30.0, 0.001));
      // Grade so far is 75%, not 75% plus 70 points of free exam credit.
      expect(result.percentage, closeTo(75.0, 0.001));
      expect(result.isComplete, isFalse);
    });
  });

  // Reproduces the worked example on row 15 of GRADESHEET TEMPLATE.xlsx
  // (ABANCIO, SARAH JANE LAUREN) cell for cell.
  group('golden: GRADESHEET TEMPLATE.xlsx row 15', () {
    final midtermActivities = [
      act('q1', category: 'Quizzes', hps: 15),
      act('q2', category: 'Quizzes', hps: 15),
      act('q3', category: 'Quizzes', hps: 30),
      act('q4', category: 'Quizzes', hps: 15),
      act('q5', category: 'Quizzes', hps: 20),
      act('q6', category: 'Quizzes', hps: 50),
      act('q7', category: 'Quizzes', hps: 50),
      act('r1', category: 'Recitations', hps: 50),
      act('r2', category: 'Recitations', hps: 50),
      act('a1', category: 'Assignments', hps: 50),
      act('a2', category: 'Assignments', hps: 50),
      act('a3', category: 'Assignments', hps: 50),
      act('a4', category: 'Assignments', hps: 50),
      act('a5', category: 'Assignments', hps: 50),
      act('ppe1', category: 'Prelim Exam', hps: 70),
      act('fx', category: 'Midterm Exam', hps: 70),
      act('at', category: 'Attendance', hps: 11),
    ];
    final midtermScores = [
      score('q1', 15), score('q2', 15), score('q3', 30), score('q4', 15),
      score('q5', 20), score('q6', 25), score('q7', 25),
      score('r1', 50), score('r2', 25),
      score('a1', 20), score('a2', 50), score('a3', 49), score('a4', 50), score('a5', 50),
      score('ppe1', 65),
      score('fx', 70),
      score('at', 11),
    ];

    const finalTemplate = [
      GradingCategory(name: 'Quizzes', weight: 0.30, period: GradingPeriod.finalPeriod),
      GradingCategory(name: 'Recitations', weight: 0.10, period: GradingPeriod.finalPeriod),
      GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.finalPeriod),
      GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.finalPeriod),
      GradingCategory(name: 'Final Exam', weight: 0.35, period: GradingPeriod.finalPeriod),
    ];
    final finalActivities = [
      act('fq1', category: 'Quizzes', hps: 18, period: GradingPeriod.finalPeriod),
      act('fq2', category: 'Quizzes', hps: 15, period: GradingPeriod.finalPeriod),
      act('fq3', category: 'Quizzes', hps: 30, period: GradingPeriod.finalPeriod),
      act('fr1', category: 'Recitations', hps: 50, period: GradingPeriod.finalPeriod),
      act('fa1', category: 'Assignments', hps: 25, period: GradingPeriod.finalPeriod),
      act('fa2', category: 'Assignments', hps: 20, period: GradingPeriod.finalPeriod),
      act('fa3', category: 'Assignments', hps: 20, period: GradingPeriod.finalPeriod),
      act('ffx', category: 'Final Exam', hps: 70, period: GradingPeriod.finalPeriod),
      act('fat', category: 'Attendance', hps: 5, period: GradingPeriod.finalPeriod),
    ];
    final finalScores = [
      score('fq1', 10), score('fq2', 15), score('fq3', 19),
      score('fr1', 50),
      score('fa1', 15), score('fa2', 18), score('fa3', 15),
      score('ffx', 55),
      score('fat', 5),
    ];

    test('midterm column percentages match the sheet', () {
      final r = run(activities: midtermActivities, scores: midtermScores);
      expect(r.categoryNamed('Quizzes')!.percentage, closeTo(87.17948718, 0.0001)); // J15
      expect(r.categoryNamed('Recitations')!.percentage, closeTo(87.5, 0.0001)); // N15
      expect(r.categoryNamed('Assignments')!.percentage, closeTo(93.8, 0.0001)); // U15
      expect(r.categoryNamed('Prelim Exam')!.percentage, closeTo(96.42857143, 0.0001)); // X15
      expect(r.categoryNamed('Midterm Exam')!.percentage, closeTo(100.0, 0.0001)); // AA15
      expect(r.categoryNamed('Attendance')!.percentage, closeTo(100.0, 0.0001)); // AD15
    });

    test('MTG matches cell AF15', () {
      final r = run(activities: midtermActivities, scores: midtermScores);
      expect(r.percentage, closeTo(93.3067033, 0.0001));
    });

    test('TOTAL CS matches the class-standing subtotal', () {
      final r = run(activities: midtermActivities, scores: midtermScores);
      // K15 + O15 + V15 + AE15 = 26.153846 + 8.75 + 18.76 + 5
      expect(r.classStandingPoints, closeTo(58.66384615, 0.0001));
      expect(r.classStandingWeight, closeTo(65.0, 0.0001));
    });

    test('FTG matches cell AA15', () {
      final r = run(
        activities: finalActivities,
        scores: finalScores,
        categories: finalTemplate,
        period: GradingPeriod.finalPeriod,
      );
      expect(r.percentage, closeTo(89.11080586, 0.0001));
    });

    test('final grade, numeric grade and remark match the sheet', () {
      final mtg = run(activities: midtermActivities, scores: midtermScores).percentage;
      final ftg = run(
        activities: finalActivities,
        scores: finalScores,
        categories: finalTemplate,
        period: GradingPeriod.finalPeriod,
      ).percentage;

      // AC15 = AA15*0.5 + AB15*0.5
      final finalGrade =
          GradeCalculationService.calculateGrandFinalGrade(midtermTotal: mtg, finalTotal: ftg);
      expect(finalGrade, closeTo(91.20875458, 0.0001));

      // AD15 = VLOOKUP(AC15, remarks, 2, TRUE)
      final equiv = GradeCalculationService.getEquivalentGrade(finalGrade);
      expect(equiv.numeric, 1.75);
      expect(equiv.remarks, 'V. GOOD');
    });
  });

  group('term computation', () {
    test('full midterm sheet totals to the weighted result', () {
      final activities = [
        act('q1', category: 'Quizzes', hps: 100),
        act('a1', category: 'Assignments', hps: 100),
        act('r1', category: 'Recitations', hps: 100),
        act('at1', category: 'Attendance', hps: 100),
        act('pe', category: 'Prelim Exam', hps: 100),
        act('me', category: 'Midterm Exam', hps: 100),
      ];
      // 80% raw everywhere transmutes to 90 everywhere, so the term is 90.
      final scores = activities.map((a) => score(a.id, 80)).toList();

      final result = run(activities: activities, scores: scores);

      expect(result.isComplete, isTrue);
      expect(result.declaredWeight, closeTo(100.0, 0.001));
      expect(result.percentage, closeTo(90.0, 0.001));
    });

    test('final exam scores actually reach the final term grade', () {
      const finalTemplate = [
        GradingCategory(name: 'Quizzes', weight: 0.65, period: GradingPeriod.finalPeriod),
        GradingCategory(name: 'Final Exam', weight: 0.35, period: GradingPeriod.finalPeriod),
      ];
      final activities = [
        act('q1', category: 'Quizzes', hps: 100, period: GradingPeriod.finalPeriod),
        act('fe', category: 'Final Exam', hps: 100, period: GradingPeriod.finalPeriod),
      ];

      final passing = run(
        activities: activities,
        scores: [score('q1', 100), score('fe', 100)],
        categories: finalTemplate,
        period: GradingPeriod.finalPeriod,
      );
      final failedExam = run(
        activities: activities,
        scores: [score('q1', 100), score('fe', 0)],
        categories: finalTemplate,
        period: GradingPeriod.finalPeriod,
      );

      expect(passing.percentage, closeTo(100.0, 0.001));
      // Zero on the final transmutes to 50, costing half of the 35% weight:
      // 100*0.65 + 50*0.35 = 82.5
      expect(failedExam.percentage, closeTo(82.5, 0.001));
    });

    test('prelim-period activities are computed on the midterm sheet', () {
      final result = run(
        activities: [
          act('pe', category: 'Prelim Exam', hps: 100, period: GradingPeriod.prelim),
        ],
        scores: [score('pe', 90)],
      );

      final prelim = result.categoryNamed('Prelim Exam')!;
      expect(prelim.hasData, isTrue, reason: 'prelim work must not vanish');
      expect(prelim.percentage, closeTo(95.0, 0.001));
    });
  });

  group('custom and project categories', () {
    test('a teacher-defined category is weighted like any built-in one', () {
      const template = [
        GradingCategory(name: 'Quizzes', weight: 0.50, period: GradingPeriod.midterm),
        GradingCategory(name: 'Projects', weight: 0.50, period: GradingPeriod.midterm),
      ];
      final result = run(
        activities: [
          act('q1', category: 'Quizzes', hps: 100),
          act('p1', category: 'Projects', hps: 100),
        ],
        scores: [score('q1', 100), score('p1', 0)],
        categories: template,
      );

      expect(result.categoryNamed('Projects')!.hasData, isTrue);
      // 100*0.5 + 50*0.5
      expect(result.percentage, closeTo(75.0, 0.001));
    });

    test('Projects is a real template category, as on the GF sheet', () {
      final names = kDefaultGradingCategories
          .where((c) => c.period == GradingPeriod.midterm)
          .map((c) => c.name)
          .toList();
      expect(names, contains('Projects'));

      // Class standing must total 65% and the whole period 100%.
      final cs = kDefaultGradingCategories
          .where((c) => c.period == GradingPeriod.midterm && !isExamCategory(c.name))
          .fold<double>(0.0, (s, c) => s + c.weight);
      final all = kDefaultGradingCategories
          .where((c) => c.period == GradingPeriod.midterm)
          .fold<double>(0.0, (s, c) => s + c.weight);
      expect(cs, closeTo(0.65, 0.0001));
      expect(all, closeTo(1.0, 0.0001));
    });

    test('the blue cells of the GF sheet keep their institution-fixed weights', () {
      for (final entry in kFixedCategoryWeights.entries) {
        expect(isFixedWeightCategory(entry.key), isTrue);
        final seeded = kDefaultGradingCategories.where((c) => c.name == entry.key);
        expect(seeded, isNotEmpty, reason: '${entry.key} is not seeded');
        for (final c in seeded) {
          expect(c.weight, closeTo(entry.value, 0.0001));
        }
      }

      // Quizzes, Recitations and Assignments are the teacher's to move.
      for (final name in ['Quizzes', 'Recitations', 'Assignments', 'Projects']) {
        expect(isFixedWeightCategory(name), isFalse);
      }
    });

    test('redistributed class standing still computes on a 65-point base', () {
      // The teacher zeroes Recitations and moves that 10% onto Assignments.
      const template = [
        GradingCategory(name: 'Quizzes', weight: 0.30, period: GradingPeriod.midterm),
        GradingCategory(name: 'Recitations', weight: 0.00, period: GradingPeriod.midterm),
        GradingCategory(name: 'Assignments', weight: 0.30, period: GradingPeriod.midterm),
        GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.midterm),
        GradingCategory(name: 'Prelim Exam', weight: 0.10, period: GradingPeriod.midterm),
        GradingCategory(name: 'Midterm Exam', weight: 0.25, period: GradingPeriod.midterm),
      ];

      final result = run(
        activities: [
          act('q1', category: 'Quizzes', hps: 100),
          act('a1', category: 'Assignments', hps: 100),
          act('at1', category: 'Attendance', hps: 100),
        ],
        scores: [score('q1', 100), score('a1', 100), score('at1', 100)],
        categories: template,
      );

      expect(result.classStandingWeight, closeTo(65.0, 0.0001));
      // A perfect class standing earns the whole 65 points.
      expect(result.classStandingPoints, closeTo(65.0, 0.001));
      // Recitations carries no weight, so it cannot pull the term down.
      expect(result.categoryNamed('Recitations')!.earnedPoints, closeTo(0.0, 0.0001));
    });

    test('class standing excludes examinations', () {
      final activities = [
        act('q1', category: 'Quizzes', hps: 100),
        act('me', category: 'Midterm Exam', hps: 100),
      ];
      final result = run(
        activities: activities,
        scores: [score('q1', 100), score('me', 100)],
      );

      // Quizzes weigh 30 points; the Midterm Exam is not class standing.
      expect(result.classStandingPoints, closeTo(30.0, 0.001));
    });
  });

  group('draft and linkage rules', () {
    test('draft activities are excluded from computation', () {
      final result = run(
        activities: [act('q1', category: 'Quizzes', hps: 100, published: false)],
        scores: [score('q1', 100)],
      );
      expect(result.categoryNamed('Quizzes')!.hasData, isFalse);
    });

    test('activities unlinked from the gradebook are excluded', () {
      final result = run(
        activities: [act('q1', category: 'Quizzes', hps: 100, linked: false)],
        scores: [score('q1', 100)],
      );
      expect(result.categoryNamed('Quizzes')!.hasData, isFalse);
    });

    test('unsubmitted work that is not yet due is not counted against a student', () {
      final future = DateTime.now().add(const Duration(days: 30)).toIso8601String();
      final result = run(
        activities: [
          act('q1', category: 'Quizzes', hps: 100),
          act('q2', category: 'Quizzes', hps: 100, date: future),
        ],
        scores: [score('q1', 90)],
      );

      // Only the past-due quiz counts: 90/100 transmuted, not 90/200.
      expect(result.categoryNamed('Quizzes')!.percentage, closeTo(95.0, 0.001));
    });
  });

  group('equivalent grade mapping', () {
    test('matches the GF sheet transmutation table', () {
      expect(GradeCalculationService.getEquivalentGrade(99.5).numeric, 1.00);
      expect(GradeCalculationService.getEquivalentGrade(99.5).remarks, 'EXCELLENT');
      expect(GradeCalculationService.getEquivalentGrade(96.5).numeric, 1.25);
      expect(GradeCalculationService.getEquivalentGrade(93.5).remarks, 'W. DISTINCTION');
      expect(GradeCalculationService.getEquivalentGrade(91.0).numeric, 1.75);
      expect(GradeCalculationService.getEquivalentGrade(88.0).remarks, 'GOOD');
      expect(GradeCalculationService.getEquivalentGrade(85.0).numeric, 2.25);
      expect(GradeCalculationService.getEquivalentGrade(82.0).remarks, 'SATISFACTORY');
      expect(GradeCalculationService.getEquivalentGrade(79.0).numeric, 2.75);
      expect(GradeCalculationService.getEquivalentGrade(76.0).remarks, 'PASSED');
    });

    test('passing starts at 75, as on the sheet', () {
      expect(GradeCalculationService.getEquivalentGrade(75.0).numeric, 3.00);
      expect(GradeCalculationService.getEquivalentGrade(75.0).remarks, 'PASSED');
      expect(GradeCalculationService.getEquivalentGrade(74.9).numeric, 5.00);
      expect(GradeCalculationService.getEquivalentGrade(74.9).remarks, 'FAILED');
    });

    test('honours a custom transmutation table', () {
      const custom = [
        EquivalentGradeRule(
            minPercentage: 75, maxPercentage: 100, numericGrade: 1.0, remarks: 'MERIT'),
        EquivalentGradeRule(
            minPercentage: 0, maxPercentage: 74.99, numericGrade: 5.0, remarks: 'REPEAT'),
      ];
      expect(GradeCalculationService.getEquivalentGrade(80, custom).remarks, 'MERIT');
      expect(GradeCalculationService.getEquivalentGrade(60, custom).remarks, 'REPEAT');
    });
  });

  group('grand final grade', () {
    test('combines midterm and final term at 50/50, as the sheet does', () {
      final g = GradeCalculationService.calculateGrandFinalGrade(
        midtermTotal: 90,
        finalTotal: 60,
      );
      expect(g, closeTo(75.0, 0.001));
    });

    test('honours a customised midterm share', () {
      GradeCalculationService.settings = const GradingSettings(midtermShare: 1 / 3);
      final g = GradeCalculationService.calculateGrandFinalGrade(
        midtermTotal: 90,
        finalTotal: 60,
      );
      expect(g, closeTo(70.0, 0.001));
    });
  });
}
