import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import 'faculty_monitor_view.dart';

class _CurriculumSubject {
  final String code;
  final String title;
  final String yearLevel;
  final String semester; // '1st Semester' | '2nd Semester' | 'Electives'
  final double lec;
  final double lab;
  final double units;
  final String prereq;

  const _CurriculumSubject(
    this.code,
    this.title,
    this.yearLevel,
    this.semester,
    this.lec,
    this.lab,
    this.units,
    this.prereq,
  );
}

const List<_CurriculumSubject> kBsit2024Curriculum = [
  // First Year — 1st Semester
  _CurriculumSubject('ITFUND', 'Introduction to Computing', '1st Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('KOMFIL', 'Kontekswalisadong Komunikasyon', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('MATHWRLD', 'Mathematics in the Modern World', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('PHILHIS', 'Readings in Philippine History', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('PURPCOMM', 'Purposive Communication', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('UNDSELF', 'Understanding the Self', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('NSTP1', 'National Service Training Program 1', '1st Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('PATHFIT1', 'Physical Activity Towards Health and Fitness', '1st Year', '1st Semester', 2, 0, 2, 'NONE'),
  _CurriculumSubject('LEAD1', 'Vision and Mission', '1st Year', '1st Semester', 1.5, 0, 1.5, 'NONE'),
  _CurriculumSubject('ITPLUS1', 'Computer Hardware and Troubleshooting (Bridging)', '1st Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('ITPLUS2', 'Fundamentals of Programming (Bridging)', '1st Year', '1st Semester', 2, 3, 3, 'NONE'),

  // First Year — 2nd Semester
  _CurriculumSubject('CONWRLD', 'The Contemporary World', '1st Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('ETHICS', 'Ethics', '1st Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('HCI', 'Introduction to Human Computer Interaction', '1st Year', '2nd Semester', 2, 3, 3, 'ITFUND'),
  _CurriculumSubject('PROG1', 'Computer Programming 1', '1st Year', '2nd Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('PSPEAK', 'Public Speaking', '1st Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('SCITECH', 'Science, Technology, and Society', '1st Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('NSTP2', 'National Service Training Program 2', '1st Year', '2nd Semester', 3, 0, 3, 'NSTP1'),
  _CurriculumSubject('PATHFIT2', 'Exercise-Based Course', '1st Year', '2nd Semester', 2, 0, 2, 'PATHFIT1'),
  _CurriculumSubject('LEAD2', 'Personal Development', '1st Year', '2nd Semester', 1.5, 0, 1.5, 'LEAD1'),
  _CurriculumSubject('ITPLUS3', 'Office Productivity Tools (Bridging)', '1st Year', '2nd Semester', 3, 3, 3, 'NONE'),
  _CurriculumSubject('ITPLUS4', 'Computer Graphics (Bridging)', '1st Year', '2nd Semester', 0, 3, 3, 'NONE'),

  // Second Year — 1st Semester
  _CurriculumSubject('ANIVID', 'Animation and Video Editing', '2nd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('DBMS', 'Database Management System', '2nd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('ENVISCI', 'Environmental Science', '2nd Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('IPTECH1', 'Integrative Programming Technologies 1', '2nd Year', '1st Semester', 2, 3, 3, 'PROG1'),
  _CurriculumSubject('NET1', 'Networking I', '2nd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('PROG2', 'Computer Programming 2', '2nd Year', '1st Semester', 2, 3, 3, 'PROG1'),
  _CurriculumSubject('WEBSYS', 'Web Systems and Technologies', '2nd Year', '1st Semester', 2, 3, 3, 'HCI'),
  _CurriculumSubject('PATHFIT3', 'Dance and Fitness Wellness', '2nd Year', '1st Semester', 2, 0, 2, 'PATHFIT1'),
  _CurriculumSubject('LEAD3', 'The Heart of a Leader', '2nd Year', '1st Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Second Year — 2nd Semester
  _CurriculumSubject('DSTRUCT', 'Data Structures and Algorithms', '2nd Year', '2nd Semester', 2, 3, 3, 'PROG2'),
  _CurriculumSubject('INFOMGT', 'Information Management', '2nd Year', '2nd Semester', 2, 3, 3, 'DBMS'),
  _CurriculumSubject('NET2', 'Networking 2', '2nd Year', '2nd Semester', 2, 3, 3, 'NET1'),
  _CurriculumSubject('OOP', 'Object Oriented Programming', '2nd Year', '2nd Semester', 2, 3, 3, 'PROG2'),
  _CurriculumSubject('PROFELEC1', 'Professional Elective 1', '2nd Year', '2nd Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('SOSLIT', 'Sosyedad at Literatura/Panitikang Pilipino', '2nd Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('SYSARCH1', 'System Integration and Architecture 1', '2nd Year', '2nd Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('PATHFIT4', 'Sports', '2nd Year', '2nd Semester', 2, 0, 2, 'PATHFIT1'),
  _CurriculumSubject('LEAD4', 'The Hands of a Leader', '2nd Year', '2nd Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Third Year — 1st Semester
  _CurriculumSubject('ARCHORG', 'Computer Architecture and Organization', '3rd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('ARTAPP', 'Art Appreciation', '3rd Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('BASCMOB', 'Basic Mobile Computing', '3rd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('DMATH', 'Discrete Mathematics', '3rd Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('PLATECH', 'Platform Technologies', '3rd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('PROFELEC2', 'Professional Elective 2', '3rd Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('SYSARCH2', 'System Integration and Architecture 2', '3rd Year', '1st Semester', 2, 3, 3, 'SYSARCH1'),
  _CurriculumSubject('LEAD5', 'Building the Skills', '3rd Year', '1st Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Third Year — 2nd Semester
  _CurriculumSubject('ADVMOB', 'Advanced Mobile Computing', '3rd Year', '2nd Semester', 2, 3, 3, 'BASCMOB'),
  _CurriculumSubject('APPDEV', 'Application Devt and Emerging Technologies', '3rd Year', '2nd Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('CAPSTONE1', 'Capstone Project and Research 1', '3rd Year', '2nd Semester', 2, 3, 3, 'SYSARCH2'),
  _CurriculumSubject('INFOSEC', 'Information Assurance and Security', '3rd Year', '2nd Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('QMTHODS', 'Quantitative Methods', '3rd Year', '2nd Semester', 3, 0, 3, 'DMATH'),
  _CurriculumSubject('RIZAL', "Rizal's Life and Works", '3rd Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('SPI', 'Social and Professional Issues', '3rd Year', '2nd Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('LEAD6', 'Mentoring Leadership', '3rd Year', '2nd Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Fourth Year — 1st Semester
  _CurriculumSubject('BUSANA', 'Business Analytics', '4th Year', '1st Semester', 3, 0, 3, 'QMTHODS'),
  _CurriculumSubject('CAPSTONE2', 'Capstone Project and Research 2', '4th Year', '1st Semester', 2, 3, 3, 'CAPSTONE1'),
  _CurriculumSubject('PROFELEC3', 'Professional Elective 3', '4th Year', '1st Semester', 3, 0, 3, 'NONE'),
  _CurriculumSubject('PROFELEC4', 'Professional Elective 4', '4th Year', '1st Semester', 2, 3, 3, 'NONE'),
  _CurriculumSubject('LEAD7', 'Small Group 1', '4th Year', '1st Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Fourth Year — 2nd Semester
  _CurriculumSubject('OJT', 'OJT (500 hrs)', '4th Year', '2nd Semester', 6, 0, 6, 'NONE'),
  _CurriculumSubject('SYSMAIN', 'System Admin and Maintenance', '4th Year', '2nd Semester', 2, 3, 3, 'CAPSTONE2'),
  _CurriculumSubject('LEAD8', 'Small Group 2', '4th Year', '2nd Semester', 1.5, 0, 1.5, 'LEAD1'),

  // Professional Electives
  _CurriculumSubject('AI', 'Artificial Intelligence', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
  _CurriculumSubject('CMS', 'Content Management Systems', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
  _CurriculumSubject('CYBERSF', 'Cybersecurity Fundamentals', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
  _CurriculumSubject('IPTECH2', 'Integrative Programming Technologies 2', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
  _CurriculumSubject('ITSEMINAR', 'Seminar and IT Current Trends', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
  _CurriculumSubject('ITSM', 'IT Security and Management', 'Professional Electives', 'Electives', 2, 3, 3, 'NONE'),
];

class CurriculumView extends StatefulWidget {
  final AppStateController state;
  final Function(String) onNavigate;

  const CurriculumView({
    Key? key,
    required this.state,
    required this.onNavigate,
  }) : super(key: key);

  @override
  State<CurriculumView> createState() => _CurriculumViewState();
}

class _CurriculumViewState extends State<CurriculumView> {
  static const _yearTabs = ['1st Year', '2nd Year', '3rd Year', '4th Year', 'Electives'];
  late String _selectedTerm;
  int _selectedYearIdx = 0;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _selectedTerm = widget.state.currentSemester.toLowerCase().contains('2nd')
        ? '2nd Semester'
        : '1st Semester';
  }

  List<_CurriculumSubject> _subjectsForTab(String tab, String query) {
    return kBsit2024Curriculum.where((s) {
      final matchesTab = tab == 'Electives'
          ? s.semester == 'Electives'
          : (s.yearLevel == tab && s.semester == _selectedTerm);
      if (!matchesTab) return false;
      if (query.isEmpty) return true;
      return s.code.toLowerCase().contains(query) || s.title.toLowerCase().contains(query);
    }).toList();
  }

  Course? _findTemplateCourse(String code) {
    final lower = code.toLowerCase();
    for (final c in widget.state.allCourses) {
      if (c.isArchived || c.sourceCourseId.isNotEmpty) continue;
      if (c.id.toLowerCase() == lower ||
          c.inviteCode.toLowerCase() == lower ||
          c.subject.toLowerCase().startsWith('$lower:')) {
        return c;
      }
    }
    return null;
  }

  Future<Course> _ensureTemplateCourse(_CurriculumSubject sub) async {
    final existing = _findTemplateCourse(sub.code);
    if (existing != null) return existing;
    final courseId = sub.code.toLowerCase();
    await widget.state.addCourse(
      id: courseId,
      subject: '${sub.code}: ${sub.title}',
      sectionList: 'Template',
      semester: widget.state.currentSemester,
      schoolYear: widget.state.currentSchoolYear,
      schedule: '',
      inviteCode: sub.code.toUpperCase(),
    );
    await widget.state.addSection(
      id: '$courseId-template',
      name: 'Template',
      courseId: courseId,
      inviteCode: '${sub.code.toUpperCase()}-TPL',
    );
    return widget.state.allCourses.firstWhere((c) => c.id == courseId);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final assignedIds = widget.state.teachers.expand((t) => t.courseIds).toSet();
        final unassignedTemplates = widget.state.allCourses
            .where((c) => !c.isArchived && !assignedIds.contains(c.id))
            .toList();

        final q = _search.trim().toLowerCase();
        final activeTab = _yearTabs[_selectedYearIdx];
        final activeSubjects = _subjectsForTab(activeTab, q);

        final isMobile = MediaQuery.sizeOf(context).width < 640;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BSIT Curriculum (AY 2024-2025) · Active term: ${widget.state.currentTermLabel}',
                        style: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF475569)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Subjects to Deploy',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: isMobile ? double.infinity : 260,
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Filter by code or title...',
                      ),
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Unassigned custom/template courses ready to deploy
              if (unassignedTemplates.isNotEmpty) ...[
                Text(
                  'Ready to Deploy (${unassignedTemplates.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                ...unassignedTemplates.map((course) {
                  final deployedCount = widget.state.allCourses
                      .where((c) => c.sourceCourseId == course.id && !c.isArchived)
                      .length;
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.subject,
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              '${course.semester} ${course.schoolYear}${deployedCount > 0 ? ' · Deployed to $deployedCount section${deployedCount == 1 ? '' : 's'}' : ' · Not yet deployed'}',
                              style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF475569)),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () {
                                widget.state.setActiveCourse(course.id);
                                widget.onNavigate('activities');
                              },
                              child: const Text('Edit Content'),
                            ),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  showDeployToTeachersDialog(context, widget.state, course),
                              icon: const Icon(Icons.send_outlined, size: 15),
                              label: const Text('Deploy to Teachers'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 18),
              ],

              // Semester toggle (1st / 2nd)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['1st Semester', '2nd Semester'].map((term) {
                  final active = _selectedTerm == term;
                  final isCurrent = term == widget.state.currentSemester;
                  return ChoiceChip(
                    label: Text(isCurrent ? '$term (Active)' : term),
                    selected: active,
                    showCheckmark: false,
                    selectedColor: const Color(0xFFFEF2F2),
                    labelStyle: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: active ? const Color(0xFF9E0B0F) : const Color(0xFF475569),
                    ),
                    onSelected: (_) => setState(() => _selectedTerm = term),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Year Level Tabs
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _yearTabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        _buildYearTab(i, _yearTabs[i], _subjectsForTab(_yearTabs[i], q).length),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (activeSubjects.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'No subjects match "$q" in $activeTab.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  ),
                )
              else
                ...activeSubjects.map((sub) => _buildSubjectRow(context, sub)),
            ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildYearTab(int index, String label, int count) {
    final selected = _selectedYearIdx == index;
    return InkWell(
      onTap: () => setState(() => _selectedYearIdx = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFFEF2F2) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected ? const Color(0xFF9E0B0F) : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubjectRow(BuildContext context, _CurriculumSubject sub) {
    final existing = _findTemplateCourse(sub.code);
    final deployedCount = existing == null
        ? 0
        : widget.state.allCourses
            .where((c) => c.sourceCourseId == existing.id && !c.isArchived)
            .length;
    final hours = sub.lab > 0
        ? '${_fmt(sub.lec)}h LEC · ${_fmt(sub.lab)}h LAB'
        : '${_fmt(sub.lec)}h LEC';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      sub.code,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      sub.title,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$hours · ${_fmt(sub.units)} units${sub.prereq != 'NONE' ? ' · Pre-req: ${sub.prereq}' : ''}'
                '${deployedCount > 0 ? ' · Deployed ($deployedCount)' : ''}',
                style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              if (existing == null)
                OutlinedButton.icon(
                  onPressed: () async {
                    await _ensureTemplateCourse(sub);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${sub.code} added to ${widget.state.currentTermLabel}.'),
                          backgroundColor: const Color(0xFF059669),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('Add'),
                )
              else
                OutlinedButton(
                  onPressed: () {
                    widget.state.setActiveCourse(existing.id);
                    widget.onNavigate('activities');
                  },
                  child: const Text('Edit Content'),
                ),
              ElevatedButton.icon(
                onPressed: () async {
                  final course = await _ensureTemplateCourse(sub);
                  if (context.mounted) {
                    showDeployToTeachersDialog(
                      context,
                      widget.state,
                      course,
                      defaultHasLab: sub.lab > 0,
                    );
                  }
                },
                icon: const Icon(Icons.send_outlined, size: 15),
                label: const Text('Deploy'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmt(double n) => n == n.truncateToDouble() ? n.toInt().toString() : n.toString();
}
