import '../models/gradebook_models.dart';

/// Outcome of one grading category (e.g. Quizzes) for one student in one period.
class CategoryResult {
  final String categoryName;

  /// Declared weight as a fraction (0.30 == 30%).
  final double weight;

  /// Group percentage 0-100, or null when nothing in this category has been
  /// graded yet. Null is NOT the same as zero: an ungraded category is excluded
  /// from the term total instead of being awarded or denied its full weight.
  final double? percentage;

  final double totalEarned;
  final double totalHps;
  final int countedActivities;

  const CategoryResult({
    required this.categoryName,
    required this.weight,
    required this.percentage,
    required this.totalEarned,
    required this.totalHps,
    required this.countedActivities,
  });

  bool get hasData => percentage != null;

  /// The weight expressed in gradebook points (0.30 -> 30 points).
  double get weightPoints => weight * 100.0;

  /// Points actually earned toward the term total.
  double get earnedPoints => (percentage ?? 0.0) * weight;

  bool get isExam => isExamCategory(categoryName);
}

/// Outcome of a whole grading period (Midterm sheet or Final sheet) for one student.
class TermResult {
  final GradingPeriod period;
  final List<CategoryResult> categories;

  const TermResult({required this.period, required this.categories});

  /// Sum of the points earned across every category that has graded work.
  double get earnedPoints =>
      categories.where((c) => c.hasData).fold(0.0, (sum, c) => sum + c.earnedPoints);

  /// Total weight (in points) of the categories that actually have graded work.
  /// This is the denominator for [percentage] so that a term still in progress
  /// reports "grade so far", not a grade inflated by unfinished components.
  double get effectiveWeight =>
      categories.where((c) => c.hasData).fold(0.0, (sum, c) => sum + c.weightPoints);

  /// Total weight (in points) the template declares for this period.
  double get declaredWeight =>
      categories.fold(0.0, (sum, c) => sum + c.weightPoints);

  /// Term grade as a percentage 0-100, scaled to the work graded so far.
  double get percentage {
    if (effectiveWeight <= 0.0) return 0.0;
    return (earnedPoints / effectiveWeight) * 100.0;
  }

  /// True once every declared category has at least one graded activity.
  bool get isComplete =>
      declaredWeight > 0 && effectiveWeight >= declaredWeight - 0.001;

  /// Class-standing subtotal (everything that is not a term examination).
  double get classStandingPoints => categories
      .where((c) => c.hasData && !c.isExam)
      .fold(0.0, (sum, c) => sum + c.earnedPoints);

  double get classStandingWeight => categories
      .where((c) => !c.isExam)
      .fold(0.0, (sum, c) => sum + c.weightPoints);

  CategoryResult? categoryNamed(String name) {
    for (final c in categories) {
      if (c.categoryName.toLowerCase() == name.toLowerCase()) return c;
    }
    return null;
  }
}

class GradeCalculationService {
  /// Institution-wide computation settings. Assigned once from persisted state
  /// at startup so every screen transmutes grades identically.
  static GradingSettings settings = kDefaultGradingSettings;

  /// Prelim work is recorded on the Midterm sheet, matching the layout of
  /// GRADESHEET TEMPLATE.xlsx where the Prelim Exam is a column of the
  /// midterm computation rather than a sheet of its own.
  static GradingPeriod sheetPeriod(GradingPeriod period) =>
      period == GradingPeriod.prelim ? GradingPeriod.midterm : period;

  /// Transmutes a raw fraction into the sheet's percentage scale.
  ///
  /// The spreadsheet computes `SUM(raw)/HPS*50+50`, so a zero transmutes to 50
  /// and a perfect score to 100. With a base of 0 this collapses to a plain
  /// percentage for institutions that grade that way.
  static double transmute(double earned, double hps) {
    if (hps <= 0) return settings.transmutationBase;
    final base = settings.transmutationBase;
    return (earned / hps) * (100.0 - base) + base;
  }

  /// Activities that feed one category column group of one period sheet.
  static List<Activity> activitiesFor({
    required String sectionId,
    required String categoryName,
    required GradingPeriod period,
    required List<Activity> activities,
  }) {
    final target = sheetPeriod(period);
    return activities
        .where((act) =>
            act.categoryName.toLowerCase() == categoryName.toLowerCase() &&
            sheetPeriod(act.period) == target &&
            act.sectionId == sectionId &&
            act.countsTowardGrade)
        .toList();
  }

  /// Group-based average, matching `SUM(C15:I15)/J$12*50+50` on the sheet:
  ///   1. Sum all raw scores earned within the category group.
  ///   2. Sum all HPS values within the group (can be 100, 200, any total).
  ///   3. Transmute that fraction onto the institution's percentage scale.
  /// HPS is NEVER forced to 100. If Quiz 1 HPS=50 and Quiz 2 HPS=30, total HPS=80.
  ///
  /// Returns null when the group has no gradeable work yet, so callers can
  /// exclude it rather than treating it as a perfect or a zero score.
  static CategoryResult calculateCategory({
    required String studentId,
    required String sectionId,
    required String categoryName,
    required double weight,
    required GradingPeriod period,
    required List<Activity> activities,
    required List<GradeRecord> scores,
  }) {
    final matched = activitiesFor(
      sectionId: sectionId,
      categoryName: categoryName,
      period: period,
      activities: activities,
    );

    double totalHps = 0.0;
    double totalEarned = 0.0;
    int counted = 0;

    for (final act in matched) {
      final match = scores.firstWhere(
        (sc) => sc.studentId == studentId && sc.activityId == act.id,
        orElse: () => GradeRecord(studentId: studentId, activityId: act.id, rawScore: 0.0),
      );

      // Attachment-only answers mean "turned in, awaiting grade" — not a 0 until graded or past due.
      final bool hasSubmitted = match.rawScore > 0.0 ||
          match.remarks.isNotEmpty ||
          match.answers.any(
              (a) => a.questionId != kAttachmentQuestionId &&
                  a.questionId != kTurnInMarkerId &&
                  a.questionId != kCommentQuestionId);

      // Work that is not yet due and not yet submitted is not counted against
      // the student — it simply has not entered the record.
      if (!hasSubmitted && _isFutureDeadline(act.date)) continue;

      totalHps += act.hps;
      totalEarned += match.rawScore;
      counted++;
    }

    final double? percentage =
        (counted == 0 || totalHps <= 0.0) ? null : transmute(totalEarned, totalHps);

    return CategoryResult(
      categoryName: categoryName,
      weight: weight,
      percentage: percentage,
      totalEarned: totalEarned,
      totalHps: totalHps,
      countedActivities: counted,
    );
  }

  /// Convenience wrapper returning just the percentage (null when ungraded).
  static double? calculateCategoryAverage({
    required String studentId,
    required String sectionId,
    required String categoryName,
    required GradingPeriod period,
    required List<Activity> activities,
    required List<GradeRecord> scores,
  }) {
    return calculateCategory(
      studentId: studentId,
      sectionId: sectionId,
      categoryName: categoryName,
      weight: 0.0,
      period: period,
      activities: activities,
      scores: scores,
    ).percentage;
  }

  /// Computes a full period sheet for one student from the template categories.
  ///
  /// Every category the template declares for the period participates — including
  /// Projects and any teacher-defined custom category — so weights are never
  /// silently dropped the way a hardcoded category list would drop them.
  static TermResult calculateTerm({
    required String studentId,
    required String sectionId,
    required GradingPeriod period,
    required List<GradingCategory> categories,
    required List<Activity> activities,
    required List<GradeRecord> scores,
  }) {
    final target = sheetPeriod(period);
    final periodCategories =
        categories.where((cat) => sheetPeriod(cat.period) == target).toList();

    final results = periodCategories
        .map((cat) => calculateCategory(
              studentId: studentId,
              sectionId: sectionId,
              categoryName: cat.name,
              weight: cat.weight,
              period: target,
              activities: activities,
              scores: scores,
            ))
        .toList();

    return TermResult(period: target, categories: results);
  }

  /// Term grade as a percentage 0-100 for the given period.
  static double calculateTermTotal({
    required String studentId,
    required String sectionId,
    required GradingPeriod period,
    required List<GradingCategory> categories,
    required List<Activity> activities,
    required List<GradeRecord> scores,
  }) {
    return calculateTerm(
      studentId: studentId,
      sectionId: sectionId,
      period: period,
      categories: categories,
      activities: activities,
      scores: scores,
    ).percentage;
  }

  /// Class Standing subtotal in points for the given period.
  static double calculateClassStandingScore({
    required String studentId,
    required String sectionId,
    required GradingPeriod period,
    required List<GradingCategory> categories,
    required List<Activity> activities,
    required List<GradeRecord> scores,
  }) {
    return calculateTerm(
      studentId: studentId,
      sectionId: sectionId,
      period: period,
      categories: categories,
      activities: activities,
      scores: scores,
    ).classStandingPoints;
  }

  /// Grand final grade combining the Midterm and Final term results.
  ///
  /// The sheet computes `AA*0.5 + AB*0.5` (FINAL_Genrec column AC), and the
  /// Report of Grade repeats it as AVERAGE(MTG, TFG) under the headings
  /// "MTG (50%)" and "TFG (50%)".
  static double calculateGrandFinalGrade({
    required double midtermTotal,
    required double finalTotal,
    double? midtermWeight,
    double? finalWeight,
  }) {
    final mw = midtermWeight ?? settings.midtermShare;
    final fw = finalWeight ?? (midtermWeight == null ? settings.finalShare : 1.0 - midtermWeight);
    return (midtermTotal * mw) + (finalTotal * fw);
  }

  /// Dynamic institutional equivalent grade mapping.
  /// Falls back to [kDefaultEquivalentGradeRules] when the teacher has not
  /// defined a transmutation table yet.
  static EquivalentGradeRecord getEquivalentGrade(
    double percentage, [
    List<EquivalentGradeRule>? rules,
  ]) {
    final table = (rules == null || rules.isEmpty) ? kDefaultEquivalentGradeRules : rules;

    for (final rule in table) {
      if (percentage >= rule.minPercentage && percentage <= rule.maxPercentage) {
        return EquivalentGradeRecord(rule.numericGrade, rule.remarks);
      }
    }

    // Percentage fell outside every configured band — award the closest band
    // rather than inventing a grade.
    final sorted = [...table]..sort((a, b) => a.minPercentage.compareTo(b.minPercentage));
    if (percentage < sorted.first.minPercentage) {
      return EquivalentGradeRecord(sorted.first.numericGrade, sorted.first.remarks);
    }
    return EquivalentGradeRecord(sorted.last.numericGrade, sorted.last.remarks);
  }

  static bool _isFutureDeadline(String rawDate) {
    DateTime? parsed;
    try {
      parsed = DateTime.parse(rawDate);
    } catch (_) {
      try {
        parsed = DateTime.parse('${rawDate}T23:59:59');
      } catch (_) {
        return false;
      }
    }
    return DateTime.now().isBefore(parsed);
  }
}
