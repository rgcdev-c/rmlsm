import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/grade_calculation_service.dart';

class StudentGradeSummaryView extends StatefulWidget {
  final AppStateController state;

  const StudentGradeSummaryView({Key? key, required this.state}) : super(key: key);

  @override
  State<StudentGradeSummaryView> createState() => _StudentGradeSummaryViewState();
}

class _StudentGradeSummaryViewState extends State<StudentGradeSummaryView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLabSheet = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String activeStudentId = widget.state.activeStudentId;
    final student = widget.state.students.firstWhere(
      (s) => s.studentId == activeStudentId,
      orElse: () => widget.state.currentStudent ?? const Student(studentId: '2026-0001', name: 'Student'),
    );
    final courseHasLab = widget.state.activeCourse.schedule.contains('LAB:');
    final mode = widget.state.enrollmentMode(activeStudentId, widget.state.activeSectionId);
    final showToggle = courseHasLab && mode.hasLec && mode.hasLab;
    final useLab = courseHasLab && (!mode.hasLec || (mode.hasLab && _isLabSheet));
    final sheetCategories = widget.state.templateForSubject(
      widget.state.activeCourse.subject,
      isLab: useLab,
    );
    final sheetActivities = courseHasLab
        ? widget.state.activities
            .where((a) => a.id.startsWith('att_') || a.isLabActivity == useLab)
            .toList()
        : widget.state.activities;

    // Both period sheets are computed from the active subject's LEC or LAB template.
    final midtermTerm = GradeCalculationService.calculateTerm(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.midterm,
      categories: sheetCategories,
      activities: sheetActivities,
      scores: widget.state.scores,
    );
    final finalTerm = GradeCalculationService.calculateTerm(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.finalPeriod,
      categories: sheetCategories,
      activities: sheetActivities,
      scores: widget.state.scores,
    );

    final midtermPercent = midtermTerm.percentage;
    final finalPercent = finalTerm.percentage;

    final grandFinalPercent = GradeCalculationService.calculateGrandFinalGrade(
      midtermTotal: midtermPercent,
      finalTotal: finalPercent,
    );

    final equivRecord = GradeCalculationService.getEquivalentGrade(
      grandFinalPercent,
      widget.state.equivalentRules,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showToggle) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in [('LEC Sheet', false), ('LAB Sheet', true)])
                    InkWell(
                      onTap: () => setState(() => _isLabSheet = entry.$2),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: _isLabSheet == entry.$2 ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: _isLabSheet == entry.$2
                              ? Border.all(color: const Color(0xFFE2E8F0))
                              : null,
                        ),
                        child: Text(
                          entry.$1,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _isLabSheet == entry.$2
                                ? const Color(0xFF9E0B0F)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          // Header Block
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${student.name} · ${student.studentId} · '
                '${widget.state.activeCourse.subject} (Section ${widget.state.activeSection.name})',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Grade Breakdown',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Core Summary standing cards
          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 800;
              final card1 = _buildMetricCard(
                'Semester Grade',
                '${grandFinalPercent.toStringAsFixed(1)}%',
                'Combined running final grade total',
                Colors.white,
                const Color(0xFF0F172A),
              );
              final card2 = _buildMetricCard(
                'Equivalent Numeric',
                equivRecord.numeric.toStringAsFixed(2),
                'Scale conversion formula equivalent',
                const Color(0xFFFEF2F2),
                const Color(0xFF9E0B0F),
              );
              final card3 = _buildMetricCard(
                'Active Standing',
                equivRecord.remarks,
                'Institutional passing/failure status',
                equivRecord.remarks == 'PASSED' ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
                equivRecord.remarks == 'PASSED' ? const Color(0xFF065F46) : const Color(0xFF9F1239),
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(flex: 1, child: card1),
                    const SizedBox(width: 16),
                    Expanded(flex: 1, child: card2),
                    const SizedBox(width: 16),
                    Expanded(flex: 1, child: card3),
                  ],
                );
              } else {
                return Column(
                  children: [
                    card1,
                    const SizedBox(height: 16),
                    card2,
                    const SizedBox(height: 16),
                    card3,
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 24),

          // Period tabs controller
          Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF9E0B0F),
              labelColor: const Color(0xFF9E0B0F),
              unselectedLabelColor: const Color(0xFF475569),
              labelStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 14.5),
              unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 14),
              tabs: [
                Tab(text: 'Midterm Period (Rating: ${midtermPercent.toStringAsFixed(1)}%)'),
                Tab(text: 'Final Period (Rating: ${finalPercent.toStringAsFixed(1)}%)'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tab views
          SizedBox(
            height: 600,
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildPeriodBreakdown(GradingPeriod.midterm, activeStudentId, sheetCategories, sheetActivities),
                _buildPeriodBreakdown(GradingPeriod.finalPeriod, activeStudentId, sheetCategories, sheetActivities),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodBreakdown(
    GradingPeriod period,
    String studentId,
    List<GradingCategory> sheetCategories,
    List<Activity> sheetActivities,
  ) {
    final periodCategories = sheetCategories.where((c) => c.period == period).toList();

    return ListView(
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Text(
                  '${period == GradingPeriod.midterm ? "Midterm" : "Final"} Class Standing Components',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (periodCategories.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Center(
                    child: Text(
                      'No configured class standing categories for this period.',
                      style: GoogleFonts.inter(color: const Color(0xFF64748B)),
                    ),
                  ),
                ),
              ...periodCategories.map((cat) {
                final catAverage = GradeCalculationService.calculateCategoryAverage(
                  studentId: studentId,
                  sectionId: widget.state.activeSectionId,
                  categoryName: cat.name,
                  period: period,
                  activities: sheetActivities,
                  scores: widget.state.scores,
                );

                final acts = GradeCalculationService.activitiesFor(
                  sectionId: widget.state.activeSectionId,
                  categoryName: cat.name,
                  period: period,
                  activities: sheetActivities,
                );

                return ExpansionTile(
                  key: PageStorageKey<String>('${_isLabSheet ? 'lab' : 'lec'}_${period.name}_${cat.name}'),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cat.name,
                            style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Weight: ${(cat.weight * 100).toInt()}% of grade',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          catAverage == null
                              ? 'Not yet graded'
                              : 'Average: ${catAverage.toStringAsFixed(1)}%',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    if (acts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'No activities graded under this category yet.',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8), fontStyle: FontStyle.italic),
                          ),
                        ),
                      ),
                    ...acts.map((act) {
                      final scoreMatch = widget.state.scores.firstWhere(
                        (sc) => sc.studentId == studentId && sc.activityId == act.id,
                        orElse: () => StudentScore(studentId: studentId, activityId: act.id, rawScore: 0.0),
                      );

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '• ${act.title}',
                              style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
                            ),
                            Text(
                              '${scoreMatch.rawScore.toInt()} / ${act.hps.toInt()}',
                              style: GoogleFonts.jetBrainsMono(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                );
              }).toList(),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Exams Component Details Card
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(11),
                    topRight: Radius.circular(11),
                  ),
                  border: Border(bottom: BorderSide(color: Color(0xFFBFDBFE))),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 16, color: Color(0xFF1E40AF)),
                    const SizedBox(width: 8),
                    Text(
                      '${period == GradingPeriod.midterm ? "Prelim & Midterm" : "Final"} Exam Results',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E40AF),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    if (period == GradingPeriod.midterm) ...[
                      _buildExamRow('Prelim Exam', 'pexam', studentId, 10.0),
                      const SizedBox(height: 12),
                      _buildExamRow('Midterm Exam', 'mexam', studentId, 25.0),
                    ] else ...[
                      _buildExamRow('Final Exam', 'fexam', studentId, 35.0),
                    ]
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExamRow(String title, String typePrefix, String studentId, double weightPercent) {
    final exams = widget.state.activities.where((act) =>
        act.isLive &&
        act.categoryName.toLowerCase() == title.toLowerCase() &&
        act.sectionId == widget.state.activeSectionId).toList();

    double rawScore = 0.0;
    double hps = 100.0;
    String displayTitle = title;

    if (exams.isNotEmpty) {
      final act = exams.first;
      hps = act.hps;
      displayTitle = act.title;
      final scoreMatch = widget.state.scores.firstWhere(
        (sc) => sc.studentId == studentId && sc.activityId == act.id,
        orElse: () => GradeRecord(studentId: studentId, activityId: act.id, rawScore: 0.0),
      );
      rawScore = scoreMatch.rawScore;
    } else {
      final scoreMatch = widget.state.scores.firstWhere(
        (sc) => sc.studentId == studentId && (sc.activityId == '${typePrefix}_${widget.state.activeSectionId}' || sc.activityId == typePrefix),
        orElse: () => const GradeRecord(studentId: '', activityId: '', rawScore: 0.0),
      );
      rawScore = scoreMatch.rawScore;
    }

    final double scorePercent = hps > 0 ? (rawScore / hps) * 100 : 0.0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              displayTitle,
              style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 2),
            Text(
              'Weight contribution: ${weightPercent.toInt()}% of grade',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${rawScore.toInt()} / ${hps.toInt()}',
              style: GoogleFonts.jetBrainsMono(fontSize: 13.5, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 2),
            Text(
              '(${scorePercent.toStringAsFixed(1)}%)',
              style: GoogleFonts.jetBrainsMono(fontSize: 11.5, color: const Color(0xFF9E0B0F), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricCard(String label, String value, String desc, Color bgColor, Color textColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: textColor.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            desc,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: textColor.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
