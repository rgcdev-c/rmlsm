import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';

class AttendanceView extends StatefulWidget {
  final AppStateController state;

  const AttendanceView({Key? key, required this.state}) : super(key: key);

  @override
  State<AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends State<AttendanceView> {
  // Navigation View modes: 'ledger' | 'session' | 'linkage'
  String _viewMode = 'ledger';
  String? _selectedSessionId;

  // Session form controls
  final TextEditingController _sessionTitleController = TextEditingController();
  final TextEditingController _sessionDateController = TextEditingController(text: '2026-05-19');
  final Map<String, AttendanceStatus> _sessionRegister = {};
  final TextEditingController _rosterSearchController = TextEditingController();

  /// Which class-record sheet the session being edited counts toward.
  GradingPeriod _sessionPeriod = GradingPeriod.midterm;

  /// LEC or LAB Sched ID sheet. LAB is only offered when the course has LAB meetings.
  bool _showLab = false;
  bool get _hasLabCourse => widget.state.activeCourse.schedule.contains('LAB:');
  bool get _useLab => _hasLabCourse && _showLab;

  // Linkage setup parameters
  bool _gradingLinkageEnabled = true;
  double _lateWeight = 0.8;
  double _excusedWeight = 1.0;

  @override
  void initState() {
    super.initState();
    _gradingLinkageEnabled = widget.state.attendanceLinked;
    _lateWeight = widget.state.attendanceLateWeight;
    _excusedWeight = widget.state.attendanceExcusedWeight;
  }

  @override
  void dispose() {
    _sessionTitleController.dispose();
    _sessionDateController.dispose();
    _rosterSearchController.dispose();
    super.dispose();
  }

  /// The AT column's HPS for a period is simply the number of sessions held,
  /// exactly as in GRADESHEET TEMPLATE.xlsx.
  int _sessionCount(GradingPeriod period) => widget.state.attendanceSessionCountFor(
        period,
        isLab: _hasLabCourse ? _useLab : null,
      );

  void _openCreateSession() {
    setState(() {
      _selectedSessionId = null;
      _viewMode = 'session';
      _rosterSearchController.clear();
      _sessionPeriod = GradingPeriod.midterm;
      _sessionTitleController.text =
          'Session ${widget.state.attendanceSessions.length + 1}';
      _sessionDateController.text =
          DateTime.now().toIso8601String().substring(0, 10);

      // Default all student states to present
      _sessionRegister.clear();
      for (var s in _sheetStudents) {
        _sessionRegister[s.studentId] = AttendanceStatus.present;
      }
    });
  }

  /// Roster of the sheet being encoded — LEC and LAB Sched IDs can carry different students.
  List<Student> get _sheetStudents => _hasLabCourse
      ? widget.state.studentsForSheet(isLab: _useLab)
      : widget.state.students;

  void _openEditSession(AttendanceSession session) {
    setState(() {
      _showLab = session.isLab;
      _selectedSessionId = session.id;
      _viewMode = 'session';
      _rosterSearchController.clear();
      _sessionTitleController.text = session.title;
      _sessionDateController.text = session.date;
      _sessionPeriod = session.period == GradingPeriod.prelim
          ? GradingPeriod.midterm
          : session.period;

      _sessionRegister.clear();
      _sessionRegister.addAll(session.records);
    });
  }

  // Attendance rate calculator helper
  double _computeStudentRate(String studentId, List<AttendanceSession> sessions) {
    if (sessions.isEmpty) return 100.0;

    double earned = 0.0;
    double possible = 0.0;

    for (var session in sessions) {
      final status = session.records[studentId];
      if (status == null) continue;

      if (status == AttendanceStatus.excused) {
        earned += _excusedWeight;
        possible += 1.0;
        continue;
      }

      possible += 1.0;
      if (status == AttendanceStatus.present) {
        earned += 1.0;
      } else if (status == AttendanceStatus.late) {
        earned += _lateWeight;
      }
    }

    return possible > 0 ? (earned / possible) * 100.0 : 100.0;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topLeft,
        fit: StackFit.expand,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      child: _renderActiveViewport(),
    );
  }

  Widget _renderActiveViewport() {
    switch (_viewMode) {
      case 'session':
        return _buildSessionEncoderView();
      case 'linkage':
        return _buildLinkageConfigView();
      case 'ledger':
      default:
        return _buildLedgerView();
    }
  }

  // ==========================================
  // VIEW 1: HISTORICAL REGISTER (LEDGER GRID)
  // ==========================================
  Widget _buildLedgerView() {
    final sessions = widget.state
        .attendanceSessionsForSheet(isLab: _hasLabCourse ? _useLab : null);
    final students = _sheetStudents;

    // Calculate dynamic Class Average Rate
    double classSum = 0.0;
    for (var s in students) {
      classSum += _computeStudentRate(s.studentId, sessions);
    }
    final double classAvg = students.isNotEmpty ? classSum / students.length : 100.0;

    final isMobile = MediaQuery.sizeOf(context).width < 640;

    return SingleChildScrollView(
      key: const ValueKey('ledger'),
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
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
                      widget.state.activeSubjectCode,
                      style: GoogleFonts.inter(fontSize: isMobile ? 12.5 : 14, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Attendance Register',
                      style: GoogleFonts.plusJakartaSans(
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
                    if (_hasLabCourse)
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final lab in const [false, true])
                            ChoiceChip(
                              label: Text(lab ? 'LAB Sheet' : 'LEC Sheet'),
                              selected: _useLab == lab,
                              onSelected: (_) => setState(() => _showLab = lab),
                              selectedColor: const Color(0xFF9E0B0F),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                              labelStyle: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _useLab == lab
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                            ),
                        ],
                      ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _viewMode = 'linkage'),
                      icon: const Icon(Icons.settings, size: 16),
                      label: const Text('Grading & Sync Settings'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF475569),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _openCreateSession,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('New Attendance Session'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        backgroundColor: const Color(0xFF9E0B0F),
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

          // Aggregate Metrics Summary Cards
          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 750;
              final totalSessionsCard = _buildMetricCard(
                'Total Sessions Checked',
                '${sessions.length} ${_useLab ? 'Labs' : 'Lectures'}',
                'Reserved spreadsheet columns',
                const Color(0xFF9E0B0F),
                Icons.calendar_month,
              );
              final classAvgCard = _buildMetricCard(
                'Class Standing Average',
                '${classAvg.toStringAsFixed(1)}%',
                'Dynamic aggregate rate',
                classAvg >= 90.0
                    ? const Color(0xFF059669)
                    : classAvg >= 75.0
                        ? const Color(0xFFD97706)
                        : const Color(0xFFDC2626),
                Icons.analytics,
              );
              final midCount = _sessionCount(GradingPeriod.midterm);
              final finCount = _sessionCount(GradingPeriod.finalPeriod);
              final syncCard = _buildMetricCard(
                'Gradebook Sync Target',
                _gradingLinkageEnabled ? 'ATTENDANCE column' : 'Linkage Disabled',
                _gradingLinkageEnabled
                    ? 'HPS — Midterm $midCount · Final $finCount'
                    : 'Not mapped',
                const Color(0xFF4F46E5),
                Icons.cloud_sync,
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: totalSessionsCard),
                    const SizedBox(width: 16),
                    Expanded(child: classAvgCard),
                    const SizedBox(width: 16),
                    Expanded(child: syncCard),
                  ],
                );
              } else {
                return Column(
                  children: [
                    totalSessionsCard,
                    const SizedBox(height: 12),
                    classAvgCard,
                    const SizedBox(height: 12),
                    syncCard,
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 28),

          // Historical Table Grid
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title & Session headers
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Class Spreadsheet Attendance Grid',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Click any session column tag to evaluate/update historical marks',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),

                // Excel-style Scrollable Grid
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 28,
                    headingRowColor: MaterialStateProperty.all(const Color(0xFFF8FAFC)),
                    columns: [
                      DataColumn(
                        label: Text(
                          'STUDENT NAME',
                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                        ),
                      ),
                      // Dynamic date session columns
                      ...sessions.map((sess) {
                        return DataColumn(
                          label: InkWell(
                            onTap: () => _openEditSession(sess),
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2F6),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    sess.date.substring(5), // Show MM-DD format
                                    style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.edit, size: 10, color: Color(0xFF64748B)),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                      DataColumn(
                        label: Text(
                          'ATTENDANCE RATE',
                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                        ),
                      ),
                      if (_gradingLinkageEnabled)
                        DataColumn(
                          label: Text(
                            'GRADE CONVERT',
                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF4F46E5)),
                          ),
                        ),
                    ],
                    rows: students.map((stud) {
                      final double rate = _computeStudentRate(stud.studentId, sessions);
                      final Color rateColor = rate >= 90.0
                          ? const Color(0xFF059669)
                          : rate >= 75.0
                              ? const Color(0xFFD97706)
                              : const Color(0xFFDC2626);

                      return DataRow(
                        cells: [
                          // Student Details Column
                          DataCell(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  stud.name,
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                ),
                                Text(
                                  stud.studentId,
                                  style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          // Dynamic Date Sessions Status
                          ...sessions.map((sess) {
                            final status = sess.records[stud.studentId] ?? AttendanceStatus.present;
                            return DataCell(
                              _buildStatusBadge(status),
                            );
                          }).toList(),
                          // Computed Attendance Rate
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: rateColor.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${rate.toStringAsFixed(1)}%',
                                style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: rateColor),
                              ),
                            ),
                          ),
                          // What lands in each sheet's ATTENDANCE column.
                          if (_gradingLinkageEnabled)
                            DataCell(
                              Text(
                                '${_previewFor(stud.studentId, GradingPeriod.midterm)}'
                                '   ·   ${_previewFor(stud.studentId, GradingPeriod.finalPeriod)}',
                                style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF4F46E5)),
                              ),
                            ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, String desc, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B), fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.plusJakartaSans(fontSize: 20, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                ),
                const SizedBox(height: 2),
                Text(desc, style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(AttendanceStatus status) {
    String letter = 'P';
    Color color = const Color(0xFF059669);
    switch (status) {
      case AttendanceStatus.late:
        letter = 'L';
        color = const Color(0xFFD97706);
        break;
      case AttendanceStatus.absent:
        letter = 'A';
        color = const Color(0xFFDC2626);
        break;
      case AttendanceStatus.excused:
        letter = 'E';
        color = const Color(0xFF7C3AED);
        break;
      case AttendanceStatus.present:
        letter = 'P';
        color = const Color(0xFF059669);
    }

    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.5),
      ),
      child: Text(
        letter,
        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  // ==========================================
  // VIEW 2: SESSION ENCODER & BULK MARKERS
  // ==========================================
  Widget _buildSessionEncoderView() {
    final students = _sheetStudents;
    final query = _rosterSearchController.text.trim().toLowerCase();
    final visibleStudents = query.isEmpty
        ? students
        : students
            .where((s) =>
                s.name.toLowerCase().contains(query) ||
                s.studentId.toLowerCase().contains(query))
            .toList();

    // Running aggregate counters
    int presentCount = 0;
    int lateCount = 0;
    int absentCount = 0;
    int excusedCount = 0;

    _sessionRegister.forEach((studId, status) {
      if (status == AttendanceStatus.present) presentCount++;
      if (status == AttendanceStatus.late) lateCount++;
      if (status == AttendanceStatus.absent) absentCount++;
      if (status == AttendanceStatus.excused) excusedCount++;
    });

    return SingleChildScrollView(
      key: const ValueKey('session'),
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back Action Bar
          OutlinedButton.icon(
            onPressed: () => setState(() => _viewMode = 'ledger'),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Back to Ledger Dashboard'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 24),

          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 800),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedSessionId == null ? 'Create Daily Attendance Log' : 'Edit Historical Attendance Session',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Record student attendance states below. Excused options bypass standing penalties.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  ),
                  const Divider(height: 32, color: Color(0xFFE2E8F0)),

                  // Session details inputs
                  LayoutBuilder(
                    builder: (context, constraints) {
                      bool isWide = constraints.maxWidth > 500;

                      final fieldTitle = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInputLabel('Session Topic / Title *'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _sessionTitleController,
                            style: GoogleFonts.inter(fontSize: 14),
                            decoration: _buildInputDecoration('e.g. Lec 5: Equivalence Relations'),
                          ),
                        ],
                      );

                      final fieldDate = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInputLabel('Session Date *'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _sessionDateController,
                            style: GoogleFonts.inter(fontSize: 14),
                            decoration: _buildInputDecoration('YYYY-MM-DD'),
                          ),
                        ],
                      );

                      // Sessions are tagged by term, because the template keeps a
                      // separate AT column (and HPS) per grading period.
                      final fieldPeriod = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInputLabel('Counts toward *'),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<GradingPeriod>(
                            initialValue: _sessionPeriod,
                            style: GoogleFonts.inter(
                                fontSize: 14, color: const Color(0xFF0F172A)),
                            decoration: _buildInputDecoration(''),
                            items: const [
                              DropdownMenuItem(
                                  value: GradingPeriod.midterm,
                                  child: Text('Midterm sheet')),
                              DropdownMenuItem(
                                  value: GradingPeriod.finalPeriod,
                                  child: Text('Final Term sheet')),
                            ],
                            onChanged: (v) =>
                                setState(() => _sessionPeriod = v ?? _sessionPeriod),
                          ),
                        ],
                      );

                      if (isWide) {
                        return Row(
                          children: [
                            Expanded(flex: 2, child: fieldTitle),
                            const SizedBox(width: 16),
                            Expanded(flex: 1, child: fieldDate),
                            const SizedBox(width: 16),
                            Expanded(flex: 1, child: fieldPeriod),
                          ],
                        );
                      } else {
                        return Column(
                          children: [
                            fieldTitle,
                            const SizedBox(height: 20),
                            fieldDate,
                            const SizedBox(height: 20),
                            fieldPeriod,
                          ],
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 28),

                  // Bulk macro actions bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Mark Student Roster',
                        style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                for (var s in students) {
                                  _sessionRegister[s.studentId] = AttendanceStatus.present;
                                }
                              });
                            },
                            icon: const Icon(Icons.check_circle_outline, size: 14, color: Color(0xFF059669)),
                            label: const Text('Mark All Present'),
                            style: TextButton.styleFrom(foregroundColor: const Color(0xFF059669)),
                          ),
                          const SizedBox(width: 8),
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                for (var s in students) {
                                  _sessionRegister[s.studentId] = AttendanceStatus.absent;
                                }
                              });
                            },
                            icon: const Icon(Icons.highlight_off, size: 14, color: Color(0xFFDC2626)),
                            label: const Text('All Absent'),
                            style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _rosterSearchController,
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: _buildInputDecoration('Search student name or ID...').copyWith(
                      prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Aggregate tracker status banner
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStatusSummaryText('Present', presentCount, const Color(0xFF059669)),
                        _buildStatusSummaryText('Late', lateCount, const Color(0xFFD97706)),
                        _buildStatusSummaryText('Absent', absentCount, const Color(0xFFDC2626)),
                        _buildStatusSummaryText('Excused', excusedCount, const Color(0xFF7C3AED)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Student Register List
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: visibleStudents.length,
                    separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) {
                      final stud = visibleStudents[index];

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stud.name,
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  stud.studentId,
                                  style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B)),
                                ),
                              ],
                            ),
                            // Four State Segment Selector
                            Row(
                              children: [
                                _buildMarkingOption(stud.studentId, AttendanceStatus.present, 'P', const Color(0xFF059669)),
                                const SizedBox(width: 8),
                                _buildMarkingOption(stud.studentId, AttendanceStatus.late, 'L', const Color(0xFFD97706)),
                                const SizedBox(width: 8),
                                _buildMarkingOption(stud.studentId, AttendanceStatus.absent, 'A', const Color(0xFFDC2626)),
                                const SizedBox(width: 8),
                                _buildMarkingOption(stud.studentId, AttendanceStatus.excused, 'E', const Color(0xFF7C3AED)),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const Divider(height: 40, color: Color(0xFFE2E8F0)),

                  // Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => setState(() => _viewMode = 'ledger'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          foregroundColor: const Color(0xFF475569),
                        ),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: () {
                          // Validate dates
                          final dateText = _sessionDateController.text;
                          final dateParts = dateText.split('-');
                          if (dateParts.length != 3) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Cannot save! Use YYYY-MM-DD date format.'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }

                          final uniqueId = _selectedSessionId ?? 'sess_${DateTime.now().millisecondsSinceEpoch}';
                          final session = AttendanceSession(
                            id: uniqueId,
                            title: _sessionTitleController.text,
                            date: dateText,
                            period: _sessionPeriod,
                            isLab: _useLab,
                            records: Map<String, AttendanceStatus>.from(_sessionRegister),
                          );

                          // Saving feeds the gradebook automatically: the AT
                          // column's HPS becomes the number of sessions held.
                          widget.state.saveAttendanceSession(session);

                          final count = _sessionCount(_sessionPeriod);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(_gradingLinkageEnabled
                                  ? 'Session saved. ${_periodLabel(_sessionPeriod)} attendance '
                                      'column updated to $count session${count == 1 ? '' : 's'}.'
                                  : 'Session saved. Attendance is not linked to the gradebook.'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );

                          setState(() => _viewMode = 'ledger');
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                          backgroundColor: const Color(0xFF9E0B0F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Save & Apply Standing Changes'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _periodLabel(GradingPeriod p) =>
      p == GradingPeriod.finalPeriod ? 'Final Term' : 'Midterm';

  /// "8 / 11" — the raw score and HPS that will land in the AT column.
  String _previewFor(String studentId, GradingPeriod period) {
    final sessions = widget.state.attendanceSessions
        .where((s) =>
            (s.period == GradingPeriod.prelim ? GradingPeriod.midterm : s.period) ==
            period)
        .toList();
    if (sessions.isEmpty) return '—';

    double earned = 0.0;
    for (final s in sessions) {
      switch (s.records[studentId]) {
        case AttendanceStatus.present:
          earned += 1.0;
          break;
        case AttendanceStatus.late:
          earned += _lateWeight;
          break;
        case AttendanceStatus.excused:
          earned += _excusedWeight;
          break;
        case AttendanceStatus.absent:
        case null:
          break;
      }
    }
    final txt =
        earned == earned.roundToDouble() ? earned.toInt().toString() : earned.toStringAsFixed(2);
    return '$txt / ${sessions.length}';
  }

  /// Card showing the AT column one grading period will produce.
  Widget _buildLinkageSummary(String label, GradingPeriod period) {
    final count = _sessionCount(period);
    final weight = widget.state.categories
        .where((c) =>
            c.name.toLowerCase() == 'attendance' &&
            (c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period) == period)
        .fold<double>(0.0, (_, c) => c.weight * 100.0);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: count > 0 ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: count > 0 ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _hasLabCourse ? '${label.toUpperCase()} · ${_useLab ? 'LAB' : 'LEC'}' : label.toUpperCase(),
            style: GoogleFonts.inter(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            count == 0 ? 'No sessions yet' : 'AT column HPS = $count',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            count == 0
                ? 'Record a session tagged to this term'
                : '$count session${count == 1 ? '' : 's'} held · weighted ${weight.toStringAsFixed(0)}%',
            style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusSummaryText(String label, int val, Color color) {
    return Column(
      children: [
        Text(
          val.toString(),
          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: color),
        ),
        Text(
          label,
          style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B), fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildMarkingOption(String studentId, AttendanceStatus optionStatus, String letter, Color color) {
    bool isSelected = _sessionRegister[studentId] == optionStatus;

    return InkWell(
      onTap: () {
        setState(() {
          _sessionRegister[studentId] = optionStatus;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isSelected ? color : const Color(0xFFE2E8F0), width: 1.5),
        ),
        child: Text(
          letter,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // VIEW 3: EXCEL LINKAGE CONFIGURATION
  // ==========================================
  Widget _buildLinkageConfigView() {
    return SingleChildScrollView(
      key: const ValueKey('linkage'),
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back Action Bar
          OutlinedButton.icon(
            onPressed: () => setState(() => _viewMode = 'ledger'),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Back to Ledger'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 24),

          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 800),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Grading Integration & Formula Specs',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Attendance feeds the ATTENDANCE column of each class-record sheet. '
                    'The column\'s Highest Possible Score is the number of sessions held '
                    'that term, and a student\'s raw score is the number they attended — '
                    'the same arrangement as GRADESHEET TEMPLATE.xlsx.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  ),
                  const Divider(height: 32, color: Color(0xFFE2E8F0)),

                  // Live view of the two AT columns this register drives.
                  Row(
                    children: [
                      Expanded(
                        child: _buildLinkageSummary(
                            'Midterm sheet', GradingPeriod.midterm),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildLinkageSummary(
                            'Final Term sheet', GradingPeriod.finalPeriod),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Graded component enabled checkbox
                  Row(
                    children: [
                      Checkbox(
                        value: _gradingLinkageEnabled,
                        activeColor: const Color(0xFF9E0B0F),
                        onChanged: (val) => setState(() => _gradingLinkageEnabled = val ?? true),
                      ),
                      Expanded(
                        child: Text(
                          'Feed attendance into the gradebook automatically whenever a session is saved',
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (_gradingLinkageEnabled) ...[
                    // Late weight slider
                    _buildInputLabel('Late Status Standing Weight: ${(_lateWeight * 100).toInt()}%'),
                    Slider(
                      value: _lateWeight,
                      min: 0.0,
                      max: 1.0,
                      divisions: 10,
                      activeColor: const Color(0xFFD97706),
                      inactiveColor: const Color(0xFFE2E8F0),
                      label: '${(_lateWeight * 100).toInt()}%',
                      onChanged: (val) => setState(() => _lateWeight = val),
                    ),
                    const SizedBox(height: 16),

                    // Excused weight slider
                    _buildInputLabel('Excused Status Standing Weight: ${(_excusedWeight * 100).toInt()}%'),
                    Slider(
                      value: _excusedWeight,
                      min: 0.0,
                      max: 1.0,
                      divisions: 10,
                      activeColor: const Color(0xFF7C3AED),
                      inactiveColor: const Color(0xFFE2E8F0),
                      label: '${(_excusedWeight * 100).toInt()}%',
                      onChanged: (val) => setState(() => _excusedWeight = val),
                    ),
                    const SizedBox(height: 20),

                    // Output calculations preview panel
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Grading Conversion Preview',
                            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Exactly what will be written into each sheet\'s ATTENDANCE column.',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                          ),
                          const Divider(height: 20, color: Color(0xFFE2E8F0)),

                          // Roster output list
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: widget.state.students.length,
                            itemBuilder: (context, idx) {
                              final student = widget.state.students[idx];
                              final mid = _previewFor(student.studentId, GradingPeriod.midterm);
                              final fin =
                                  _previewFor(student.studentId, GradingPeriod.finalPeriod);

                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6.0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        student.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF334155), fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Text(
                                      'Midterm $mid   ·   Final $fin',
                                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                    ),
                                  ],
                                ),
                              );
                            },
                            ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: 40, color: Color(0xFFE2E8F0)),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => setState(() => _viewMode = 'ledger'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          foregroundColor: const Color(0xFF475569),
                        ),
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: () {
                          // Persist the linkage rules, then rebuild both AT
                          // columns from the register.
                          widget.state.setAttendanceLinkage(
                            linked: _gradingLinkageEnabled,
                            lateWeight: _lateWeight,
                            excusedWeight: _excusedWeight,
                          );
                          if (_gradingLinkageEnabled) {
                            widget.state.syncAttendanceToGradebook(
                              lateWeight: _lateWeight,
                              excusedWeight: _excusedWeight,
                            );
                          }

                          final mid = _sessionCount(GradingPeriod.midterm);
                          final fin = _sessionCount(GradingPeriod.finalPeriod);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(_gradingLinkageEnabled
                                  ? 'Attendance columns rebuilt — Midterm HPS $mid, Final Term HPS $fin.'
                                  : 'Attendance is no longer linked to the gradebook.'),
                              backgroundColor: const Color(0xFF059669),
                            ),
                          );

                          setState(() => _viewMode = 'ledger');
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                          backgroundColor: const Color(0xFF9E0B0F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Sync to Grade Sheet'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // VIEW DESIGN SYSTEM HELPERS
  // ==========================================
  Widget _buildInputLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF475569),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF94A3B8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF9E0B0F), width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    );
  }
}
