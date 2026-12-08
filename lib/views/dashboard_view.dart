import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';

class DashboardView extends StatelessWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const DashboardView({Key? key, required this.onNavigate, required this.state}) : super(key: key);

  // --- Computed live stats from state ---

  int get _totalCourses => state.courses.length;

  int get _totalEnrolled => state.allStudents.length;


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
    // Extract first name or title
    final parts = name.split(' ');
    final greeting = parts.length > 1 ? parts.sublist(0, 2).join(' ') : name;
    return 'Welcome back, $greeting!';
  }

  @override
  Widget build(BuildContext context) {
    final courses = state.courses;

    final isMobile = MediaQuery.sizeOf(context).width < 640;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header block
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
                      '${_teacherGreeting} Here is your academic snapshot.',
                      style: GoogleFonts.inter(
                        fontSize: isMobile ? 12.5 : 14,
                        color: const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Teacher Command Center',
                      style: GoogleFonts.outfit(
                        fontSize: isMobile ? 22 : 28,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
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
                      icon: const Icon(Icons.class_outlined, size: 16),
                      label: const Text('Manage Courses'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        foregroundColor: const Color(0xFF475569),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => onNavigate('gradebook'),
                      icon: const Icon(Icons.table_chart, size: 16),
                      label: const Text('Open Gradebook'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Live Stats Counters Grid
          LayoutBuilder(
            builder: (context, constraints) {
              double cardWidth = (constraints.maxWidth - 3 * 16) / 4;
              if (constraints.maxWidth < 800) {
                cardWidth = (constraints.maxWidth - 16) / 2;
              }
              if (constraints.maxWidth < 450) {
                cardWidth = constraints.maxWidth;
              }

              final avg = _overallClassAverage;
              final avgStr = avg > 0 ? '${avg.toStringAsFixed(1)}%' : '—';
              final totalSemesters = state.courses.map((c) => c.semester).toSet().length;

              final pending = state.pendingSubmissionCount;
              final ungraded = state.ungradedPastDueCount;
              final sessions = state.attendanceSessionCount;
              final drafts = state.unpublishedActivityCount;

              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _buildStatCard(
                    'Students',
                    '$_totalEnrolled',
                    _totalEnrolled > 0
                        ? '$_totalCourses course${_totalCourses == 1 ? '' : 's'} · '
                            '$totalSemesters semester${totalSemesters == 1 ? '' : 's'}'
                        : 'No students yet',
                    Icons.people,
                    const Color(0xFF4F46E5),
                    cardWidth,
                    onTap: () => onNavigate('courses'),
                  ),
                  _buildStatCard(
                    'Pending Submissions',
                    '$pending',
                    pending > 0
                        ? 'Awaiting your review'
                        : (ungraded > 0 ? '$ungraded past-due items ungraded' : 'Nothing awaiting review'),
                    Icons.inbox_outlined,
                    const Color(0xFFF59E0B),
                    cardWidth,
                    onTap: () => onNavigate('submission-checking'),
                  ),
                  _buildStatCard(
                    'Attendance Sessions',
                    '$sessions',
                    sessions > 0 ? 'Recorded across sections' : 'No sessions recorded yet',
                    Icons.event_available_outlined,
                    const Color(0xFF0D9488),
                    cardWidth,
                    onTap: () => onNavigate('attendance'),
                  ),
                  _buildStatCard(
                    'Unpublished Grades',
                    '$drafts',
                    drafts > 0 ? 'Draft activities not released' : 'All activities published',
                    Icons.visibility_off_outlined,
                    drafts > 0 ? const Color(0xFFDC2626) : const Color(0xFF10B981),
                    cardWidth,
                    onTap: () => onNavigate('activities'),
                  ),
                  _buildStatCard(
                    'Class Standing Avg',
                    avgStr,
                    avg > 0 ? 'Across all students' : 'No scores yet',
                    Icons.trending_up,
                    const Color(0xFF10B981),
                    cardWidth,
                    onTap: () => onNavigate('gradebook'),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 32),

          // Classroom & Quick Actions Panels
          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 950;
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
              } else {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    classroomPanel,
                    const SizedBox(height: 24),
                    quickActionsPanel,
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 24),
          _buildActivityFeed(),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, String subtitle, IconData icon, Color color, double width,
      {VoidCallback? onTap}) {
    final card = Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            spreadRadius: 0,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF475569),
                    letterSpacing: 0.05,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: card,
    );
  }

  /// Recent activity feed built from the audit trail, so the dashboard reflects
  /// what has actually happened in the workspace.
  Widget _buildActivityFeed() {
    final entries = state.recentActivity(8);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Activity',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                TextButton(
                  onPressed: () => onNavigate('audit-log'),
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF0D9488)),
                  child: Text('View full history',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'Nothing has happened yet. Create a course or post a lesson to get started.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF94A3B8)),
                ),
              ),
            )
          else
            ...entries.map((e) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0D9488),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: const Color(0xFF1E293B),
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              e.hasValueChange && e.newValue.isNotEmpty
                                  ? '${e.timestamp} · ${e.previousValue.isEmpty ? '' : '${e.previousValue} → '}${e.newValue}'
                                  : e.timestamp,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildClassroomPanel(BuildContext context, List courses) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'My Classroom Modules',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCCFBF1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    _academicYear,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF115E59),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: courses.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32.0),
                      child: Column(
                        children: [
                          const Icon(Icons.school_outlined, size: 48, color: Color(0xFF94A3B8)),
                          const SizedBox(height: 12),
                          Text(
                            'No courses yet',
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Go to Manage Courses to create your first course.',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => onNavigate('courses'),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Create First Course'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0D9488),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (int i = 0; i < courses.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _buildCourseItem(courses[i]),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseItem(dynamic course) {
    final sections = state.sections.where((s) => s.courseId == course.id).toList();
    final enrolled = state.allStudents.where((s) => sections.any((sec) => sec.id == s.sectionId)).length;
    final activities = state.allActivities.where((a) => sections.any((sec) => sec.id == a.sectionId)).length;
    final sectionLabel = sections.length == 1
        ? '${sections.length} section'
        : '${sections.length} sections';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.subject,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _buildChip(Icons.layers_outlined, sectionLabel, const Color(0xFF0D9488)),
                    const SizedBox(width: 6),
                    _buildChip(Icons.people_outline, '$enrolled students', const Color(0xFF4F46E5)),
                    const SizedBox(width: 6),
                    _buildChip(Icons.assignment_outlined, '$activities activities', const Color(0xFFF59E0B)),
                  ],
                ),
                if (course.schedule.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    course.schedule,
                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () {
                  // Switch to this course then navigate to workspace
                  state.setActiveCourse(course.id);
                  onNavigate('workspace');
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  side: const BorderSide(color: Color(0xFFcbd5e1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text(
                  'Workspace Hub',
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                ),
              ),
              const SizedBox(height: 6),
              ElevatedButton(
                onPressed: () {
                  state.setActiveCourse(course.id);
                  onNavigate('gradebook');
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text('Gradebook', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsPanel(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Text(
              'Quick Actions',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              children: [
                _buildActionButton('🏫   Create Course', () => onNavigate('courses')),
                const SizedBox(height: 8),
                _buildActionButton('📝   Post Lesson', () => onNavigate('lessons')),
                const SizedBox(height: 8),
                _buildActionButton('❓   Create Quiz', () => onNavigate('activities')),
                const SizedBox(height: 8),
                _buildActionButton('📄   Create Assignment', () => onNavigate('activities')),
                const SizedBox(height: 8),
                _buildActionButton('📗   Open Gradebook', () => onNavigate('gradebook')),
                const SizedBox(height: 8),
                _buildActionButton('📤   Export Grades', () => onNavigate('report')),
                const SizedBox(height: 8),
                _buildActionButton('📅   Record Attendance', () => onNavigate('attendance')),
                const SizedBox(height: 8),
                _buildActionButton('⚙️   Adjust Grading Formulas', () => onNavigate('template')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(String title, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF475569),
        ),
        child: Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
