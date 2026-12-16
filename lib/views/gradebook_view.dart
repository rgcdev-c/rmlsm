import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/grade_calculation_service.dart';
import '../services/export_service.dart';
import '../utils/date_format.dart';

/// Kind of column in the class-record grid.
enum _ColKind {
  score, // one raw-score cell per activity
  categoryPct, // group percentage for a category
  categoryWeighted, // the category's weighted contribution
  totalCs, // TOTAL CS — class-standing subtotal
  termGrade, // MTG / FTG for the sheet being viewed
  midtermCarry, // MTG shown on the Final sheet
  finalGrade, // combined final grade
  numeric, // equivalent numeric grade
  remarks,
}

class _Col {
  final String label;
  final double width;
  final _ColKind kind;
  final Activity? activity;
  final GradingCategory? category;
  final Color? headerBg;
  final Color? headerFg;
  final bool editableWeight;

  const _Col({
    required this.label,
    required this.width,
    required this.kind,
    this.activity,
    this.category,
    this.headerBg,
    this.headerFg,
    this.editableWeight = false,
  });
}

/// Everything needed to render (and export) one grading-period sheet.
class _SheetModel {
  final GradingPeriod period;
  final List<_Col> columns;
  final List<GradingCategory> categories;
  final Map<String, List<Activity>> activitiesByCategory;
  final double declaredWeight;

  const _SheetModel({
    required this.period,
    required this.columns,
    required this.categories,
    required this.activitiesByCategory,
    required this.declaredWeight,
  });
}

class GradebookView extends StatefulWidget {
  final AppStateController state;

  const GradebookView({Key? key, required this.state}) : super(key: key);

  @override
  State<GradebookView> createState() => _GradebookViewState();
}

class _GradebookViewState extends State<GradebookView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLabSheet = false;

  List<Student> get _sheetStudents {
    final hasLab = widget.state.activeCourse.schedule.contains('LAB:');
    return hasLab ? widget.state.studentsForSheet(isLab: _isLabSheet) : widget.state.students;
  }

  /// Attendance is injected as `att_<section>_<period>` activities; the LAB sheet
  /// gets its own `att_lab_...` rows so the two 5% columns never mix.
  static bool _attendanceInSheet(String activityId, bool useLab) =>
      activityId.startsWith('att_') && activityId.startsWith('att_lab_') == useLab;

  bool get _useLab => widget.state.activeCourse.schedule.contains('LAB:') && _isLabSheet;

  GradeSheetApproval _approvalFor(GradingPeriod period) => widget.state
      .sheetApprovalFor(widget.state.activeSectionId, period, isLab: _useLab);

  /// Draft → Submitted → Approved & Locked strip with the matching action.
  Widget _approvalBar(GradingPeriod period) {
    final state = widget.state;
    final approval = _approvalFor(period);
    final canApprove = state.isProgramHead || state.isSuperAdmin;
    final (String label, Color bg, Color fg) = switch (approval.status) {
      'approved' => ('Approved & Locked', const Color(0xFFECFDF5), const Color(0xFF065F46)),
      'submitted' => ('Submitted for review', const Color(0xFFEFF6FF), const Color(0xFF1E40AF)),
      'reopen_requested' => ('Reopen requested', const Color(0xFFFFFBEB), const Color(0xFF92400E)),
      _ => ('Draft — editable', const Color(0xFFF1F5F9), const Color(0xFF475569)),
    };
    final who = approval.approvedBy.isNotEmpty
        ? 'Approved by ${approval.approvedBy}'
        : approval.submittedBy.isNotEmpty
            ? 'Submitted by ${approval.submittedBy}'
            : 'Not yet submitted to the Program Head';

    Widget? action;
    void addAction(String text, VoidCallback onPressed, {bool filled = false}) {
      action = filled
          ? ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9E0B0F),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              child: Text(text, style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700)),
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF475569),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              child: Text(text, style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600)),
            );
    }

    if (canApprove) {
      if (approval.status == 'submitted' || approval.status == 'reopen_requested') {
        addAction(
            'Approve & Lock',
            () => state.approveGradeSheet(state.activeSectionId, period, isLab: _useLab),
            filled: true);
      } else if (approval.isApproved) {
        addAction('Reopen Sheet',
            () => state.reopenGradeSheet(state.activeSectionId, period, isLab: _useLab));
      }
    } else if (!state.isReadOnlyMonitor) {
      if (approval.status == 'draft' || approval.status == 'reopen_requested') {
        addAction(
            'Submit to Program Head',
            () => state.submitGradeSheet(state.activeSectionId, period, isLab: _useLab),
            filled: true);
      } else if (approval.isApproved) {
        addAction(
            'Request Reopen',
            () => state.requestReopenGradeSheet(state.activeSectionId, period,
                isLab: _useLab, note: 'Requested from the Grade Sheet'));
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
            child: Text(label,
                style: GoogleFonts.inter(
                    fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          ),
          Text(who,
              style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B))),
          if (action != null) action!,
        ],
      ),
    );
  }

  // One pair of horizontal controllers per sheet keeps the frozen header row
  // aligned with the horizontally scrolling body.
  final Map<GradingPeriod, ScrollController> _headerCtrls = {};
  final Map<GradingPeriod, ScrollController> _bodyCtrls = {};

  static const double _rowH = 34.0;
  static const double _headH = 64.0;
  static const double _wNo = 38.0;
  static const double _wId = 104.0;
  static const double _wName = 190.0;
  static const double _wScore = 50.0;
  static const double _wPct = 56.0;
  static const double _wWeighted = 78.0;
  static const double _wComputed = 88.0;

  double get _frozenWidth => _wNo + _wId + _wName;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    for (final p in [GradingPeriod.midterm, GradingPeriod.finalPeriod]) {
      final header = ScrollController();
      final body = ScrollController();
      body.addListener(() {
        if (header.hasClients && header.offset != body.offset) {
          header.jumpTo(body.offset);
        }
      });
      _headerCtrls[p] = header;
      _bodyCtrls[p] = body;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in _headerCtrls.values) {
      c.dispose();
    }
    for (final c in _bodyCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- MODEL ---

  /// Builds the column layout for a period directly from the grading template,
  /// so Projects and any teacher-defined custom category get their own column
  /// group automatically.
  _SheetModel _buildModel(GradingPeriod period) {
    final state = widget.state;
    final sectionId = state.activeSectionId;
    final hasLab = state.activeCourse.schedule.contains('LAB:');
    final useLab = hasLab && _isLabSheet;
    final categories = state.categoriesForCourse(
      state.activeCourse.subject,
      period,
      isLab: useLab,
    );

    // Column groups follow the MIDTERM_Genrec / FINAL_Genrec layout: class
    // standing, then the term examinations, with Attendance immediately before
    // the totals. Anything the teacher added that the template does not name is
    // appended after the known groups, before Attendance.
    int rank(GradingCategory c) {
      final i = kCategoryDisplayOrder
          .indexWhere((n) => n.toLowerCase() == c.name.toLowerCase());
      if (i != -1) return i;
      // Unknown custom category: sit with class standing, ahead of Attendance.
      return kCategoryDisplayOrder.indexOf('Prelim Exam') - 1;
    }

    final ordered = [...categories]..sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.name.compareTo(b.name);
      });

    final byCategory = <String, List<Activity>>{};
    final cols = <_Col>[];

    final sheetActivities = hasLab
        ? state.activities
            .where((a) => _attendanceInSheet(a.id, useLab) || a.isLabActivity == useLab)
            .toList()
        : state.activities;

    for (final cat in ordered) {
      final acts = GradeCalculationService.activitiesFor(
        sectionId: sectionId,
        categoryName: cat.name,
        period: period,
        activities: sheetActivities,
      )..sort((a, b) => a.date.compareTo(b.date));
      byCategory[cat.name] = acts;

      final abbr = _abbrev(cat.name);
      for (var i = 0; i < acts.length; i++) {
        cols.add(_Col(
          label: '$abbr${i + 1}',
          width: _wScore,
          kind: _ColKind.score,
          activity: acts[i],
          category: cat,
        ));
      }
      if (acts.isEmpty) {
        // Keep the group visible so the teacher can see the weight is declared
        // but nothing feeds it yet.
        cols.add(_Col(label: abbr, width: _wScore, kind: _ColKind.score, category: cat));
      }

      cols.add(_Col(label: '$abbr%', width: _wPct, kind: _ColKind.categoryPct, category: cat));
      final locked = isFixedWeightCategory(cat.name);
      cols.add(_Col(
        label: '${cat.name.toUpperCase()}\n(${(cat.weight * 100).toStringAsFixed(0)}%)',
        width: _wWeighted,
        kind: _ColKind.categoryWeighted,
        category: cat,
        headerBg: locked ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
        headerFg: locked ? const Color(0xFF1E40AF) : const Color(0xFF0F172A),
        editableWeight: !locked,
      ));
    }

    // TOTAL CS — the class-standing subtotal named on the template's GF sheet.
    final csWeight = ordered
        .where((c) => !isExamCategory(c.name))
        .fold<double>(0.0, (sum, c) => sum + c.weight * 100.0);
    cols.add(_Col(
      label: 'TOTAL CS\n(${csWeight.toStringAsFixed(0)}%)',
      width: _wComputed,
      kind: _ColKind.totalCs,
      headerBg: const Color(0xFFEFF6FF),
      headerFg: const Color(0xFF1E3A8A),
    ));

    if (period == GradingPeriod.finalPeriod) {
      cols.add(const _Col(
        label: 'FTG\n(Final Term)',
        width: _wComputed,
        kind: _ColKind.termGrade,
        headerBg: Color(0xFFF1F5F9),
        headerFg: Color(0xFF475569),
      ));
      cols.add(const _Col(
        label: 'MTG\n(Midterm)',
        width: _wComputed,
        kind: _ColKind.midtermCarry,
        headerBg: Color(0xFFE2E8F0),
        headerFg: Color(0xFF334155),
      ));
      cols.add(const _Col(
        label: 'FINAL\nGRADE',
        width: _wComputed,
        kind: _ColKind.finalGrade,
        headerBg: Color(0xFFFEF2F2),
        headerFg: Color(0xFF7F1D1D),
      ));
    } else {
      cols.add(const _Col(
        label: 'MTG\n(Midterm Grade)',
        width: _wComputed,
        kind: _ColKind.termGrade,
        headerBg: Color(0xFFFEF2F2),
        headerFg: Color(0xFF7F1D1D),
      ));
    }

    cols.add(const _Col(label: 'NUMERIC\nGRADE', width: 70, kind: _ColKind.numeric));
    cols.add(const _Col(label: 'REMARKS', width: 92, kind: _ColKind.remarks));

    final declared =
        ordered.fold<double>(0.0, (sum, c) => sum + c.weight * 100.0);

    return _SheetModel(
      period: period,
      columns: cols,
      categories: ordered,
      activitiesByCategory: byCategory,
      declaredWeight: declared,
    );
  }

  /// Per-student computed figures for one sheet.
  ({TermResult term, TermResult midterm, double finalGrade, EquivalentGradeRecord equiv})
      _computeFor(Student stud, GradingPeriod period) {
    final state = widget.state;
    final hasLab = state.activeCourse.schedule.contains('LAB:');
    final useLab = hasLab && _isLabSheet;
    final sheetCategories = state.templateForSubject(
      state.activeCourse.subject,
      isLab: useLab,
    );
    final sheetActivities = hasLab
        ? state.activities
            .where((a) => _attendanceInSheet(a.id, useLab) || a.isLabActivity == useLab)
            .toList()
        : state.activities;

    final term = GradeCalculationService.calculateTerm(
      studentId: stud.studentId,
      sectionId: state.activeSectionId,
      period: period,
      categories: sheetCategories,
      activities: sheetActivities,
      scores: state.scores,
    );
    final midterm = period == GradingPeriod.midterm
        ? term
        : GradeCalculationService.calculateTerm(
            studentId: stud.studentId,
            sectionId: state.activeSectionId,
            period: GradingPeriod.midterm,
            categories: sheetCategories,
            activities: sheetActivities,
            scores: state.scores,
          );

    final double headline = period == GradingPeriod.finalPeriod
        ? GradeCalculationService.calculateGrandFinalGrade(
            midtermTotal: midterm.percentage,
            finalTotal: term.percentage,
          )
        : term.percentage;

    final equiv = GradeCalculationService.getEquivalentGrade(headline, state.equivalentRules);
    return (term: term, midterm: midterm, finalGrade: headline, equiv: equiv);
  }

  // ----------------------------------------------------------------- BUILD ---

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 720;
            final pad = isCompact ? 12.0 : 24.0;
            return Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeaderBar(constraints.maxWidth),
                  SizedBox(height: isCompact ? 12 : 16),
                  _buildStatusStrip(isCompact),
                  SizedBox(height: isCompact ? 10 : 16),
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 2)),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      isScrollable: isCompact,
                      tabAlignment: isCompact ? TabAlignment.start : null,
                      labelColor: const Color(0xFF9E0B0F),
                      unselectedLabelColor: const Color(0xFF64748B),
                      indicatorColor: const Color(0xFF9E0B0F),
                      labelStyle: GoogleFonts.plusJakartaSans(
                        fontSize: isCompact ? 13 : 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                      tabs: const [
                        Tab(text: 'MIDTERM TERM CLASS RECORD'),
                        Tab(text: 'FINAL TERM CLASS RECORD'),
                      ],
                    ),
                  ),
                  SizedBox(height: isCompact ? 10 : 16),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildSheet(GradingPeriod.midterm, isCompact),
                        _buildSheet(GradingPeriod.finalPeriod, isCompact),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeaderBar(double maxWidth) {
    final isNarrow = maxWidth < 960;
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'The central computed academic record. Scores flow in from course activities and attendance.',
          style: GoogleFonts.inter(fontSize: isNarrow ? 12.5 : 14, color: const Color(0xFF475569)),
        ),
        const SizedBox(height: 4),
        Text(
          'Academic Class Record Ledger',
          style: GoogleFonts.plusJakartaSans(
            fontSize: isNarrow ? 22 : 26,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
            letterSpacing: -0.5,
          ),
        ),
      ],
    );

    final readOnly = widget.state.isReadOnlyMonitor;
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: isNarrow ? WrapAlignment.start : WrapAlignment.end,
      children: [
        if (!readOnly)
          _toolbarButton(
            icon: Icons.add_chart,
            label: 'Add Score Column',
            onPressed: _showAddAssessmentDialog,
          ),
        _toolbarButton(
          icon: Icons.sync,
          label: readOnly ? 'Refresh' : 'Sync from Activities',
          onPressed: _syncFromActivities,
        ),
        _toolbarButton(
          icon: Icons.download,
          label: 'Export CSV / Class Record',
          onPressed: _exportCurrentSheet,
        ),
        _toolbarButton(
          icon: Icons.table_view_outlined,
          label: 'Export .xlsx',
          onPressed: _exportWorkbook,
        ),
        _toolbarButton(
          icon: Icons.print_outlined,
          label: 'Print',
          onPressed: _printCurrentSheet,
        ),
        if (!readOnly)
          ElevatedButton.icon(
            onPressed: _saveAndRecompute,
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text('Save'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              backgroundColor: const Color(0xFF9E0B0F),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
      ],
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleBlock,
          const SizedBox(height: 12),
          actions,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: 16),
        actions,
      ],
    );
  }

  Widget _toolbarButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        foregroundColor: const Color(0xFF475569),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Widget _buildStatusStrip(bool isCompact) {
    final period = _tabController.index == 0 ? GradingPeriod.midterm : GradingPeriod.finalPeriod;
    final model = _buildModel(period);
    final total = model.declaredWeight;
    final ok = total.round() == 100;

    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ok ? const Color(0xFFA7F3D0) : const Color(0xFFFECDD3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.warning_amber_rounded,
            size: 13,
            color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
          ),
          const SizedBox(width: 5),
          Text(
            'Template weights: ${total.toStringAsFixed(0)}/100%',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
            ),
          ),
        ],
      ),
    );

    final info = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.grid_on, color: Color(0xFF9E0B0F), size: 18),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.state.activeCourse.subject} · Section ${widget.state.activeSection.name}'
                '${widget.state.activeCourse.schedule.contains('LAB:') ? (_isLabSheet ? ' · LAB Sheet' : ' · LEC Sheet') : ''} · '
                '${_sheetStudents.length} students enrolled',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formulaCaption(),
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 10.5,
                  color: const Color(0xFF627188),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final activeCourse = widget.state.activeCourse;
    final activeOwner = widget.state.courseAuthorLabel(activeCourse.id);
    final siblingCourseIds = widget.state.courses
        .where((c) =>
            !c.isArchived &&
            c.subject.toLowerCase() == activeCourse.subject.toLowerCase() &&
            widget.state.courseAuthorLabel(c.id) == activeOwner)
        .map((c) => c.id)
        .toSet();
    final courseSections = widget.state.sections
        .where((s) => siblingCourseIds.contains(s.courseId))
        .toList();
    final hasLab = activeCourse.schedule.contains('LAB:');
    final rightControls = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasLab)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in [('LEC', false), ('LAB', true)])
                  InkWell(
                    onTap: () => setState(() => _isLabSheet = entry.$2),
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: _isLabSheet == entry.$2 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        entry.$1,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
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
        if (courseSections.length > 1)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: widget.state.activeSectionId,
                isDense: true,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
                items: courseSections
                    .map((s) => DropdownMenuItem(
                          value: s.id,
                          child: Text('Section ${s.name}'),
                        ))
                    .toList(),
                onChanged: (id) {
                  if (id != null) widget.state.setActiveSection(id);
                },
              ),
            ),
          ),
        if (widget.state.isReadOnlyMonitor)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Text(
              'Read-Only Monitor',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF92400E),
              ),
            ),
          ),
        badge,
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 8),
                rightControls,
              ],
            )
          : Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 12),
                rightControls,
              ],
            ),
    );
  }

  // ----------------------------------------------------------------- SHEET ---

  Widget _buildSheet(GradingPeriod period, bool isCompact) {
    final model = _buildModel(period);
    final students = _sheetStudents;
    final frozenW = isCompact ? 148.0 : _frozenWidth;

    if (model.categories.isEmpty) {
      return _emptyState(
        icon: Icons.tune,
        title: 'No grading categories configured',
        message: 'Open Grading Template Setup to define the weighted categories for this period.',
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _approvalBar(period),
          // Sticky header row: frozen identity columns + horizontally synced rest.
          Row(
            children: [
              SizedBox(
                width: frozenW,
                height: _headH,
                child: Row(
                  children: isCompact
                      ? [
                          Expanded(child: _headerCell('STUDENT NAME', double.infinity, align: TextAlign.left)),
                        ]
                      : [
                          _headerCell('NO', _wNo),
                          _headerCell('STUDENT ID', _wId),
                          Expanded(child: _headerCell('STUDENT NAME', double.infinity, align: TextAlign.left)),
                        ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  controller: _headerCtrls[period],
                  physics: const NeverScrollableScrollPhysics(),
                  child: Row(
                    children: model.columns.map(_buildHeaderCell).toList(),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFCBD5E1)),
          Expanded(
            child: students.isEmpty
                ? _emptyState(
                    icon: Icons.people_outline,
                    title: 'No students in this section yet',
                    message: 'Share the section join code so students can enrol.',
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Frozen identity column pane.
                        SizedBox(
                          width: frozenW,
                          child: Column(children: _buildFrozenRows(students, isCompact)),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            controller: _bodyCtrls[period],
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: _buildScrollRows(model, students),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFrozenRows(List<Student> students, bool isCompact) {
    final rows = <Widget>[
      _frozenRow(const ['', 'Highest Possible Score'], const Color(0xFFF1F5F9), bold: true, isCompact: isCompact),
      _frozenRow(const ['', 'Date Administered'], const Color(0xFFF8FAFC), bold: true, isCompact: isCompact),
    ];
    for (var i = 0; i < students.length; i++) {
      final s = students[i];
      rows.add(_frozenRow(
        ['${i + 1}', s.studentId, s.name],
        i.isEven ? Colors.white : const Color(0xFFFCFDFE),
        isCompact: isCompact,
        student: s,
      ));
    }
    return rows;
  }

  Widget _frozenRow(
    List<String> values,
    Color bg, {
    bool bold = false,
    bool isCompact = false,
    Student? student,
  }) {
    // Label rows only carry a caption; student rows carry no/id/name.
    final no = values.length == 3 ? values[0] : values[0];
    final id = values.length == 3 ? values[1] : '';
    final name = values.length == 3 ? values[2] : values[1];

    return Container(
      height: _rowH,
      decoration: BoxDecoration(
        color: bg,
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 0.5),
          right: BorderSide(color: Color(0xFFCBD5E1), width: 1),
        ),
      ),
      child: Row(
        children: [
          if (!isCompact) ...[
            SizedBox(
              width: _wNo,
              child: Center(
                child: Text(no,
                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B))),
              ),
            ),
            SizedBox(
              width: _wId,
              child: Center(
                child: Text(
                  id,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    color: const Color(0xFF475569),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
          // Expanded absorbs the 1px right border so the frozen row never overflows.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: isCompact ? 11.5 : 12.5,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                    color: bold ? const Color(0xFF475569) : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ),
          ),
          if (student != null &&
              widget.state.hasAbsenceWarning(student.studentId,
                  sectionId: widget.state.activeSectionId, isLab: _useLab))
            Tooltip(
              message:
                  'Absence warning: ${widget.state.studentAbsenceCount(student.studentId, sectionId: widget.state.activeSectionId, isLab: _useLab)} unexcused absences',
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.warning_amber_rounded, size: 14, color: Color(0xFFB45309)),
              ),
            ),
          if (student != null && !widget.state.isReadOnlyMonitor)
            PopupMenuButton<String>(
              tooltip: 'GRC grade status (INC / UD / OD / FDA)',
              onSelected: (v) => widget.state.setStudentGradeOverride(
                widget.state.activeSectionId,
                student.studentId,
                v == 'NUMERIC' ? null : v,
                isLab: _useLab,
              ),
              itemBuilder: (_) => [
                for (final c in ['NUMERIC', ...kSpecialGradeStatuses])
                  PopupMenuItem(value: c, child: Text(c, style: GoogleFonts.inter(fontSize: 12))),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  widget.state.studentGradeOverride(widget.state.activeSectionId,
                          student.studentId,
                          isLab: _useLab) ??
                      '—',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF9E0B0F),
                  ),
                ),
              ),
            ),
          if (student != null && widget.state.currentRole != 'student')
            Tooltip(
              message: 'Remove from section',
              child: InkWell(
                onTap: () => _confirmUnenrollStudent(student),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Icon(Icons.person_remove_outlined, size: 14, color: Color(0xFF94A3B8)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _confirmUnenrollStudent(Student student) {
    final secId = widget.state.activeSectionId;
    final secName = widget.state.activeSection.name;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          'Remove Student from Section $secName?',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Remove ${student.name} (${student.studentId}) from Section $secName of ${widget.state.activeCourse.subject}?\n\n'
          'Their account and other enrolled subjects will not be affected.',
          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final ok = await widget.state.unenrollStudentFromSection(student.studentId, secId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Removed ${student.name} from Section $secName.'
                          : 'Could not remove student. Please try again.',
                    ),
                    backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
                  ),
                );
              }
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildScrollRows(_SheetModel model, List<Student> students) {
    final rows = <Widget>[
      // HPS row — each cell is tappable to change that assessment's HPS.
      Container(
        color: const Color(0xFFF1F5F9),
        child: Row(children: model.columns.map((c) => _hpsCell(c, model)).toList()),
      ),
      // Date row — the date each assessment was administered.
      Container(
        color: const Color(0xFFF8FAFC),
        child: Row(children: model.columns.map(_dateCell).toList()),
      ),
    ];

    for (var i = 0; i < students.length; i++) {
      final stud = students[i];
      final computed = _computeFor(stud, model.period);
      rows.add(Container(
        color: i.isEven ? Colors.white : const Color(0xFFFCFDFE),
        child: Row(
          children: model.columns.map((c) => _studentCell(c, stud, computed, model)).toList(),
        ),
      ));
    }
    return rows;
  }

  // ----------------------------------------------------------------- CELLS ---

  Widget _headerCell(String label, double width, {TextAlign align = TextAlign.center}) {
    return Container(
      width: width,
      height: _headH,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(right: BorderSide(color: Color(0xFFE2E8F0), width: 0.5)),
      ),
      child: Align(
        alignment: align == TextAlign.left ? Alignment.centerLeft : Alignment.center,
        child: Text(
          label,
          textAlign: align,
          style: GoogleFonts.inter(
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCell(_Col col) {
    final bg = col.headerBg ?? const Color(0xFFF8FAFC);
    final fg = col.headerFg ?? const Color(0xFF334155);

    VoidCallback? onTap;
    String? tooltip;
    final colPeriod = col.activity?.period ?? col.category?.period;
    final locked = colPeriod != null &&
        widget.state.isSheetLocked(widget.state.activeSectionId, colPeriod, isLab: _useLab);
    if (locked) {
      tooltip = 'Grade sheet is locked — reopen it before editing';
    } else if (col.kind == _ColKind.categoryWeighted && col.category != null) {
      onTap = () => _showWeightEditDialog(col.category!);
      tooltip = 'Tap to edit the ${col.category!.name} weight';
    } else if (col.kind == _ColKind.score && col.activity != null) {
      onTap = () => _showColumnActionsSheet(col.activity!);
      tooltip = '${col.activity!.title}\nTap to remap or edit this column';
    }

    Widget content = Container(
      width: col.width,
      height: _headH,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        border: const Border(right: BorderSide(color: Color(0xFFE2E8F0), width: 0.5)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              col.label,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: col.kind == _ColKind.score ? 10.5 : 9.5,
                fontWeight: FontWeight.bold,
                color: fg,
                decoration: onTap != null && col.kind == _ColKind.categoryWeighted
                    ? TextDecoration.underline
                    : null,
              ),
            ),
            if (col.activity != null && !col.activity!.isLive)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  col.activity!.isScheduled ? 'SCHEDULED' : 'DRAFT',
                  style: GoogleFonts.inter(
                    fontSize: 7.5,
                    fontWeight: FontWeight.bold,
                    color: col.activity!.isScheduled
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (onTap != null) content = InkWell(onTap: onTap, child: content);
    if (tooltip != null) content = Tooltip(message: tooltip, child: content);
    return content;
  }

  Widget _cellShell(double width, Widget child) {
    return Container(
      width: width,
      height: _rowH,
      decoration: const BoxDecoration(
        border: Border(
          right: BorderSide(color: Color(0xFFE2E8F0), width: 0.5),
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 0.5),
        ),
      ),
      child: Center(child: child),
    );
  }

  Widget _hpsCell(_Col col, _SheetModel model) {
    switch (col.kind) {
      case _ColKind.score:
        if (col.activity == null) {
          return _cellShell(col.width, _muted('—'));
        }
        return _cellShell(
          col.width,
          InkWell(
            onTap: () => _showHpsEditDialog(col.activity!),
            child: Text(
              _num(col.activity!.hps),
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1D4ED8),
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        );
      case _ColKind.categoryPct:
        return _cellShell(col.width, _muted('%'));
      case _ColKind.categoryWeighted:
        final acts = model.activitiesByCategory[col.category!.name] ?? const [];
        final sum = acts.fold<double>(0.0, (s, a) => s + a.hps);
        return _cellShell(
          col.width,
          Text(
            '/${_num(sum)}',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1D4ED8),
            ),
          ),
        );
      default:
        return _cellShell(col.width, _muted('%'));
    }
  }

  Widget _dateCell(_Col col) {
    if (col.kind == _ColKind.score && col.activity != null) {
      return _cellShell(
        col.width,
        Text(
          _shortDate(col.activity!.date),
          style: GoogleFonts.inter(fontSize: 9.5, color: const Color(0xFF64748B)),
        ),
      );
    }
    return _cellShell(col.width, _muted('—'));
  }

  Widget _studentCell(
    _Col col,
    Student stud,
    ({TermResult term, TermResult midterm, double finalGrade, EquivalentGradeRecord equiv}) c,
    _SheetModel model,
  ) {
    switch (col.kind) {
      case _ColKind.score:
        if (col.activity == null) return _cellShell(col.width, _muted('—'));
        final rec = widget.state.scores.firstWhere(
          (sc) => sc.studentId == stud.studentId && sc.activityId == col.activity!.id,
          orElse: () =>
              GradeRecord(studentId: stud.studentId, activityId: col.activity!.id, rawScore: 0.0),
        );
        return _cellShell(
          col.width,
          InkWell(
            onTap: () => _showScoreEditDialog(stud, col.activity!, rec.rawScore),
            child: Text(
              _num(rec.rawScore),
              style: GoogleFonts.jetBrainsMono(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF9E0B0F),
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        );

      case _ColKind.categoryPct:
        final res = c.term.categoryNamed(col.category!.name);
        if (res == null || !res.hasData) return _cellShell(col.width, _muted('—'));
        return _cellShell(
          col.width,
          Text(
            res.percentage!.toStringAsFixed(2),
            style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF0F172A)),
          ),
        );

      case _ColKind.categoryWeighted:
        final res = c.term.categoryNamed(col.category!.name);
        if (res == null || !res.hasData) return _cellShell(col.width, _muted('—'));
        final locked = isFixedWeightCategory(col.category!.name);
        return _cellShell(
          col.width,
          Text(
            res.earnedPoints.toStringAsFixed(2),
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: locked ? const Color(0xFF1E40AF) : const Color(0xFF0F172A),
            ),
          ),
        );

      case _ColKind.totalCs:
        return _cellShell(
          col.width,
          Text(
            c.term.classStandingPoints.toStringAsFixed(2),
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E40AF),
            ),
          ),
        );

      case _ColKind.termGrade:
        return _cellShell(col.width, _badge(c.term.percentage, c.term.isComplete));

      case _ColKind.midtermCarry:
        return _cellShell(
          col.width,
          _badge(c.midterm.percentage, c.midterm.isComplete,
              bg: const Color(0xFFE2E8F0), fg: const Color(0xFF334155)),
        );

      case _ColKind.finalGrade:
        return _cellShell(col.width, _badge(c.finalGrade, c.term.isComplete && c.midterm.isComplete));

      case _ColKind.numeric:
        return _cellShell(
          col.width,
          Text(
            c.equiv.numeric.toStringAsFixed(2),
            style: GoogleFonts.jetBrainsMono(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF9E0B0F),
            ),
          ),
        );

      case _ColKind.remarks:
        final passed = c.equiv.remarks.toUpperCase() != 'FAILED';
        return _cellShell(
          col.width,
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: passed ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              c.equiv.remarks,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: passed ? const Color(0xFF065F46) : const Color(0xFF991B1B),
              ),
            ),
          ),
        );
    }
  }

  /// Computed grade badge. An asterisk marks a term that is still in progress,
  /// i.e. the figure is the grade for the work graded so far.
  Widget _badge(double value, bool complete, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg ?? const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '${value.toStringAsFixed(2)}%${complete ? '' : '*'}',
        style: GoogleFonts.jetBrainsMono(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg ?? const Color(0xFF7F1D1D),
        ),
      ),
    );
  }

  Widget _muted(String t) =>
      Text(t, style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)));

  Widget _emptyState({required IconData icon, required String title, required String message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: const Color(0xFFCBD5E1)),
            const SizedBox(height: 14),
            Text(title,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 16, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A))),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B))),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- UTILITIES ---

  /// Spells out the transmutation currently in force, so the printed figures
  /// are never a mystery.
  String _formulaCaption() {
    final s = widget.state.gradingSettings;
    final base = s.transmutationBase;
    final span = (100 - base).toStringAsFixed(0);
    final mtg = (s.midtermShare * 100).toStringAsFixed(0);
    final ftg = (s.finalShare * 100).toStringAsFixed(0);
    final group = base == 0
        ? 'group % = raw/HPS×100'
        : 'group % = raw/HPS×$span+${base.toStringAsFixed(0)}';
    return '$group   ·   final grade = MTG×$mtg% + FTG×$ftg%';
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  static String _shortDate(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return raw.length >= 10 ? raw.substring(0, 10) : raw;
    return '${d.month}/${d.day}/${d.year % 100}';
  }

  static String _abbrev(String categoryName) {
    final n = categoryName.toLowerCase();
    if (n.startsWith('quiz')) return 'Q';
    if (n.startsWith('assign')) return 'A';
    if (n.startsWith('recit')) return 'R';
    if (n.startsWith('attend')) return 'ATT';
    if (n == 'prelim exam') return 'PRE';
    if (n == 'midterm exam') return 'MID';
    if (n == 'final exam') return 'FX';
    if (n.startsWith('project')) return 'PRJ';
    // Custom categories: first three letters, uppercased.
    final letters = categoryName.replaceAll(RegExp(r'[^A-Za-z]'), '');
    return (letters.isEmpty ? 'C' : letters.substring(0, letters.length.clamp(1, 3))).toUpperCase();
  }

  // --------------------------------------------------------------- ACTIONS ---

  /// Builds the current sheet as a table of plain strings, shared by CSV export
  /// and the print document so both always match what is on screen.
  ({List<String> headers, List<List<String>> rows}) _tabulate(GradingPeriod period) {
    final model = _buildModel(period);
    final headers = <String>['NO', 'STUDENT ID', 'STUDENT NAME'];
    for (final c in model.columns) {
      headers.add(c.label.replaceAll('\n', ' '));
    }

    final rows = <List<String>>[];

    // HPS and date rows travel with the export so the sheet is self-describing.
    final hpsRow = <String>['', '', 'HIGHEST POSSIBLE SCORE'];
    final dateRow = <String>['', '', 'DATE ADMINISTERED'];
    for (final c in model.columns) {
      if (c.kind == _ColKind.score && c.activity != null) {
        hpsRow.add(_num(c.activity!.hps));
        dateRow.add(_shortDate(c.activity!.date));
      } else if (c.kind == _ColKind.categoryWeighted && c.category != null) {
        final acts = model.activitiesByCategory[c.category!.name] ?? const [];
        hpsRow.add('/${_num(acts.fold<double>(0.0, (s, a) => s + a.hps))}');
        dateRow.add('');
      } else {
        hpsRow.add('');
        dateRow.add('');
      }
    }
    rows..add(hpsRow)..add(dateRow);

    var i = 1;
    for (final stud in _sheetStudents) {
      final c = _computeFor(stud, period);
      final row = <String>[i.toString(), stud.studentId, stud.name];
      for (final col in model.columns) {
        switch (col.kind) {
          case _ColKind.score:
            if (col.activity == null) {
              row.add('');
            } else {
              final rec = widget.state.scores.firstWhere(
                (sc) => sc.studentId == stud.studentId && sc.activityId == col.activity!.id,
                orElse: () => GradeRecord(
                    studentId: stud.studentId, activityId: col.activity!.id, rawScore: 0.0),
              );
              row.add(_num(rec.rawScore));
            }
            break;
          case _ColKind.categoryPct:
            final r = c.term.categoryNamed(col.category!.name);
            row.add(r?.percentage?.toStringAsFixed(2) ?? '');
            break;
          case _ColKind.categoryWeighted:
            final r = c.term.categoryNamed(col.category!.name);
            row.add(r != null && r.hasData ? r.earnedPoints.toStringAsFixed(2) : '');
            break;
          case _ColKind.totalCs:
            row.add(c.term.classStandingPoints.toStringAsFixed(2));
            break;
          case _ColKind.termGrade:
            row.add(c.term.percentage.toStringAsFixed(2));
            break;
          case _ColKind.midtermCarry:
            row.add(c.midterm.percentage.toStringAsFixed(2));
            break;
          case _ColKind.finalGrade:
            row.add(c.finalGrade.toStringAsFixed(2));
            break;
          case _ColKind.numeric:
            row.add(c.equiv.numeric.toStringAsFixed(2));
            break;
          case _ColKind.remarks:
            row.add(c.equiv.remarks);
            break;
        }
      }
      rows.add(row);
      i++;
    }

    return (headers: headers, rows: rows);
  }

  GradingPeriod get _currentPeriod =>
      _tabController.index == 0 ? GradingPeriod.midterm : GradingPeriod.finalPeriod;

  /// Multi-sheet workbook matching `GRADESHEET TEMPLATE.xlsx`: one Genrec tab per
  /// grading period plus the official Report of Grades, for the active sheet.
  void _exportWorkbook() {
    if (_sheetStudents.isEmpty) {
      _toast('Nothing to export — this section has no students yet.', error: true);
      return;
    }
    final midterm = _tabulate(GradingPeriod.midterm);
    final finals = _tabulate(GradingPeriod.finalPeriod);
    final report = <List<String>>[
      ['NO', 'STUDENT ID', 'STUDENT NAME', 'MIDTERM GRADE', 'FINAL TERM', 'FINAL GRADE', 'EQUIV', 'REMARKS'],
    ];
    var i = 1;
    for (final stud in _sheetStudents) {
      final c = _computeFor(stud, GradingPeriod.finalPeriod);
      final override = widget.state.studentGradeOverride(
        widget.state.activeSectionId,
        stud.studentId,
        isLab: _useLab,
      );
      report.add([
        i.toString(),
        stud.studentId,
        stud.name,
        c.midterm.percentage.toStringAsFixed(2),
        c.term.percentage.toStringAsFixed(2),
        override ?? c.finalGrade.toStringAsFixed(2),
        override ?? c.equiv.numeric.toStringAsFixed(2),
        override != null ? specialGradeRemarks(override) : c.equiv.remarks,
      ]);
      i++;
    }

    final course = widget.state.activeSubjectCode.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final name = ExportService.stampedName(
        'gradesheet-${_useLab ? 'lab' : 'lec'}-$course-${widget.state.activeSection.name}');
    final ok = ExportService.exportExcelWorkbook(fileName: name, sheets: {
      'MIDTERM_Genrec': [midterm.headers, ...midterm.rows],
      'FINAL_Genrec': [finals.headers, ...finals.rows],
      'Report of Grades': report,
    });
    if (ok) {
      widget.state.addAuditItem(
        'GRADESHEET EXPORTED',
        'Exported the ${_useLab ? 'LAB' : 'LEC'} multi-sheet workbook for ${_sheetStudents.length} students.',
        widget.state.currentTeacher.name,
        newValue: '$name.xlsx',
        sourceLabel: 'Gradebook',
      );
      _toast('Exported $name.xlsx');
    } else {
      _toast('Export is only available when running in a browser.', error: true);
    }
  }

  void _exportCurrentSheet() {    if (_sheetStudents.isEmpty) {
      _toast('Nothing to export — this section has no students yet.', error: true);
      return;
    }
    final period = _currentPeriod;
    final table = _tabulate(period);
    final label = period == GradingPeriod.midterm ? 'midterm' : 'final';
    final course = widget.state.activeSubjectCode.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final name = ExportService.stampedName(
        'gradebook-$label-$course-${widget.state.activeSection.name}');

    final ok = ExportService.exportCsv(
      fileName: name,
      rows: [table.headers, ...table.rows],
    );

    if (ok) {
      widget.state.addAuditItem(
        'GRADEBOOK EXPORTED',
        'Exported the ${label == 'midterm' ? 'Midterm' : 'Final Term'} class record '
            'for ${_sheetStudents.length} students as CSV.',
        widget.state.currentTeacher.name,
        newValue: '$name.csv',
        sourceLabel: 'Gradebook',
      );
      _toast('Exported $name.csv');
    } else {
      _toast('Export is only available when running in a browser.', error: true);
    }
  }

  void _printCurrentSheet() {
    if (_sheetStudents.isEmpty) {
      _toast('Nothing to print — this section has no students yet.', error: true);
      return;
    }
    final period = _currentPeriod;
    final table = _tabulate(period);
    final course = widget.state.activeCourse;
    final title = period == GradingPeriod.midterm
        ? 'Midterm Term Class Record'
        : 'Final Term Class Record';

    final body = StringBuffer()
      ..write('<div class="letterhead">'
          '<div class="inst">${ExportService.escapeHtml(course.subject)}</div>'
          '<div class="doc">${ExportService.escapeHtml(title.toUpperCase())}</div>'
          '<div class="dept">Section ${ExportService.escapeHtml(widget.state.activeSection.name)}'
          ' · ${ExportService.escapeHtml(course.semester)} · ${ExportService.escapeHtml(course.schoolYear)}</div>'
          '</div><hr>')
      ..write(ExportService.buildHtmlTable(
        headers: table.headers,
        rows: table.rows,
        centerFrom: 3,
      ))
      ..write('<p class="footnote">Figures marked * are computed from the work graded so far. '
          'Generated ${DateTime.now()}.</p>');

    final ok = ExportService.printDocument(
      title: '$title — ${course.subject}',
      bodyHtml: body.toString(),
      fallbackFileName: '${ExportService.stampedName('class-record')}.html',
    );
    if (ok) {
      _toast('Print document opened.');
    } else {
      _toast('Printing is only available when running in a browser.', error: true);
    }
  }

  void _syncFromActivities() async {
    widget.state.syncAttendanceToGradebook();
    await widget.state.refreshAllData();
    if (!mounted) return;
    setState(() {});
    _toast('Synced attendance and reloaded course activities into the gradebook.');
  }

  void _saveAndRecompute() {
    // Scores persist as they are entered; this records an explicit checkpoint
    // and forces a recomputation pass over the visible sheet.
    setState(() {});
    widget.state.addAuditItem(
      'GRADEBOOK SAVED',
      'Recomputed and saved the ${_currentPeriod == GradingPeriod.midterm ? 'Midterm' : 'Final Term'} '
          'class record for ${_sheetStudents.length} students.',
      widget.state.currentTeacher.name,
      sourceLabel: 'Gradebook',
    );
    _toast('Class record saved and recomputed.');
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE11D48) : const Color(0xFF059669),
    ));
  }

  // --------------------------------------------------------------- DIALOGS ---

  void _showAddAssessmentDialog() {
    if (widget.state.isReadOnlyMonitor) return;
    final period = _currentPeriod;
    final categories = widget.state.categoriesForPeriod(period);
    if (categories.isEmpty) {
      _toast('Define grading categories first in Grading Template Setup.', error: true);
      return;
    }
    if (widget.state.activeSectionId.isEmpty) {
      _toast('Select a section before adding an assessment.', error: true);
      return;
    }

    final titleCtrl = TextEditingController();
    final hpsCtrl = TextEditingController(text: '100');
    String category = categories.first.name;
    DateTime date = DateTime.now();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text('Add Score Column', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Creates a graded column on the '
                  '${period == GradingPeriod.midterm ? 'Midterm' : 'Final Term'} sheet for '
                  'section ${widget.state.activeSection.name}.',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Assessment title', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(
                      labelText: 'Grading category', border: OutlineInputBorder()),
                  items: categories
                      .map((c) => DropdownMenuItem(
                            value: c.name,
                            child: Text('${c.name} (${(c.weight * 100).toStringAsFixed(0)}%)'),
                          ))
                      .toList(),
                  onChanged: (v) => setDialog(() => category = v ?? category),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: hpsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Highest Possible Score (HPS)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setDialog(() => date = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                        labelText: 'Date administered', border: OutlineInputBorder()),
                    child: Text('${date.month}/${date.day}/${date.year}'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
              onPressed: () {
                final hps = double.tryParse(hpsCtrl.text);
                if (titleCtrl.text.trim().isEmpty || hps == null || hps <= 0) {
                  _toast('Enter a title and a positive HPS.', error: true);
                  return;
                }
                widget.state.addActivity(Activity(
                  id: 'gb_${DateTime.now().millisecondsSinceEpoch}',
                  title: titleCtrl.text.trim(),
                  categoryName: category,
                  hps: hps,
                  date: date.toIso8601String(),
                  period: period,
                  sectionId: widget.state.activeSectionId,
                  activityType: 'Gradebook assessment',
                ));
                Navigator.pop(context);
                _toast('Added "${titleCtrl.text.trim()}" to $category.');
              },
              child: const Text('Add Column'),
            ),
          ],
        ),
      ),
    );
  }

  /// Column actions: change which category/period an assessment feeds, edit its
  /// HPS, or toggle it between draft and published.
  void _showColumnActionsSheet(Activity activity) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activity.title, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Currently feeding: ${activity.categoryName} · HPS ${_num(activity.hps)}',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 4),
            Text(
              activity.isScheduled
                  ? 'Status: Scheduled (${formatRawDateTime(activity.publishAt!)})'
                  : activity.isPublished
                      ? 'Status: Published'
                      : 'Status: Draft (excluded from grades)',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: activity.isScheduled
                    ? const Color(0xFF1D4ED8)
                    : activity.isPublished
                        ? const Color(0xFF047857)
                        : const Color(0xFFB45309),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _showHpsEditDialog(activity);
            },
            child: const Text('Edit HPS'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _showRemapDialog(activity);
            },
            child: const Text('Change category'),
          ),
          TextButton(
            onPressed: () {
              widget.state.setActivityPublished(activity.id, !activity.isLive);
              Navigator.pop(context);
            },
            child: Text(activity.isLive ? 'Return to draft' : 'Publish now'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showRemapDialog(Activity activity) {
    if (widget.state.isReadOnlyMonitor) return;
    String category = activity.categoryName;
    GradingPeriod period = GradeCalculationService.sheetPeriod(activity.period);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) {
          final options = widget.state.categoriesForPeriod(period);
          final names = options.map((c) => c.name).toList();
          if (!names.contains(category) && names.isNotEmpty) category = names.first;

          return AlertDialog(
            title: Text('Change Gradebook Mapping',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose which column group "${activity.title}" feeds.',
                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<GradingPeriod>(
                    initialValue: period,
                    decoration: const InputDecoration(
                        labelText: 'Grading period', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(
                          value: GradingPeriod.midterm, child: Text('Midterm sheet')),
                      DropdownMenuItem(
                          value: GradingPeriod.finalPeriod, child: Text('Final Term sheet')),
                    ],
                    onChanged: (v) => setDialog(() => period = v ?? period),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: names.contains(category) ? category : null,
                    decoration: const InputDecoration(
                        labelText: 'Grading category', border: OutlineInputBorder()),
                    items: options
                        .map((c) => DropdownMenuItem(
                              value: c.name,
                              child: Text('${c.name} (${(c.weight * 100).toStringAsFixed(0)}%)'),
                            ))
                        .toList(),
                    onChanged: (v) => setDialog(() => category = v ?? category),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
                onPressed: () {
                  widget.state.remapActivity(activity.id, categoryName: category, period: period);
                  Navigator.pop(context);
                  _toast('"${activity.title}" now feeds $category.');
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showHpsEditDialog(Activity activity) {
    if (widget.state.isReadOnlyMonitor) return;
    final controller = TextEditingController(text: _num(activity.hps));
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit HPS for ${activity.title}',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Category "${activity.categoryName}" · current HPS ${_num(activity.hps)}',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Highest Possible Score (HPS)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
            onPressed: () {
              final newHps = double.tryParse(controller.text);
              if (newHps == null || newHps <= 0) {
                _toast('HPS must be a positive number.', error: true);
                return;
              }
              widget.state.updateActivityHps(activity.id, newHps);
              Navigator.pop(context);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _showScoreEditDialog(Student student, Activity activity, double currentScore) {
    if (widget.state.isReadOnlyMonitor) return;
    if (widget.state.isSheetLocked(widget.state.activeSectionId, activity.period,
        isLab: _useLab)) {
      _toast('This grade sheet is locked. Reopen it before editing scores.', error: true);
      return;
    }
    final controller = TextEditingController(text: _num(currentScore));
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit Score for ${student.name}',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${activity.title} · HPS ${_num(activity.hps)} · feeds ${activity.categoryName}',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: 'Raw score earned', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
            onPressed: () {
              final newScore = double.tryParse(controller.text);
              if (newScore == null || newScore < 0 || newScore > activity.hps) {
                _toast('Score must be between 0 and ${_num(activity.hps)}.', error: true);
                return;
              }
              widget.state.saveStudentScore(student.studentId, activity.id, newScore);
              Navigator.pop(context);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _showWeightEditDialog(GradingCategory category) {
    if (widget.state.isReadOnlyMonitor) return;
    final controller =
        TextEditingController(text: (category.weight * 100).toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit Weight — ${category.name}',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Share of the ${category.period == GradingPeriod.midterm ? 'Midterm' : 'Final Term'} '
              'grade allocated to this category.',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Weight percentage (%)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
            onPressed: () {
              final v = double.tryParse(controller.text);
              if (v == null || v < 0 || v > 100) {
                _toast('Enter a percentage between 0 and 100.', error: true);
                return;
              }
              widget.state.updateCategoryWeight(category.name, v, category.period);
              Navigator.pop(context);
            },
            child: const Text('Update Weight'),
          ),
        ],
      ),
    );
  }
}
