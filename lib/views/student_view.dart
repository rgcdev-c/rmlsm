import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/export_service.dart';
import '../services/grade_calculation_service.dart';
import '../services/push_service.dart';
import '../services/supabase_service.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/date_format.dart';
import '../widgets/linkified_text.dart';

class StudentView extends StatefulWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const StudentView({
    Key? key,
    required this.onNavigate,
    required this.state,
  }) : super(key: key);

  @override
  State<StudentView> createState() => _StudentViewState();
}

class _StudentViewState extends State<StudentView> {
  bool _pushOn = false;
  bool _pushBusy = false;
  final TextEditingController _firstJoinCodeController = TextEditingController();

  @override
  void dispose() {
    _firstJoinCodeController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // A subscription survives reloads; only re-offer the prompt when it is gone.
    PushService.syncExisting().then((on) {
      if (!mounted) return;
      if (on) {
        setState(() => _pushOn = true);
        return;
      }
      // Ask once right after sign-in. The dialog's Enable button is the tap the
      // browser requires — nothing can prompt on its own.
      if (PushService.isSupported && !PushService.wasAsked) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _showPushPrompt());
      }
    });
  }

  Future<void> _showPushPrompt() async {
    if (!mounted || _pushOn) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turn on notifications?'),
        content: const Text(
            'Get an alert when a teacher posts a new activity, lesson or announcement — even when CCS LMS is closed. You can turn this off in your browser settings anytime.'),
        actions: [
          TextButton(
            onPressed: () {
              PushService.markAsked();
              Navigator.pop(ctx);
            },
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () {
              PushService.markAsked();
              Navigator.pop(ctx);
              _enablePush();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF9E0B0F),
              foregroundColor: Colors.white,
            ),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
  }

  /// Phone widths get tighter page and card insets.
  bool get _isNarrow => MediaQuery.sizeOf(context).width < 640;

  @override
  Widget build(BuildContext context) {
    final String activeStudentId = widget.state.activeStudentId;

    final midtermPercent = GradeCalculationService.calculateTermTotal(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.midterm,
      categories: widget.state.categories,
      activities: widget.state.activities,
      scores: widget.state.scores,
    );

    final finalPercent = GradeCalculationService.calculateTermTotal(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.finalPeriod,
      categories: widget.state.categories,
      activities: widget.state.activities,
      scores: widget.state.scores,
    );

    final grandFinalPercent = GradeCalculationService.calculateGrandFinalGrade(
      midtermTotal: midtermPercent,
      finalTotal: finalPercent,
    );

    final equivRecord = GradeCalculationService.getEquivalentGrade(
      grandFinalPercent,
      widget.state.equivalentRules,
    );

    // The teacher controls whether computed standing is released to students.
    final bool gradesVisible = widget.state.activeCourseGradesVisible;
    final bool isMobile = _isNarrow;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // First thing on the page: it disappears once notifications are on.
          _buildPushCard(),
          _buildInstallCard(),
          if (activeStudentId.isEmpty && widget.state.activeSectionId.isNotEmpty) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_add_alt_1_outlined, size: 18, color: Color(0xFF9E0B0F)),
                      const SizedBox(width: 8),
                      Text(
                        'Testing as ${widget.state.currentTeacher.name} — enroll into Section ${widget.state.activeSection.name} to save quiz scores & filter your classes.',
                        style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF9E0B0F)),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final nameParts = widget.state.currentTeacher.name.trim().split(RegExp(r'\s+'));
                      final first = nameParts.isNotEmpty ? nameParts.first : 'Test';
                      final last = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : 'Student';
                      await widget.state.registerStudentProfile(
                        studentId: 'TEST-${widget.state.activeSection.name.replaceAll(' ', '')}',
                        firstName: first,
                        lastName: last,
                        sectionId: widget.state.activeSectionId,
                        email: widget.state.currentTeacher.email,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Enrolled as test student in Section ${widget.state.activeSection.name}!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Enroll Me (Test)'),
                  ),
                ],
              ),
            ),
          ],
          // Header block (+ student preview picker when a teacher switches to Student View)
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back${(widget.state.currentStudent?.firstName ?? '').isNotEmpty ? ', ${widget.state.currentStudent!.firstName}' : ''}! Stay on top of your classes, lessons, and upcoming deadlines.',
                    style: GoogleFonts.inter(
                      fontSize: isMobile ? 12.5 : 14,
                      color: const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Student Workspace Hub',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: isMobile ? 22 : 26,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (activeStudentId.isNotEmpty && widget.state.courses.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => _showJoinSubjectDialog(context),
                      icon: const Icon(Icons.add, size: 17),
                      label: Text(
                        '+ Join Subject',
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF9E0B0F),
                        side: const BorderSide(color: Color(0xFF9E0B0F)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  if (widget.state.currentStudent == null && widget.state.allStudents.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.visibility_outlined, size: 16, color: Color(0xFF9E0B0F)),
                          const SizedBox(width: 8),
                          Text(
                            'Previewing:',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF475569),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: widget.state.allStudents.any((s) => s.studentId == activeStudentId)
                                  ? activeStudentId
                                  : null,
                              isDense: true,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                              items: widget.state.allStudents.map((s) {
                                final count = widget.state.enrolledSectionIdsFor(s.studentId).length;
                                final suffix = count == 0 ? ' · 0 classes' : '';
                                return DropdownMenuItem(
                                  value: s.studentId,
                                  child: Text('${s.name} (${s.studentId})$suffix'),
                                );
                              }).toList(),
                              onChanged: (id) {
                                if (id != null) widget.state.setPreviewStudent(id);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              ],
            ),
          ),
          if (widget.state.courses.where((c) => !c.isArchived).length > 1) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.state.courses
                  .where((c) => !c.isArchived)
                  .map((c) {
                    final selected = c.id == widget.state.activeCourseId;
                    return ChoiceChip(
                      label: Text(
                        c.subject,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      selected: selected,
                      selectedColor: const Color(0xFF9E0B0F),
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.white,
                      side: BorderSide(
                        color: selected ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0),
                      ),
                      onSelected: (_) => widget.state.setActiveCourse(c.id),
                    );
                  })
                  .toList(),
            ),
          ],
          const SizedBox(height: 20),

          if (activeStudentId.isNotEmpty) _buildTodoCard(activeStudentId),

          if (activeStudentId.isNotEmpty && widget.state.courses.isEmpty) ...[
            _buildJoinSectionCard(context, isFirstEnroll: true),
          ] else ...[
          // Hero Standing Banner Card (Stitch white academic surface)
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(isMobile ? 16 : 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Builder(builder: (_) {
              final activeCourse = widget.state.activeCourse;
              final termText = [
                if (activeCourse.semester.isNotEmpty) activeCourse.semester,
                if (activeCourse.schoolYear.isNotEmpty) activeCourse.schoolYear,
              ].join(' · ');

              final courseBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (termText.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            termText.toUpperCase(),
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                              color: const Color(0xFF7F1D1D),
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          'Section ${widget.state.activeSection.name}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    activeCourse.subject,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: isMobile ? 19 : 22,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.35,
                    ),
                  ),
                  if (activeCourse.schedule.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      activeCourse.schedule,
                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // shortcut: shown whenever a link is set, not only during the schedule window;
                      // parse the schedule if early joins become a problem.
                      if (activeCourse.meetingLink.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => _openUrl(activeCourse.meetingLink),
                          icon: const Icon(Icons.videocam_outlined, size: 17),
                          label: const Text('Join online class'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF9E0B0F),
                            side: const BorderSide(color: Color(0xFF9E0B0F)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            textStyle: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      if (gradesVisible)
                        ElevatedButton.icon(
                          onPressed: () {
                            widget.onNavigate('student-grade-summary');
                          },
                          icon: const Icon(Icons.table_chart_outlined, size: 17),
                          label: const Text('View Detailed Grade Summary'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF9E0B0F),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            textStyle: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                    ],
                  ),
                ],
              );

              final isPassed = equivRecord.remarks.toUpperCase() == 'PASSED';
              final standingBlock = Container(
                width: isMobile ? double.infinity : 330,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: !gradesVisible
                    ? Column(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: const Icon(Icons.visibility_off_outlined,
                                color: Color(0xFF475569), size: 19),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Grades not yet released by professor',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your instructor has temporarily hidden grade standings for this subject.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: const Color(0xFF475569),
                              height: 1.4,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'MY SEMESTER STANDING',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isPassed
                                      ? const Color(0xFFECFDF5)
                                      : const Color(0xFFFFF1F2),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  equivRecord.remarks,
                                  style: GoogleFonts.inter(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: isPassed
                                        ? const Color(0xFF065F46)
                                        : const Color(0xFF9F1239),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${grandFinalPercent.toStringAsFixed(1)}%',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: isMobile ? 28 : 32,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'EQUIV. GRADE',
                                    style: GoogleFonts.inter(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                  Text(
                                    equivRecord.numeric.toStringAsFixed(2),
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF9E0B0F),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.only(top: 10),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Midterm (MTG)',
                                        style: GoogleFonts.inter(
                                            fontSize: 11, color: const Color(0xFF475569)),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${midtermPercent.toStringAsFixed(1)}%',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Final (FTG)',
                                        style: GoogleFonts.inter(
                                            fontSize: 11, color: const Color(0xFF475569)),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${finalPercent.toStringAsFixed(1)}%',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              );

              if (isMobile) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    courseBlock,
                    const SizedBox(height: 16),
                    standingBlock,
                  ],
                );
              }

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: courseBlock),
                  const SizedBox(width: 24),
                  standingBlock,
                ],
              );
            }),
          ),
          const SizedBox(height: 24),

          // Core details layout
          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 950;
              final classUpdates = _buildClassUpdatesPanel();
              final pendingDeadlines = _buildPendingDeadlinesCard();

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: classUpdates,
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 1,
                      child: Column(
                        children: [
                          pendingDeadlines,
                        ],
                      ),
                    ),
                  ],
                );
              } else {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    classUpdates,
                    const SizedBox(height: 24),
                    pendingDeadlines,
                  ],
                );
              }
            },
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildClassUpdatesPanel() {
    final anns = List<Announcement>.from(widget.state.announcements)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final lessons = widget.state.lessons.reversed.toList();

    final totalUpdates = anns.length + lessons.length;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: _isNarrow ? 16 : 24,
              vertical: 16,
            ),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.campaign_outlined, size: 20, color: Color(0xFF9E0B0F)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Announcements & Lecture Updates',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$totalUpdates update${totalUpdates == 1 ? '' : 's'}',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (anns.isEmpty && lessons.isEmpty)
            Padding(
              padding: EdgeInsets.all(_isNarrow ? 16.0 : 24.0),
              child: Text(
                'No announcements or lessons posted yet.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < anns.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  _buildAnnouncementRow(
                    anns[i].title.isNotEmpty ? anns[i].title : anns[i].category,
                    formatRawDateTime(anns[i].createdAt),
                    anns[i].content,
                  ),
                ],
                for (var i = 0; i < lessons.length; i++) ...[
                  if (anns.isNotEmpty || i > 0) const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  InkWell(
                    onTap: () => widget.onNavigate('lessons'),
                    child: _buildAnnouncementRow(
                      'Lesson Posted: ${lessons[i].title}',
                      lessons[i].duration,
                      lessons[i].description.isNotEmpty
                          ? lessons[i].description
                          : 'Tap to open this lesson and its materials.',
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  void _showJoinSubjectDialog(BuildContext context) {
    final codeCtrl = TextEditingController();
    bool busy = false;
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(
            'Enroll in a Subject',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.state.currentStudent == null && widget.state.activeStudent != null) ...[
                  Text(
                    'Enrolling: ${widget.state.activeStudent!.name} (${widget.state.activeStudent!.studentId})',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF9E0B0F),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  'Enter the 5-digit Subject Sched ID provided by your professor.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: GoogleFonts.jetBrainsMono(fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Subject Sched ID',
                    hintText: 'e.g. 40192',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDialogState(() => busy = true);
                      final err = await widget.state.joinSectionByCode(codeCtrl.text);
                      if (!dialogContext.mounted) return;
                      if (err != null) {
                        setDialogState(() => busy = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err), backgroundColor: Colors.red),
                        );
                      } else {
                        Navigator.pop(dialogContext);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Joined ${widget.state.activeCourse.subject}!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9E0B0F),
                foregroundColor: Colors.white,
              ),
              child: Text(busy ? 'Joining...' : 'Enroll Now'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnnouncementRow(String author, String time, String content) {
    return Padding(
      padding: EdgeInsets.all(_isNarrow ? 16.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  author,
                  style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                time,
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinkifiedText(
            text: content,
            onOpenUrl: _openUrl,
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _taskActionButton(String label, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF9E0B0F),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 12,
                color: Color(0xFF9E0B0F),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Offers the installed app on Android. Chrome decides when a site may be
  /// installed, so the button falls back to pointing at the ⋮ menu.
  Widget _buildInstallCard() {
    if (defaultTargetPlatform != TargetPlatform.android ||
        PushService.isInstalled) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.install_mobile_outlined,
              size: 18, color: Color(0xFF0F172A)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Install CCS LMS on your phone for one-tap access.',
              style: GoogleFonts.inter(
                  fontSize: 12.5, color: const Color(0xFF334155)),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: () async {
              final opened = await PushService.promptInstall();
              if (!mounted || opened) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content:
                    Text('Open Chrome\'s ⋮ menu and choose "Install app".'),
              ));
            },
            child: const Text('Install'),
          ),
        ],
      ),
    );
  }

  /// Offers notifications on Student Home. Hidden once this browser is
  /// subscribed, and replaced by an install hint on an iPhone browser tab
  /// (iOS only exposes PushManager to Home Screen apps).
  Widget _buildPushCard() {
    if (_pushOn) return const SizedBox.shrink();
    final supported = PushService.isSupported;
    final needsInstall = !supported &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        !PushService.isInstalled;
    if (!supported && !needsInstall) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active_outlined,
              size: 18, color: Color(0xFF9E0B0F)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              needsInstall
                  ? 'On iPhone, tap Share → Add to Home Screen, then open CCS LMS from that icon to turn on notifications.'
                  : 'Get a notification when a teacher posts a new activity, lesson or announcement.',
              style: GoogleFonts.inter(
                  fontSize: 12.5, color: const Color(0xFF9E0B0F)),
            ),
          ),
          if (!needsInstall) ...[
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _pushBusy ? null : _enablePush,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9E0B0F),
                foregroundColor: Colors.white,
              ),
              child: Text(_pushBusy ? 'Enabling…' : 'Enable'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _enablePush() async {
    setState(() => _pushBusy = true);
    final ok = await PushService.enable();
    if (!mounted) return;
    setState(() {
      _pushBusy = false;
      _pushOn = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Notifications are on for this device.'
          : 'Notifications were not enabled — the browser blocked the prompt or you declined.'),
      backgroundColor: ok ? const Color(0xFF059669) : Colors.red,
    ));
  }

  Widget _buildPendingDeadlinesCard() {
    final String activeStudentId = widget.state.activeStudentId;
    // Visibility follows section membership. LEC/LAB enrollment only splits the
    // grade sheets, so a student who joined with one invite code still sees
    // every activity posted to the section.
    final activeActivities = widget.state.activities
        .where((a) => a.isLive && a.sectionId == widget.state.activeSectionId && !a.id.startsWith('att_'))
        .toList();

    return Container(
      padding: EdgeInsets.all(_isNarrow ? 16 : 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.task_alt_rounded, size: 19, color: Color(0xFF9E0B0F)),
                  const SizedBox(width: 8),
                  Text(
                    'Tasks & Deadlines',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${activeActivities.length} task${activeActivities.length == 1 ? '' : 's'}',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF7F1D1D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (activeActivities.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: Text(
                'No pending tasks or activities listed.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activeActivities.length,
              separatorBuilder: (context, index) => const Divider(height: 20),
              itemBuilder: (context, index) {
                final activity = activeActivities[index];
                
                // Find student's grade record for this activity
                final recordIdx = widget.state.scores.indexWhere(
                    (s) => s.studentId == activeStudentId && s.activityId == activity.id);
                final GradeRecord? record = recordIdx != -1 ? widget.state.scores[recordIdx] : null;

                final bool isQuiz = activity.questions.isNotEmpty;

                // Parse due date to check if it's in the past
                DateTime? parsedDueDate;
                try {
                  parsedDueDate = DateTime.parse(activity.date);
                } catch (e) {
                  try {
                    parsedDueDate = DateTime.parse('${activity.date}T23:59:59');
                  } catch (_) {}
                }

                final DateTime? availableFrom = activity.availableFrom != null ? DateTime.tryParse(activity.availableFrom!) : null;
                final DateTime? until = activity.until != null ? DateTime.tryParse(activity.until!) : null;

                final bool isNotYetAvailable = availableFrom != null && DateTime.now().isBefore(availableFrom);
                final bool isPastUntil = until != null && DateTime.now().isAfter(until);

                final bool isPastDeadline = parsedDueDate != null && DateTime.now().isAfter(parsedDueDate);
                
                // Submission check using category average logic consistency
                final bool hasSubmitted = record != null && (record.answers.isNotEmpty || record.rawScore > 0.0 || record.remarks.isNotEmpty);

                String statusText = '';
                Color statusColor = Colors.grey;
                Widget? actionWidget;

                if (isQuiz) {
                  if (hasSubmitted) {
                    // Check if there are essays that are not graded yet
                    final bool hasPendingEssays = record.answers.any((ans) {
                      final qIdx = activity.questions.indexWhere((q) => q.id == ans.questionId);
                      if (qIdx != -1) {
                        return activity.questions[qIdx].type == 'essay' && !ans.isGraded;
                      }
                      return false;
                    });

                    // Keys are only released once `until` passes, so the button
                    // appears exactly when there is something to review.
                    final canReview = isPastUntil &&
                        activity.questions
                            .any((q) => q.correctAnswer.trim().isNotEmpty || q.explanation.trim().isNotEmpty);
                    if (canReview) {
                      actionWidget = _taskActionButton(
                          'Review', () => _showQuizReview(activity, record));
                    }

                    if (hasPendingEssays) {
                      statusText = 'Submitted - Pending Review';
                      statusColor = const Color(0xFFD97706); // Orange
                    } else {
                      statusText = 'Graded: ${record.rawScore.toStringAsFixed(1)}/${activity.hps.toStringAsFixed(1)}';
                      statusColor = const Color(0xFF059669);
                    }
                  } else {
                    if (isNotYetAvailable) {
                      statusText = 'Locked';
                      statusColor = const Color(0xFF64748B); // Slate
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock_outline, color: Color(0xFF64748B), size: 18),
                      );
                    } else if (isPastUntil) {
                      statusText = 'Missed - Closed';
                      statusColor = const Color(0xFFEF4444); // Red
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock, color: Color(0xFFEF4444), size: 18),
                      );
                    } else if (isPastDeadline) {
                      statusText = 'Missed - Automatic Zero (0.0)';
                      statusColor = const Color(0xFFEF4444); // Red
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock_clock, color: Colors.red, size: 18),
                      );
                    } else {
                      statusText = 'Interactive Quiz - Take Now!';
                      statusColor = const Color(0xFF9E0B0F); // Crimson
                      actionWidget = _taskActionButton('Start', () => _confirmStartQuiz(activity));
                    }
                  }
                } else {
                  // Non-quiz item
                  final attachments = record == null
                      ? const <String>[]
                      : record.answers
                          .where((a) => a.questionId == kAttachmentQuestionId)
                          .map((a) => a.answerText)
                          .toList();
                  final markerTurnedIn =
                      record?.answers.any((a) => a.questionId == kTurnInMarkerId) ?? false;
                  if (attachments.isNotEmpty || markerTurnedIn) {
                    statusText = (record?.rawScore ?? 0) > 0
                        ? 'Graded: ${record!.rawScore.toStringAsFixed(1)}/${activity.hps.toStringAsFixed(1)}'
                        : 'Turned in';
                    statusColor = const Color(0xFF059669);
                    actionWidget =
                        _taskActionButton('View work', () => _showAssignmentWork(activity));
                  } else if (hasSubmitted) {
                    statusText = 'Graded: ${record.rawScore.toStringAsFixed(1)}/${activity.hps.toStringAsFixed(1)}';
                    statusColor = const Color(0xFF059669);
                  } else {
                    if (isNotYetAvailable) {
                      statusText = 'Locked';
                      statusColor = const Color(0xFF64748B);
                      actionWidget =
                          _taskActionButton('View', () => _showAssignmentWork(activity));
                    } else if (isPastUntil) {
                      statusText = 'Missed - Closed';
                      statusColor = const Color(0xFFEF4444);
                    } else if (isPastDeadline) {
                      statusText = 'Missed - Automatic Zero (0.0)';
                      statusColor = const Color(0xFFEF4444); // Red
                    } else if (!activity.allowOnlineSubmission) {
                      statusText = 'Pending Submission';
                      statusColor = const Color(0xFF4F46E5); // Indigo
                    } else {
                      statusText = 'Not turned in';
                      statusColor = const Color(0xFF4F46E5); // Indigo
                      actionWidget = _taskActionButton(
                          'Turn in work', () => _showAssignmentWork(activity));
                    }
                  }
                }

                return InkWell(
                  onTap: isQuiz ? null : () => _showAssignmentWork(activity),
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                activity.title,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              if (widget.state.activeCourse.schedule.contains('LAB:'))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: activity.isLabActivity
                                        ? const Color(0xFFE0E7FF)
                                        : const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    activity.isLabActivity ? 'LAB' : 'LEC',
                                    style: GoogleFonts.inter(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: activity.isLabActivity
                                          ? const Color(0xFF3730A3)
                                          : const Color(0xFF9E0B0F),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                statusText,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor,
                                ),
                              ),
                              if (parsedDueDate != null)
                                Text(
                                  '• Due: ${formatDateTime(parsedDueDate)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              if (availableFrom != null && isNotYetAvailable)
                                Text(
                                  '• Opens: ${formatDateTime(availableFrom)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFFE11D48), // Highlighted lock time
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else if (availableFrom != null)
                                Text(
                                  '• Opened: ${formatDateTime(availableFrom)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              if (until != null && isPastUntil)
                                Text(
                                  '• Closed: ${formatDateTime(until)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFFEF4444),
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else if (until != null)
                                Text(
                                  '• Closes: ${formatDateTime(until)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                            ],
                          ),
                          if (_linkedLessonFor(activity) != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.menu_book_outlined, size: 12, color: Color(0xFF9E0B0F)),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Lesson: ${_linkedLessonFor(activity)!.title}',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF9E0B0F),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (actionWidget != null) actionWidget,
                  ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Lesson? _linkedLessonFor(Activity activity) {
    for (final l in widget.state.lessons) {
      if (l.linkedActivityIds.contains(activity.id)) return l;
    }
    return null;
  }

  String _attachmentLabel(String value) {
    final name = value.split('/').last;
    try {
      return Uri.decodeComponent(name);
    } catch (_) {
      return name;
    }
  }

  Future<void> _openUrl(String raw) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.tryParse(raw.trim());
    var opened = false;
    try {
      opened = uri != null &&
          uri.hasScheme &&
          await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open: $raw')));
    }
  }

  // Classroom-style assignment page: instructions left, "Your work" panel right.
  void _showAssignmentWork(Activity activity) {
    final studentId = widget.state.activeStudentId;
    if (studentId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enroll in this section first to turn in work.')),
      );
      return;
    }
    final recordIdx = widget.state.scores
        .indexWhere((s) => s.studentId == studentId && s.activityId == activity.id);
    final record = recordIdx == -1 ? null : widget.state.scores[recordIdx];
    final draft = <String>[
      for (final a in record?.answers ?? const <QuizSubmissionAnswer>[])
        if (a.questionId == kAttachmentQuestionId) a.answerText,
    ];
    var turnedIn = draft.isNotEmpty ||
        (record?.answers.any((a) => a.questionId == kTurnInMarkerId) ?? false);
    final comments = (record?.answers ?? const <QuizSubmissionAnswer>[])
        .where((a) => a.questionId == kCommentQuestionId)
        .toList();
    var uploading = false;
    var showLinkField = false;
    final linkController = TextEditingController();

    final untilDt = activity.until != null ? DateTime.tryParse(activity.until!) : null;
    DateTime? dueDt;
    if (activity.date.isNotEmpty) {
      dueDt = DateTime.tryParse(
          activity.date.contains('T') ? activity.date : '${activity.date}T23:59:59');
    }
    final now = DateTime.now();
    // Due date only flags "late"; the optional `until` close date is the hard cutoff.
    final pastDue = untilDt != null && now.isAfter(untilDt);
    final isLateWindow = !pastDue && dueDt != null && now.isAfter(dueDt);
    final replyController = TextEditingController();
    final openDt =
        activity.availableFrom != null ? DateTime.tryParse(activity.availableFrom!) : null;
    final notYetOpen = openDt != null && now.isBefore(openDt);
    final dueLabel =
        dueDt != null ? formatDateTime(dueDt) : (untilDt != null ? formatDateTime(untilDt) : '');

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        void toast(String message) =>
            ScaffoldMessenger.of(dialogCtx).showSnackBar(SnackBar(content: Text(message)));

        return StatefulBuilder(
          builder: (ctx, setDlg) {
            Future<void> addFile() async {
              final picked = await FilePicker.pickFiles(withData: true);
              if (picked == null || picked.files.isEmpty) return;
              final file = picked.files.first;
              if (file.bytes == null) return;
              if (file.bytes!.lengthInBytes > SupabaseService.maxAttachmentBytes) {
                toast('File is too large. Maximum size is 10 MB.');
                return;
              }
              setDlg(() => uploading = true);
              final path =
                  'submissions/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
              final url = await SupabaseService.instance.uploadLessonAttachment(path, file.bytes!);
              setDlg(() => uploading = false);
              if (url == null) {
                toast('Failed to upload file.');
                return;
              }
              setDlg(() => draft.add(url));
            }

            void addLink() {
              var value = linkController.text.trim();
              if (value.isEmpty) return;
              if (!value.startsWith('http://') && !value.startsWith('https://')) {
                value = 'https://$value';
              }
              final uri = Uri.tryParse(value);
              if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
                toast('Enter a valid link.');
                return;
              }
              setDlg(() {
                draft.add(value);
                linkController.clear();
                showLinkField = false;
              });
            }

            Widget attachmentTile(String item) {
              final isLink = item.startsWith('http');
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Icon(isLink ? Icons.link : Icons.attach_file,
                        size: 16, color: const Color(0xFF9E0B0F)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () => _openUrl(item),
                        child: Text(
                          _attachmentLabel(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF9E0B0F),
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                    if (!turnedIn)
                      IconButton(
                        icon: const Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => setDlg(() => draft.remove(item)),
                        tooltip: 'Remove',
                      ),
                  ],
                ),
              );
            }

            final outlineStyle = OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF9E0B0F),
              side: const BorderSide(color: Color(0xFF9E0B0F)),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            );

            final workPanel = Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF3F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Your work',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 16, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                      ),
                      const Spacer(),
                      Text(
                        !turnedIn
                            ? (isLateWindow ? 'Missing' : 'Not turned in')
                            : (widget.state.isWorkTurnedInLate(
                                    widget.state.scores.where((s) =>
                                            s.studentId == studentId &&
                                            s.activityId == activity.id)
                                        .firstOrNull,
                                    activity)
                                ? 'Turned in late'
                                : 'Turned in'),
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: turnedIn
                              ? const Color(0xFF15803D)
                              : (isLateWindow ? const Color(0xFFDC2626) : const Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (activity.linkOnlySubmission)
                    Text(
                      'Turn in after completing the linked form.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                    )
                  else if (draft.isEmpty)
                    Text(
                      activity.linksOnlySubmission
                          ? 'Paste a link, then turn it in.'
                          : 'Attach files or links, then turn them in.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                    )
                  else
                    for (final item in draft) attachmentTile(item),
                  const Divider(height: 20),
                  Text('Private comments',
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF475569))),
                  const SizedBox(height: 6),
                  for (final c in comments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                              c.authorRole == 'student'
                                  ? Icons.person_outline
                                  : Icons.mode_comment_outlined,
                              size: 14,
                              color: c.authorRole == 'student'
                                  ? const Color(0xFF475569)
                                  : const Color(0xFFB45309)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${c.authorRole == 'student' ? 'You' : 'Teacher'}: ${c.answerText}',
                              style: GoogleFonts.inter(
                                  fontSize: 12.5, color: const Color(0xFF334155)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  TextField(
                    controller: replyController,
                    decoration: InputDecoration(
                      hintText: 'Add a private comment…',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Send',
                        icon: const Icon(Icons.send, size: 18),
                        onPressed: () {
                          final text = replyController.text.trim();
                          if (text.isEmpty) return;
                          widget.state.addSubmissionComment(studentId, activity.id, text,
                              authorRoleOverride: 'student');
                          setDlg(() {
                            comments.add(QuizSubmissionAnswer(
                              questionId: kCommentQuestionId,
                              answerText: text,
                              authorRole: 'student',
                            ));
                            replyController.clear();
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!turnedIn) ...[
                    if (!activity.linkOnlySubmission) ...[
                      const SizedBox(height: 4),
                      if (!activity.linksOnlySubmission) ...[
                        OutlinedButton.icon(
                          onPressed: (uploading || pastDue || notYetOpen) ? null : addFile,
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: Text(uploading ? 'Uploading…' : 'Add file'),
                          style: outlineStyle,
                        ),
                        const SizedBox(height: 8),
                      ],
                      OutlinedButton.icon(
                        onPressed: (pastDue || notYetOpen)
                            ? null
                            : () => setDlg(() => showLinkField = !showLinkField),
                        icon: const Icon(Icons.link, size: 18),
                        label: const Text('Add link'),
                        style: outlineStyle,
                      ),
                      if (showLinkField) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: linkController,
                          decoration: const InputDecoration(
                              hintText: 'Paste link (https://…)', isDense: true, border: OutlineInputBorder()),
                          onSubmitted: (_) => addLink(),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                                onPressed: () => setDlg(() => showLinkField = false),
                                child: const Text('Cancel')),
                            const SizedBox(width: 8),
                            ElevatedButton(onPressed: addLink, child: const Text('Add')),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: (uploading ||
                              pastDue ||
                              notYetOpen ||
                              (!activity.linkOnlySubmission && draft.isEmpty))
                          ? null
                          : () {
                              widget.state.submitWork(studentId, activity.id, draft);
                              setDlg(() => turnedIn = true);
                              toast('Work turned in.');
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF9E0B0F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: const Text('Turn in'),
                    ),
                  ] else ...[
                    const SizedBox(height: 4),
                    OutlinedButton(
                      onPressed: pastDue
                          ? null
                          : () {
                              widget.state.unsubmitWork(studentId, activity.id);
                              setDlg(() => turnedIn = false);
                            },
                      style: outlineStyle,
                      child: const Text('Unsubmit'),
                    ),
                  ],
                  if (isLateWindow && !turnedIn) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Past due — work turned in now will be marked late.',
                      style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFFDC2626)),
                    ),
                  ],
                  if (notYetOpen && !pastDue) ...[
                    const SizedBox(height: 10),
                    Text(
                      'This assignment opens ${formatDateTime(openDt)}',
                      style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF64748B)),
                    ),
                  ],
                  if (pastDue) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Submissions are closed for this activity',
                      style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF64748B)),
                    ),
                  ],
                ],
              ),
            );

            final instructions = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                          color: Color(0xFFFFE8D6), shape: BoxShape.circle),
                      child: const Icon(Icons.assignment_outlined,
                          size: 20, color: Color(0xFF9A3412)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        activity.title,
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 22, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                      ),
                    ),
                    IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(dialogCtx).pop()),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${activity.hps.toInt()} points${dueLabel.isEmpty ? '' : ' | Due $dueLabel'}',
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF334155)),
                ),
                const Divider(height: 28),
                // shortcut: only a URL on its own line is clickable; add a URL matcher if inline links show up.
                for (final line in (activity.instructions.trim().isEmpty
                        ? 'No instructions provided.'
                        : activity.instructions.trim())
                    .split('\n'))
                  line.trim().startsWith('http')
                      ? InkWell(
                          onTap: () => _openUrl(line.trim()),
                          child: Text(
                            line.trim(),
                            style: GoogleFonts.inter(
                                fontSize: 14,
                                color: const Color(0xFF9E0B0F),
                                height: 1.6,
                                decoration: TextDecoration.underline),
                          ),
                        )
                      : Text(
                          line,
                          style: GoogleFonts.inter(
                              fontSize: 14, color: const Color(0xFF1E293B), height: 1.6),
                        ),
              ],
            );

            return Dialog(
              insetPadding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 980, maxHeight: MediaQuery.sizeOf(ctx).height * 0.92),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (c, constraints) {
                      final body = constraints.maxWidth > 760
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: instructions),
                                const SizedBox(width: 20),
                                SizedBox(width: 320, child: workPanel),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                instructions,
                                const SizedBox(height: 20),
                                workPanel,
                              ],
                            );
                      return SingleChildScrollView(child: body);
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      linkController.dispose();
      replyController.dispose();
    });
  }

  /// Post-deadline review: once `until` passes the RPC releases each question's
  /// correctAnswer/explanation, so the student can see what they got wrong.
  void _showQuizReview(Activity activity, GradeRecord record) {
    String answerFor(String questionId) => record.answers
        .where((a) => a.questionId == questionId)
        .map((a) => a.answerText)
        .firstOrNull ??
        '';
    double scoreFor(String questionId) => record.answers
        .where((a) => a.questionId == questionId)
        .map((a) => a.score)
        .firstOrNull ??
        0;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quiz Review — ${activity.title}',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 16)),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Score ${record.rawScore.toStringAsFixed(1)} / ${activity.hps.toStringAsFixed(1)}',
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF9E0B0F)),
                ),
                const Divider(height: 20),
                for (var i = 0; i < activity.questions.length; i++) ...[
                  if (i > 0) const Divider(height: 20),
                  Text(
                    '${i + 1}. ${activity.questions[i].questionText}',
                    style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your answer: ${answerFor(activity.questions[i].id).isEmpty ? '—' : answerFor(activity.questions[i].id)}',
                    style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                  ),
                  if (activity.questions[i].correctAnswer.trim().isNotEmpty)
                    Text(
                      'Correct answer: ${activity.questions[i].correctAnswer}',
                      style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF065F46)),
                    ),
                  if (activity.questions[i].explanation.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        activity.questions[i].explanation,
                        style: GoogleFonts.inter(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: const Color(0xFF64748B)),
                      ),
                    ),
                  Text(
                    '${scoreFor(activity.questions[i].id).toStringAsFixed(1)} / ${activity.questions[i].points.toStringAsFixed(1)} pts',
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 11, color: const Color(0xFF94A3B8)),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _confirmStartQuiz(Activity activity) async {
    final linkedLesson = _linkedLessonFor(activity);
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.info_outline, color: Color(0xFF9E0B0F), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Before You Start',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                activity.title,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              if (linkedLesson != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.menu_book_outlined, size: 14, color: Color(0xFF9E0B0F)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Aligned to Lesson: ${linkedLesson.title}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF9E0B0F),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${activity.questions.length} question${activity.questions.length == 1 ? '' : 's'}'),
                  ),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${activity.hps.toInt()} pts total'),
                  ),
                  if (activity.until != null && activity.until!.isNotEmpty)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('Due: ${activity.until}'),
                    ),
                ],
              ),
              if (activity.instructions.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    activity.instructions.trim(),
                    style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF334155)),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                '• Make sure you have a stable connection before starting.\n'
                '• Answer all questions — you cannot change answers after submitting.\n'
                '• Stay on this page until you submit your quiz.',
                style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569), height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not Yet'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('Start Quiz'),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      _startQuizWizard(activity);
    }
  }

  void _startQuizWizard(Activity activity) {
    final studentId = widget.state.activeStudentId;
    final draftKey = 'quiz_draft:$studentId:${activity.id}';

    // Deterministic per-student shuffle so a reload shows the same order.
    var questions = List<QuizQuestion>.from(activity.questions);
    if (activity.shuffleQuestions) {
      final seed = '$studentId|${activity.id}'.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff);
      final rng = Random(seed);
      questions.shuffle(rng);
      questions = [
        for (final q in questions)
          (q.type == 'multiple_choice' || q.type == 'multiple_select')
              ? q.copyWith(options: List.of(q.options)..shuffle(rng))
              : q,
      ];
    }

    // Map to hold student responses. Key: question.id, Value: student's response string
    final Map<String, String> responses = {for (final q in questions) q.id: ''};
    var startedAt = DateTime.now();
    final rawDraft = ExportService.readLocalValue(draftKey);
    if (rawDraft != null && rawDraft.isNotEmpty) {
      try {
        final d = jsonDecode(rawDraft) as Map<String, dynamic>;
        startedAt = DateTime.tryParse(d['startedAt'] as String? ?? '') ?? startedAt;
        (d['responses'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
          if (responses.containsKey(k)) responses[k] = v.toString();
        });
      } catch (_) {}
    }

    DateTime? deadline;
    if (activity.timeLimitMinutes != null && activity.timeLimitMinutes! > 0) {
      deadline = startedAt.add(Duration(minutes: activity.timeLimitMinutes!));
    }
    final untilDt = activity.until != null ? DateTime.tryParse(activity.until!) : null;
    if (untilDt != null && (deadline == null || untilDt.isBefore(deadline))) {
      deadline = untilDt;
    }

    int currentQuestionIndex = 0;
    String validationMessage = '';
    Future<void> Function()? submitNow;
    void Function()? refreshWizard;
    var submitting = false;

    // Ticks every second: auto-saves the draft locally and auto-submits at the deadline.
    final ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      ExportService.writeLocalValue(
        draftKey,
        jsonEncode({'startedAt': startedAt.toIso8601String(), 'responses': responses}),
      );
      if (deadline != null && !DateTime.now().isBefore(deadline)) {
        submitNow?.call();
      } else {
        refreshWizard?.call();
      }
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (wizardCtx, setWizardState) {
            refreshWizard = () {
              if (wizardCtx.mounted) setWizardState(() {});
            };
            final totalQuestions = questions.length;
            final currentQuestion = questions[currentQuestionIndex];
            final progress = (currentQuestionIndex + 1) / totalQuestions;
            final remaining = deadline?.difference(DateTime.now());
            final timerLabel = remaining == null
                ? 'Interactive Quiz Session'
                : 'Time left ${remaining.isNegative ? '0:00' : '${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}'}';

            Widget buildQuestionInput() {
              switch (currentQuestion.type) {
                case 'multiple_choice':
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: currentQuestion.options.map((option) {
                      final bool isSelected = responses[currentQuestion.id] == option;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: InkWell(
                          onTap: () {
                            setWizardState(() {
                              responses[currentQuestion.id] = option;
                              validationMessage = '';
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFFFEF2F2) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF9E0B0F) : const Color(0xFF94A3B8),
                                      width: 2,
                                    ),
                                    color: isSelected ? const Color(0xFF9E0B0F) : Colors.transparent,
                                  ),
                                  child: isSelected
                                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                                      : null,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    option,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                      color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                case 'true_false':
                  return Row(
                    children: ['True', 'False'].map((option) {
                      final bool isSelected = responses[currentQuestion.id] == option;
                      final bool isTrueOption = option == 'True';
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          child: InkWell(
                            onTap: () {
                              setWizardState(() {
                                responses[currentQuestion.id] = option;
                                validationMessage = '';
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              decoration: BoxDecoration(
                                color: isSelected 
                                    ? (isTrueOption ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)) 
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected 
                                      ? (isTrueOption ? const Color(0xFF059669) : const Color(0xFFEF4444)) 
                                      : const Color(0xFFE2E8F0),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    isTrueOption ? Icons.check_circle_outline : Icons.cancel_outlined,
                                    size: 32,
                                    color: isSelected 
                                        ? (isTrueOption ? const Color(0xFF059669) : const Color(0xFFEF4444)) 
                                        : const Color(0xFF94A3B8),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    option,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected 
                                          ? (isTrueOption ? const Color(0xFF065F46) : const Color(0xFF991B1B)) 
                                          : const Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                case 'identification':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    decoration: InputDecoration(
                      hintText: 'Type your exact answer here...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF9E0B0F), width: 2),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14),
                  );
                case 'multiple_select':
                  final selectedSet = (responses[currentQuestion.id] ?? '')
                      .split('||')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toSet();
                  return Column(
                    children: currentQuestion.options.map((opt) {
                      final isChecked = selectedSet.contains(opt);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isChecked ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isChecked ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: CheckboxListTile(
                          value: isChecked,
                          activeColor: const Color(0xFF9E0B0F),
                          title: Text(opt, style: GoogleFonts.inter(fontSize: 13.5)),
                          onChanged: (v) {
                            setWizardState(() {
                              if (v == true) {
                                selectedSet.add(opt);
                              } else {
                                selectedSet.remove(opt);
                              }
                              responses[currentQuestion.id] = selectedSet.join('||');
                              validationMessage = '';
                            });
                          },
                        ),
                      );
                    }).toList(),
                  );
                case 'fill_blank':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    decoration: InputDecoration(
                      hintText: 'Fill in the missing word or phrase...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14),
                  );
                case 'matching':
                  final parsedPairs = currentQuestion.options
                      .where((o) => o.contains('=>'))
                      .map((o) {
                        final sep = o.indexOf('=>');
                        return (
                          left: o.substring(0, sep).trim(),
                          right: o.substring(sep + 2).trim(),
                        );
                      })
                      .toList();
                  final rightChoices = parsedPairs.map((p) => p.right).toSet().toList()..sort();
                  final currentMap = <String, String>{};
                  for (final entry in (responses[currentQuestion.id] ?? '').split('||')) {
                    final sep = entry.indexOf('=>');
                    if (sep != -1) {
                      currentMap[entry.substring(0, sep).trim()] = entry.substring(sep + 2).trim();
                    }
                  }
                  return Column(
                    children: parsedPairs.map((pair) {
                      final picked = currentMap[pair.left];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                pair.left,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: rightChoices.contains(picked) ? picked : null,
                                hint: Text('Select match', style: GoogleFonts.inter(fontSize: 12)),
                                items: rightChoices
                                    .map((r) => DropdownMenuItem(
                                          value: r,
                                          child: Text(r, style: GoogleFonts.inter(fontSize: 12.5)),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  setWizardState(() {
                                    currentMap[pair.left] = val;
                                    responses[currentQuestion.id] = currentMap.entries
                                        .map((e) => '${e.key} => ${e.value}')
                                        .join('||');
                                    validationMessage = '';
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                case 'enumeration':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText:
                          'List ${currentQuestion.options.length} item(s), one per line or separated by commas...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14, height: 1.4),
                  );
                case 'file_upload':
                  final uploadedUrl = responses[currentQuestion.id] ?? '';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await FilePicker.pickFiles(withData: true);
                          if (picked == null || picked.files.isEmpty) return;
                          final file = picked.files.first;
                          if (file.bytes == null) return;
                          if (file.bytes!.lengthInBytes > SupabaseService.maxAttachmentBytes) {
                            setWizardState(() => validationMessage =
                                'File is too large. Maximum size is 10 MB.');
                            return;
                          }
                          final path =
                              'submissions/${DateTime.now().millisecondsSinceEpoch}_${file.name}';
                          final url = await SupabaseService.instance
                              .uploadLessonAttachment(path, file.bytes!);
                          setWizardState(() {
                            responses[currentQuestion.id] = url ?? file.name;
                            validationMessage = '';
                          });
                        },
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: Text(uploadedUrl.isEmpty ? 'Upload File / Photo' : 'Replace File'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF9E0B0F),
                          side: const BorderSide(color: Color(0xFF9E0B0F)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        ),
                      ),
                      if (uploadedUrl.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Attached: $uploadedUrl',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: const Color(0xFF047857),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  );
                case 'essay':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    maxLines: 8,
                    decoration: InputDecoration(
                      hintText: 'Write your comprehensive essay response here...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF9E0B0F), width: 2),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14, height: 1.5),
                  );
                default:
                  return const SizedBox.shrink();
              }
            }

            void handleNext() {
              final answer = responses[currentQuestion.id]?.trim() ?? '';
              if (answer.isEmpty) {
                setWizardState(() {
                  validationMessage = 'Please provide an answer to proceed.';
                });
                return;
              }

              if (currentQuestionIndex < totalQuestions - 1) {
                setWizardState(() {
                  currentQuestionIndex++;
                  validationMessage = '';
                });
              } else {
                // Submit Quiz!
                // Validate if any questions are unanswered
                final List<String> unanswered = [];
                for (int i = 0; i < totalQuestions; i++) {
                  final q = questions[i];
                  if ((responses[q.id]?.trim() ?? '').isEmpty) {
                    unanswered.add('Question ${i + 1}');
                  }
                }

                if (unanswered.isNotEmpty) {
                  setWizardState(() {
                    validationMessage = 'You have unanswered questions: ${unanswered.join(", ")}';
                  });
                  return;
                }

                submitNow?.call();
              }
            }

            submitNow = () async {
                if (submitting) return;
                submitting = true;
                final GradeRecord rec;
                try {
                  rec = await widget.state.submitStudentQuiz(studentId, activity.id, responses);
                } catch (e) {
                  submitting = false;
                  if (wizardCtx.mounted) {
                    setWizardState(() => validationMessage =
                        'Submit failed: ${e.toString().replaceFirst('Exception: ', '')}');
                  }
                  return;
                }
                ticker.cancel();
                ExportService.removeLocalValue(draftKey);
                final calculatedScore = rec.rawScore;
                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext); // Close wizard

                // Show dynamic quiz result overview
                showDialog(
                  context: context,
                  builder: (resultCtx) {
                    final hasEssays = questions.any((q) => q.isManualGraded);
                    return AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      title: Text(
                        'Quiz Submitted Successfully!',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your answers have been stored in the Gradebook ledger and synced to Supabase.',
                            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Objective Score:',
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                                ),
                                Text(
                                  '${calculatedScore.toStringAsFixed(1)} pts',
                                  style: GoogleFonts.jetBrainsMono(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF9E0B0F)),
                                ),
                              ],
                            ),
                          ),
                          if (hasEssays) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.info_outline, size: 16, color: Color(0xFFD97706)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'This quiz contains Essay questions. Your final grade will remain "Pending Review" until your instructor manually reviews your essays.',
                                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFD97706), fontWeight: FontWeight.w500),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            // Refresh outer student view
                            this.setState(() {});
                          },
                          child: Text(
                            'Return to Workspace',
                            style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF9E0B0F)),
                          ),
                        ),
                      ],
                    );
                  },
                );
            };

            void handleBack() {
              if (currentQuestionIndex > 0) {
                setWizardState(() {
                  currentQuestionIndex--;
                  validationMessage = '';
                });
              }
            }

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 700, maxHeight: 650),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Area
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activity.title,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      timerLabel,
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: remaining == null ? FontWeight.normal : FontWeight.w700,
                                        color: remaining != null && remaining.inMinutes < 2
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, color: Color(0xFF94A3B8)),
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (confirmContext) => AlertDialog(
                                      title: const Text('Exit Quiz?'),
                                      content: const Text(
                                          'Your answers are saved on this device. Reopen the quiz to continue — the timer keeps running.'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(confirmContext),
                                          child: const Text('Resume Quiz'),
                                        ),
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(confirmContext); // close confirm dialog
                                            Navigator.pop(dialogContext);  // close quiz wizard
                                          },
                                          style: TextButton.styleFrom(foregroundColor: Colors.red),
                                          child: const Text('Exit'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Progress indicators
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    backgroundColor: const Color(0xFFE2E8F0),
                                    color: const Color(0xFF9E0B0F),
                                    minHeight: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Text(
                                'Question ${currentQuestionIndex + 1} of $totalQuestions',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Question Content Area
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Question text
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Q${currentQuestionIndex + 1}.',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF9E0B0F),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    currentQuestion.questionText,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF0F172A),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${currentQuestion.points.toInt()} pts',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            // Question options or inputs
                            buildQuestionInput(),
                            if (validationMessage.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  const Icon(Icons.error_outline, size: 16, color: Colors.red),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      validationMessage,
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: Colors.red,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Footer Area with Buttons
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                        color: Color(0xFFF8FAFC),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Back Button
                          Opacity(
                            opacity: currentQuestionIndex > 0 ? 1.0 : 0.0,
                            child: OutlinedButton(
                              onPressed: currentQuestionIndex > 0 ? handleBack : null,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: Text(
                                'Back',
                                style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                              ),
                            ),
                          ),

                          // Next / Submit Button
                          ElevatedButton(
                            onPressed: handleNext,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF9E0B0F),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text(
                              currentQuestionIndex == totalQuestions - 1 ? 'Submit Quiz' : 'Next Question',
                              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(ticker.cancel);
  }

  /// Cross-subject summary so a student carrying 6–8 CCS subjects sees every
  /// open and missing requirement without switching courses.
  Widget _buildTodoCard(String studentId) {
    final items = widget.state.studentTodoItems(studentId);
    if (items.isEmpty) return const SizedBox.shrink();
    final missing = items.where((i) => i.isMissing).length;
    final shown = items.take(6).toList();

    void open(String sectionId) {
      final sec = widget.state.sections.where((s) => s.id == sectionId);
      if (sec.isNotEmpty && sec.first.courseId != widget.state.activeCourseId) {
        widget.state.setActiveCourse(sec.first.courseId);
      }
      widget.state.setActiveSection(sectionId);
      widget.onNavigate('activities');
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 20),
      padding: EdgeInsets.all(_isNarrow ? 14 : 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Upcoming & Missing Work',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              if (missing > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('$missing missing',
                      style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF92400E))),
                ),
              Text('${items.length} open across your subjects',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in shown)
            InkWell(
              onTap: () => open(item.sectionId),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      item.isMissing ? Icons.error_outline : Icons.schedule_outlined,
                      size: 16,
                      color: item.isMissing ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.activity.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A)),
                          ),
                          Text(
                            '${item.subjectTag} · due ${formatRawDateTime(item.activity.date)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 11.5, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.isMissing ? 'Missing' : 'Open',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: item.isMissing
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF065F46),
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

  Widget _buildJoinSectionCard(BuildContext context, {bool isFirstEnroll = false}) {
    Future<void> submit() async {
      final code = _firstJoinCodeController.text.trim();
      if (code.isEmpty) return;

      final err = await widget.state.joinSectionByCode(code);
      if (!context.mounted) return;
      if (err == null) {
        _firstJoinCodeController.clear();
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Enrolled in ${widget.state.activeCourse.subject}!'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err),
            backgroundColor: Colors.red,
          ),
        );
      }
    }

    return Container(
      margin: EdgeInsets.only(top: isFirstEnroll ? 0 : 24),
      padding: EdgeInsets.all(_isNarrow ? 16 : 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFirstEnroll ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isFirstEnroll ? 'Enroll in Your First Subject' : 'Enroll in a Subject',
            style: GoogleFonts.plusJakartaSans(
              fontSize: isFirstEnroll ? 20 : 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter the 5-digit Subject Sched ID shared by your professor to join your class.',
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B), height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _firstJoinCodeController,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => submit(),
                  style: GoogleFonts.jetBrainsMono(fontSize: 13.5),
                  decoration: InputDecoration(
                    labelText: 'Subject Sched ID',
                    hintText: 'e.g. 40192',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF9E0B0F),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Enroll'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
