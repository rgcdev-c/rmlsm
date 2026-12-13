import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';

class DashboardView extends StatelessWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const DashboardView({Key? key, required this.onNavigate, required this.state}) : super(key: key);

  static const _crimson = Color(0xFF9E0B0F);
  static const _emerald = Color(0xFF059669);
  static const _crimsonSoft = Color(0xFFFEF2F2);
  static const _onCrimsonSoft = Color(0xFF7F1D1D);
  static const _successSoft = Color(0xFFECFDF5);
  static const _onSuccessSoft = Color(0xFF065F46);
  static const _warning = Color(0xFFD97706);
  static const _warningSoft = Color(0xFFFFFBEB);
  static const _onWarningSoft = Color(0xFF92400E);
  static const _bg = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _surfaceSubtle = Color(0xFFF1F5F9);
  static const _onSurface = Color(0xFF0F172A);
  static const _muted = Color(0xFF475569);
  static const _subtle = Color(0xFF627188);
  static const _border = Color(0xFFE2E8F0);

  int get _totalCourses => state.courses.length;

  int get _totalEnrolled => state.totalEnrolledStudents;

  double get _overallClassAverage {
    final activities = state.allActivities;
    final scores = state.scores;
    final students = state.allStudents;
    if (activities.isEmpty || students.isEmpty) return 0.0;

    double total = 0.0;
    int count = 0;

    for (final student in students) {
      final studentActivities = activities.where((a) => a.sectionId == student.sectionId).toList();
      if (studentActivities.isEmpty) continue;
      final studentScores = scores.where((s) => s.studentId == student.studentId).toList();
      double scored = 0.0;
      double hpsTotal = 0.0;
      for (final act in studentActivities) {
        final score = studentScores.where((s) => s.activityId == act.id).firstOrNull;
        if (score != null) {
          scored += score.rawScore;
          hpsTotal += act.hps;
        }
      }
      if (hpsTotal > 0) {
        total += (scored / hpsTotal) * 100;
        count++;
      }
    }

    return count > 0 ? total / count : 0.0;
  }

  String get _academicYear {
    if (state.courses.isNotEmpty) {
      final yr = state.courses.first.schoolYear;
      if (yr.isNotEmpty) return '$yr Academic Year';
    }
    return 'Academic Year';
  }

  String get _teacherGreeting {
    final name = state.currentTeacher.name;
    if (name.isEmpty || name == 'Loading...') return 'Welcome back, Professor!';
    final parts = name.split(' ');
    final greeting = parts.length > 1 ? parts.sublist(0, 2).join(' ') : name;
    return 'Welcome back, $greeting!';
  }

  @override
  Widget build(BuildContext context) {
    final courses = state.courses;
    final isMobile = MediaQuery.sizeOf(context).width < 640;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16.0 : 28.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Page Greeting Header
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$_teacherGreeting Here is your academic snapshot.',
                          style: GoogleFonts.inter(
                            fontSize: isMobile ? 12.5 : 14,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Teacher Command Center',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: isMobile ? 22 : 26,
                            fontWeight: FontWeight.w700,
                            color: _onSurface,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => onNavigate('courses'),
                          icon: const Icon(Icons.menu_book_outlined, size: 17),
                          label: Text(
                            'Manage Courses',
                            style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _surface,
                            foregroundColor: _onSurface,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            side: const BorderSide(color: _border),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => onNavigate('gradebook'),
                          icon: const Icon(Icons.table_chart_outlined, size: 17),
                          label: Text(
                            'Open Gradebook',
                            style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _crimson,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 2. 5 Live KPI Stat Cards
              LayoutBuilder(
                builder: (context, constraints) {
                  int cols = 5;
                  if (constraints.maxWidth < 460) {
                    cols = 1;
                  } else if (constraints.maxWidth < 820) {
                    cols = 2;
                  } else if (constraints.maxWidth < 1160) {
                    cols = 3;
                  }
                  const gap = 16.0;
                  final cardWidth = (constraints.maxWidth - (cols - 1) * gap) / cols;

                  final avg = _overallClassAverage;
                  final avgStr = avg > 0 ? '${avg.toStringAsFixed(1)}%' : '—';
                  final totalSemesters = state.courses.map((c) => c.semester).toSet().length;

                  final pending = state.pendingSubmissionCount;
                  final ungraded = state.ungradedPastDueCount;
                  final sessions = state.attendanceSessionCount;
                  final drafts = state.unpublishedActivityCount;

                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      _buildStatCard(
                        title: 'Students',
                        value: '$_totalEnrolled',
                        subtitle: _totalEnrolled > 0
                            ? '$_totalCourses course${_totalCourses == 1 ? '' : 's'} · '
                                '$totalSemesters semester${totalSemesters == 1 ? '' : 's'}'
                            : 'No students yet',
                        icon: Icons.groups_outlined,
                        iconColor: _subtle,
                        width: cardWidth,
                        onTap: () => onNavigate('courses'),
                      ),
                      _buildStatCard(
                        title: 'Pending Submissions',
                        value: '$pending',
                        subtitle: pending > 0
                            ? 'Awaiting your review'
                            : (ungraded > 0 ? '$ungraded past-due items ungraded' : 'Nothing awaiting review'),
                        icon: Icons.assignment_late_outlined,
                        iconColor: pending > 0 ? _warning : _subtle,
                        width: cardWidth,
                        onTap: () => onNavigate('submission-checking'),
                      ),
                      _buildStatCard(
                        title: 'Attendance Sessions',
                        value: '$sessions',
                        subtitle: sessions > 0 ? 'Recorded across sections' : 'No sessions recorded yet',
                        icon: Icons.fact_check_outlined,
                        iconColor: _emerald,
                        width: cardWidth,
                        onTap: () => onNavigate('attendance'),
                      ),
                      _buildStatCard(
                        title: 'Unpublished Grades',
                        value: '$drafts',
                        subtitle: drafts > 0 ? 'Draft activities pending post' : 'All activities published',
                        icon: Icons.visibility_off_outlined,
                        iconColor: _subtle,
                        width: cardWidth,
                        highlightedWarning: drafts > 0,
                        badgeLabel: drafts > 0 ? 'Action' : null,
                        onTap: () => onNavigate('activities'),
                      ),
                      _buildStatCard(
                        title: 'Class Standing Avg',
                        value: avgStr,
                        subtitle: avg > 0 ? 'Across active classes' : 'No scores yet',
                        icon: Icons.trending_up_rounded,
                        iconColor: _onSuccessSoft,
                        width: cardWidth,
                        badgeLabel: avg > 0 ? 'Active' : null,
                        badgeSuccess: true,
                        onTap: () => onNavigate('gradebook'),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),

              // 3. Two-Column Main Content (2:1 Split on Desktop)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 950;
                  final classroomPanel = _buildClassroomPanel(context, courses);
                  final quickActionsPanel = _buildQuickActionsPanel(context);

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: classroomPanel),
                        const SizedBox(width: 24),
                        Expanded(flex: 1, child: quickActionsPanel),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      classroomPanel,
                      const SizedBox(height: 24),
                      quickActionsPanel,
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),

              // 4. Recent Activity Feed
              _buildActivityFeed(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required double width,
    bool highlightedWarning = false,
    String? badgeLabel,
    bool badgeSuccess = false,
    VoidCallback? onTap,
  }) {
    final bgColor = highlightedWarning ? _warningSoft : _surface;
    final borderColor = highlightedWarning ? _warning : _border;
    final titleColor = highlightedWarning ? _onWarningSoft : _muted;
    final valueColor = highlightedWarning ? _onWarningSoft : _onSurface;
    final subColor = highlightedWarning ? _onWarningSoft : _subtle;

    final card = Container(
      width: width,
      constraints: const BoxConstraints(minHeight: 128),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: titleColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (badgeLabel != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeSuccess ? _successSoft : _surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeLabel,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: badgeSuccess ? _onSuccessSoft : _onWarningSoft,
                    ),
                  ),
                )
              else
                Icon(icon, color: iconColor, size: 18),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: valueColor,
                  letterSpacing: -0.7,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: subColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: card,
      ),
    );
  }

  Widget _buildClassroomPanel(BuildContext context, List courses) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My Classroom Modules',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _onSurface,
                      letterSpacing: -0.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Active course workspaces and direct gradebook access',
                    style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: _crimsonSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _academicYear,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _onCrimsonSoft,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (courses.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 36.0),
                child: Column(
                  children: [
                    const Icon(Icons.menu_book_outlined, size: 42, color: _subtle),
                    const SizedBox(height: 12),
                    Text(
                      'No courses yet',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Go to Manage Courses to create or import your first course.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => onNavigate('courses'),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Manage Courses'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _crimson,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < courses.length; i++) ...[
                  if (i > 0) const Divider(height: 28, color: _border),
                  _buildCourseItem(courses[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCourseItem(dynamic course) {
    final sections = state.sections.where((s) => s.courseId == course.id).toList();
    final enrolled = state.studentCountForSections(sections.map((s) => s.id));
    final activities =
        state.allActivities.where((a) => sections.any((sec) => sec.id == a.sectionId)).length;
    final sectionLabel =
        sections.length == 1 ? '${sections.length} section' : '${sections.length} sections';

    final rawSubject = course.subject.toString();
    final colonIdx = rawSubject.indexOf(':');
    final subjectCode = colonIdx > 0 ? rawSubject.substring(0, colonIdx).trim() : '';
    final subjectTitle = colonIdx > 0 ? rawSubject.substring(colonIdx + 1).trim() : rawSubject;

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 520;
        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (subjectCode.isNotEmpty)
                  Text(
                    subjectCode,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _crimson,
                    ),
                  ),
                Text(
                  subjectTitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildPill(sectionLabel),
                _buildPill('$enrolled student${enrolled == 1 ? '' : 's'}'),
                _buildPill('$activities activit${activities == 1 ? 'y' : 'ies'}'),
              ],
            ),
            if (course.schedule.toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                course.schedule,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11.5,
                  color: _subtle,
                ),
              ),
            ],
          ],
        );

        final buttons = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () {
                state.setActiveCourse(course.id);
                onNavigate('workspace');
              },
              style: OutlinedButton.styleFrom(
                backgroundColor: _surface,
                foregroundColor: _onSurface,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                side: const BorderSide(color: _border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'Workspace Hub',
                style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                state.setActiveCourse(course.id);
                onNavigate('gradebook');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _crimson,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'Gradebook',
                style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );

        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              info,
              const SizedBox(height: 12),
              buttons,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: info),
            const SizedBox(width: 16),
            buttons,
          ],
        );
      },
    );
  }

  Widget _buildPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: _surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: _muted,
        ),
      ),
    );
  }

  Widget _buildQuickActionsPanel(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _onSurface,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Jump directly to common teaching tasks',
            style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
          ),
          const SizedBox(height: 16),
          _buildActionRow(Icons.add_circle_outline, _crimson, 'Create Course', () => onNavigate('courses')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.auto_stories_outlined, _crimson, 'Post Lesson', () => onNavigate('lessons')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.quiz_outlined, _crimson, 'Create Quiz', () => onNavigate('activities')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.assignment_outlined, _crimson, 'Create Assignment', () => onNavigate('activities')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.table_chart_outlined, _crimson, 'Open Gradebook', () => onNavigate('gradebook')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.download_outlined, _muted, 'Export Grades', () => onNavigate('report')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.fact_check_outlined, _crimson, 'Record Attendance', () => onNavigate('attendance')),
          const SizedBox(height: 8),
          _buildActionRow(Icons.tune_outlined, _muted, 'Adjust Grading Formulas', () => onNavigate('template')),
        ],
      ),
    );
  }

  Widget _buildActionRow(IconData icon, Color iconColor, String title, VoidCallback onPressed) {
    return Material(
      color: _bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        hoverColor: _surfaceSubtle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _onSurface,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: _subtle),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivityFeed() {
    final entries = state.recentActivity(8);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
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
                      'Recent Activity',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _onSurface,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Latest 8 audit events across your sections',
                      style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => onNavigate('audit-log'),
                style: TextButton.styleFrom(foregroundColor: _crimson),
                child: Text(
                  'View full history',
                  style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Nothing has happened yet. Create a course or post a lesson to get started.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(fontSize: 13, color: _subtle),
                ),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < entries.length; i++) ...[
                  if (i > 0) const Divider(height: 22, color: _border),
                  _buildAuditRow(entries[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAuditRow(dynamic e) {
    final desc = e.description.toString();
    final lower = desc.toLowerCase();
    IconData icon = Icons.history_rounded;
    Color iconColor = _muted;
    if (lower.contains('attendance') || lower.contains('roll')) {
      icon = Icons.fact_check_outlined;
      iconColor = _crimson;
    } else if (lower.contains('score') || lower.contains('grade')) {
      icon = Icons.table_chart_outlined;
      iconColor = _crimson;
    } else if (lower.contains('lesson') || lower.contains('module')) {
      icon = Icons.auto_stories_outlined;
      iconColor = _crimson;
    } else if (lower.contains('template') || lower.contains('formula')) {
      icon = Icons.tune_outlined;
      iconColor = _muted;
    }

    final detail = e.hasValueChange && e.newValue.toString().isNotEmpty
        ? ' (${e.previousValue.toString().isEmpty ? '' : '${e.previousValue} → '}${e.newValue})'
        : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '$desc$detail',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              color: _onSurface,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          e.timestamp.toString(),
          style: GoogleFonts.jetBrainsMono(
            fontSize: 11.5,
            color: _subtle,
          ),
        ),
      ],
    );
  }
}
