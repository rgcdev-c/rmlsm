import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import '../utils/date_format.dart';

/// Infers year level (1..4) from a section name like "IT301", "302", or "CS-4A".
int? inferYearLevelFromSectionName(String sectionName) {
  final match = RegExp(r'[1-4]').firstMatch(sectionName);
  return match == null ? null : int.tryParse(match.group(0)!);
}

/// Formats cumulative login seconds into a compact human-readable duration.
String formatLoginHours(int totalSeconds) {
  if (totalSeconds <= 0) return '0h';
  if (totalSeconds < 60) return '< 1m';
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  if (hours == 0) return '${minutes}m';
  return minutes == 0 ? '${hours}h' : '${hours}h ${minutes}m';
}

/// Formats a student's most recent login timestamp relative to [now].
String formatLastLogin(DateTime? dt, {DateTime? now}) {
  if (dt == null) return 'Never';
  final local = dt.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final diff = ref.difference(local);
  if (diff.isNegative || diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatDateTime(local);
}

/// Slices [all] into a single page, clamping [requestedPage] into valid bounds.
({List<T> items, int page, int totalPages, int startIndex, int endIndex})
    paginateItems<T>(List<T> all, int requestedPage, int pageSize) {
  assert(pageSize > 0);
  if (all.isEmpty) {
    return (items: <T>[], page: 0, totalPages: 1, startIndex: 0, endIndex: 0);
  }
  final totalPages = (all.length + pageSize - 1) ~/ pageSize;
  final page = requestedPage.clamp(0, totalPages - 1);
  final startIndex = page * pageSize;
  final endIndex = (startIndex + pageSize).clamp(0, all.length);
  return (
    items: all.sublist(startIndex, endIndex),
    page: page,
    totalPages: totalPages,
    startIndex: startIndex,
    endIndex: endIndex,
  );
}

class AdminAccountsView extends StatefulWidget {
  final AppStateController state;

  const AdminAccountsView({Key? key, required this.state}) : super(key: key);

  @override
  State<AdminAccountsView> createState() => _AdminAccountsViewState();
}

class _AdminAccountsViewState extends State<AdminAccountsView> {
  static const int _studentsPerPage = 10;
  String _studentQuery = '';
  String _yearFilter = 'all'; // 'all' | '1' | '2' | '3' | '4' | 'unassigned'
  String _sectionFilter = 'all'; // 'all' | 'unenrolled' | <SECTION_NAME>
  String _subjectFilter = 'all'; // 'all' | <SUBJECT_CODE>
  int _studentPage = 0;

  String _subjectCodeForSection(Section sec) {
    final courses = widget.state.allCourses.where((c) => c.id == sec.courseId);
    return (courses.isNotEmpty
            ? courses.first.subject.split(':').first.trim()
            : sec.courseId)
        .toUpperCase();
  }

  bool get _hasActiveFilters =>
      _studentQuery.trim().isNotEmpty ||
      _yearFilter != 'all' ||
      _sectionFilter != 'all' ||
      _subjectFilter != 'all';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final teachers = state.teachers;
        final allStudents = state.allStudents;
        final sections = state.sections;
        final sectionById = {for (final s in sections) s.id: s};

        final sectionNames = sections
            .map((s) => s.name.trim().toUpperCase())
            .where((n) => n.isNotEmpty && n != 'TEMPLATE')
            .toSet()
            .toList()
          ..sort();
        final subjectCodes = sections
            .map(_subjectCodeForSection)
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

        final activeSectionFilter =
            (_sectionFilter == 'all' ||
                    _sectionFilter == 'unenrolled' ||
                    sectionNames.contains(_sectionFilter))
                ? _sectionFilter
                : 'all';
        final activeSubjectFilter =
            (_subjectFilter == 'all' || subjectCodes.contains(_subjectFilter))
                ? _subjectFilter
                : 'all';

        final q = _studentQuery.trim().toLowerCase();
        final filteredStudents = allStudents.where((s) {
          if (q.isNotEmpty &&
              !s.name.toLowerCase().contains(q) &&
              !('${s.firstName} ${s.lastName}').toLowerCase().contains(q) &&
              !s.studentId.toLowerCase().contains(q) &&
              !s.email.toLowerCase().contains(q)) {
            return false;
          }

          final enrolledIds = state.enrolledSectionIdsFor(s.studentId);
          final enrolledSecs = [
            for (final id in enrolledIds)
              if (sectionById[id] != null) sectionById[id]!,
          ];

          if (_yearFilter != 'all') {
            final years = enrolledSecs
                .map((sec) => inferYearLevelFromSectionName(sec.name))
                .whereType<int>()
                .toSet();
            if (_yearFilter == 'unassigned') {
              if (years.isNotEmpty) return false;
            } else {
              final target = int.tryParse(_yearFilter);
              if (target == null || !years.contains(target)) return false;
            }
          }

          if (activeSectionFilter != 'all') {
            if (activeSectionFilter == 'unenrolled') {
              if (enrolledSecs.isNotEmpty) return false;
            } else if (!enrolledSecs
                .any((sec) => sec.name.trim().toUpperCase() == activeSectionFilter)) {
              return false;
            }
          }

          if (activeSubjectFilter != 'all' &&
              !enrolledSecs.any((sec) => _subjectCodeForSection(sec) == activeSubjectFilter)) {
            return false;
          }

          return true;
        }).toList();

        final isMobile = MediaQuery.sizeOf(context).width < 640;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header + School Term Control
              Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manage system term, faculty & Program Head roles, and student accounts.',
                        style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'System Administration',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          'Active Term: ${state.currentTermLabel}',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF9E0B0F),
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showChangeTermDialog(context),
                        icon: const Icon(Icons.swap_horiz, size: 16),
                        label: const Text('Change School Term'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF9E0B0F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 1. Teachers & Program Heads
              _sectionCard(
                title: 'Teachers & Program Head Accounts (${teachers.length})',
                subtitle: 'Promote or demote Program Heads and remove faculty accounts.',
                child: teachers.isEmpty
                    ? Text(
                        'No faculty accounts registered yet.',
                        style: GoogleFonts.inter(color: const Color(0xFF64748B)),
                      )
                    : Column(
                        children: teachers.map((t) => _teacherRow(context, t)).toList(),
                      ),
              ),
              const SizedBox(height: 20),

              // 2. Student Accounts
              _sectionCard(
                title: _hasActiveFilters
                    ? 'Student Accounts (${filteredStudents.length} of ${allStudents.length})'
                    : 'Student Accounts (${allStudents.length})',
                subtitle: 'Filter by year level, section, or subject, review login activity, or manage accounts.',
                trailing: SizedBox(
                  width: 240,
                  height: 36,
                  child: TextField(
                    onChanged: (v) => setState(() {
                      _studentQuery = v;
                      _studentPage = 0;
                    }),
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search name, ID, email...',
                      prefixIcon: const Icon(Icons.search, size: 16),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStudentFilterBar(
                      sectionNames: sectionNames,
                      subjectCodes: subjectCodes,
                      activeSectionFilter: activeSectionFilter,
                      activeSubjectFilter: activeSubjectFilter,
                    ),
                    const SizedBox(height: 14),
                    _buildStudentList(context, filteredStudents, isMobile),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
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
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          child,
        ],
      ),
    );
  }

  Widget _teacherRow(BuildContext context, Teacher teacher) {
    final isSelfAdmin = teacher.email.toLowerCase() == kSuperAdminEmail;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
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
              Text(
                teacher.name,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
              Text(
                '${teacher.email} · ${teacher.courseIds.length} assigned subject(s)',
                style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
              ),
            ],
          ),
          if (isSelfAdmin)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Super Admin',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF9E0B0F),
                ),
              ),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: teacher.role == 'program_head' ? 'program_head' : 'teacher',
                      isDense: true,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'teacher', child: Text('Teacher')),
                        DropdownMenuItem(value: 'program_head', child: Text('Program Head')),
                      ],
                      onChanged: (newRole) {
                        if (newRole != null && newRole != teacher.role) {
                          widget.state.updateTeacherRole(teacher.id, newRole);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Remove faculty account',
                  icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                  onPressed: () => _confirmDelete(
                    context,
                    title: 'Remove ${teacher.name}?',
                    message: 'This removes their faculty profile from the system.',
                    onConfirm: () => widget.state.deleteTeacherAccount(teacher.id),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStudentFilterBar({
    required List<String> sectionNames,
    required List<String> subjectCodes,
    required String activeSectionFilter,
    required String activeSubjectFilter,
  }) {
    Widget filterDropdown({
      required String value,
      required List<DropdownMenuItem<String>> items,
      required ValueChanged<String?> onChanged,
    }) {
      return Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isDense: true,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0F172A),
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        filterDropdown(
          value: _yearFilter,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Years')),
            DropdownMenuItem(value: '1', child: Text('1st Year')),
            DropdownMenuItem(value: '2', child: Text('2nd Year')),
            DropdownMenuItem(value: '3', child: Text('3rd Year')),
            DropdownMenuItem(value: '4', child: Text('4th Year')),
            DropdownMenuItem(value: 'unassigned', child: Text('Unassigned')),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _yearFilter = v;
              _studentPage = 0;
            });
          },
        ),
        filterDropdown(
          value: activeSectionFilter,
          items: [
            const DropdownMenuItem(value: 'all', child: Text('All Sections')),
            const DropdownMenuItem(value: 'unenrolled', child: Text('Unenrolled (0 classes)')),
            for (final sec in sectionNames)
              DropdownMenuItem(value: sec, child: Text('Section $sec')),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _sectionFilter = v;
              _studentPage = 0;
            });
          },
        ),
        if (subjectCodes.isNotEmpty)
          filterDropdown(
            value: activeSubjectFilter,
            items: [
              const DropdownMenuItem(value: 'all', child: Text('All Subjects')),
              for (final code in subjectCodes)
                DropdownMenuItem(value: code, child: Text(code)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _subjectFilter = v;
                _studentPage = 0;
              });
            },
          ),
        if (_yearFilter != 'all' || activeSectionFilter != 'all' || activeSubjectFilter != 'all')
          TextButton.icon(
            onPressed: () => setState(() {
              _yearFilter = 'all';
              _sectionFilter = 'all';
              _subjectFilter = 'all';
              _studentPage = 0;
            }),
            icon: const Icon(Icons.close, size: 14),
            label: const Text('Clear filters'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF9E0B0F),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }

  Widget _buildStudentList(
    BuildContext context,
    List<Student> filteredStudents,
    bool isMobile,
  ) {
    if (filteredStudents.isEmpty) {
      return Text(
        'No matching student accounts.',
        style: GoogleFonts.inter(color: const Color(0xFF64748B)),
      );
    }

    final slice = paginateItems(filteredStudents, _studentPage, _studentsPerPage);
    final sections = widget.state.sections;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile)
          ...slice.items.map((s) => _studentMobileCard(context, s, sections))
        else
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _studentTableHeader(),
                for (int i = 0; i < slice.items.length; i++)
                  _studentTableRow(
                    context,
                    slice.items[i],
                    sections,
                    rowNumber: slice.startIndex + i + 1,
                    isLast: i == slice.items.length - 1,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _paginationBar(
          start: slice.startIndex + 1,
          end: slice.endIndex,
          total: filteredStudents.length,
          page: slice.page,
          totalPages: slice.totalPages,
        ),
      ],
    );
  }

  Widget _studentTableHeader() {
    final headerStyle = GoogleFonts.inter(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: const Color(0xFF64748B),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          SizedBox(width: 36, child: Text('#', style: headerStyle)),
          Expanded(flex: 3, child: Text('STUDENT', style: headerStyle)),
          SizedBox(width: 132, child: Text('STUDENT ID', style: headerStyle)),
          SizedBox(width: 96, child: Text('TOTAL HRS', style: headerStyle)),
          SizedBox(width: 140, child: Text('LAST LOGIN', style: headerStyle)),
          SizedBox(width: 210, child: Text('SECTION', style: headerStyle)),
          SizedBox(
            width: 52,
            child: Text('ACTION', textAlign: TextAlign.center, style: headerStyle),
          ),
        ],
      ),
    );
  }

  Widget _studentTableRow(
    BuildContext context,
    Student student,
    List<Section> sections, {
    required int rowNumber,
    required bool isLast,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: rowNumber.isEven ? const Color(0xFFFCFDFF) : Colors.white,
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '$rowNumber',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
          ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    student.email.isNotEmpty ? student.email : 'No email recorded',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 132,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                student.studentId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF334155),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                formatLoginHours(student.totalLoginSeconds),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: student.totalLoginSeconds > 0
                      ? const Color(0xFF0F172A)
                      : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 140,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Tooltip(
                message: student.lastLoginAt == null
                    ? 'No login recorded yet'
                    : formatDateTime(student.lastLoginAt!.toLocal()),
                child: Text(
                  formatLastLogin(student.lastLoginAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: student.lastLoginAt != null
                        ? const Color(0xFF475569)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 210,
            child: _sectionDropdown(context, student, sections),
          ),
          SizedBox(
            width: 92,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _resetEmailButton(context, student),
                _deleteStudentButton(context, student),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _studentMobileCard(
    BuildContext context,
    Student student,
    List<Section> sections,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '${student.studentId} · ${student.email.isNotEmpty ? student.email : 'No email recorded'}',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total: ${formatLoginHours(student.totalLoginSeconds)} · Last login: ${formatLastLogin(student.lastLoginAt)}',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF627188)),
                    ),
                  ],
                ),
              ),
              _resetEmailButton(context, student),
              _deleteStudentButton(context, student),
            ],
          ),
          if (sections.isNotEmpty) ...[
            const SizedBox(height: 8),
            _sectionDropdown(context, student, sections),
          ],
        ],
      ),
    );
  }

  String _sectionLabel(Section sec) {
    final courses = widget.state.allCourses.where((c) => c.id == sec.courseId);
    final subjectCode = courses.isNotEmpty
        ? courses.first.subject.split(':').first.trim()
        : sec.courseId.toUpperCase();
    final codeSuffix = sec.inviteCode.trim().isNotEmpty ? ' (${sec.inviteCode.trim()})' : '';
    return '$subjectCode · ${sec.name}$codeSuffix';
  }

  Widget _sectionDropdown(BuildContext context, Student student, List<Section> sections) {
    if (sections.isEmpty) {
      return Text(
        'No sections',
        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
      );
    }
    final enrolledIds = widget.state.enrolledSectionIdsFor(student.studentId);
    final enrolledSections = sections.where((s) => enrolledIds.contains(s.id)).toList();
    final hasAny = enrolledSections.isNotEmpty;
    final summary = !hasAny
        ? '0 classes · + Enroll'
        : enrolledSections.length == 1
            ? _sectionLabel(enrolledSections.first)
            : '${_sectionLabel(enrolledSections.first)} (+${enrolledSections.length - 1})';

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: hasAny ? Colors.white : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: hasAny ? const Color(0xFFCBD5E1) : const Color(0xFFFCD34D),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: null,
          hint: Text(
            summary,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: hasAny ? const Color(0xFF0F172A) : const Color(0xFFB45309),
            ),
          ),
          isDense: true,
          isExpanded: true,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF0F172A),
          ),
          items: sections.map((sec) {
            final isEnrolled = enrolledIds.contains(sec.id);
            return DropdownMenuItem(
              value: sec.id,
              child: Text(
                '${isEnrolled ? '✓' : '+'} ${_sectionLabel(sec)}',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: isEnrolled ? FontWeight.w700 : FontWeight.w500,
                  color: isEnrolled ? const Color(0xFF059669) : const Color(0xFF0F172A),
                ),
              ),
            );
          }).toList(),
          onChanged: (secId) async {
            if (secId == null || enrolledIds.contains(secId)) return;
            final ok = await widget.state.moveStudentToSection(student.studentId, secId);
            if (!context.mounted) return;
            final sec = sections.firstWhere((s) => s.id == secId);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ok
                      ? 'Enrolled ${student.name} in ${_sectionLabel(sec)}.'
                      : 'Could not enroll ${student.name}. Please try again.',
                ),
                backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Frees a mis-claimed Student ID so the correct Google account can link it.
  Widget _resetEmailButton(BuildContext context, Student student) {
    if (student.email.trim().isEmpty) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Reset linked email (wrong Google account)',
      icon: const Icon(Icons.link_off, color: Color(0xFFB45309), size: 20),
      onPressed: () => _confirmDelete(
        context,
        title: 'Unlink ${student.email}?',
        message: 'Student ${student.studentId} becomes claimable again by the correct Google account.',
        onConfirm: () => widget.state.resetStudentEmailBinding(student.studentId),
      ),
    );
  }

  Widget _deleteStudentButton(BuildContext context, Student student) {
    return IconButton(
      tooltip: 'Remove student account',
      icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
      onPressed: () => _confirmDelete(
        context,
        title: 'Remove ${student.name}?',
        message: 'This removes the student profile and their grade records.',
        onConfirm: () => widget.state.deleteStudentAccount(student.studentId),
      ),
    );
  }

  Widget _paginationBar({
    required int start,
    required int end,
    required int total,
    required int page,
    required int totalPages,
  }) {
    final canPrev = page > 0;
    final canNext = page < totalPages - 1;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Showing $start–$end of $total students',
          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: canPrev ? () => setState(() => _studentPage = page - 1) : null,
              icon: const Icon(Icons.chevron_left, size: 16),
              label: const Text('Previous'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, 32),
                textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Page ${page + 1} of $totalPages',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF334155),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: canNext ? () => setState(() => _studentPage = page + 1) : null,
              icon: const Icon(Icons.chevron_right, size: 16),
              iconAlignment: IconAlignment.end,
              label: const Text('Next'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, 32),
                textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _confirmDelete(
    BuildContext context, {
    required String title,
    required String message,
    required Future<void> Function() onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(title, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
        content: Text(message, style: GoogleFonts.inter(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await onConfirm();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showChangeTermDialog(BuildContext context) {
    final semCtrl = TextEditingController(text: widget.state.currentSemester);
    final yearCtrl = TextEditingController(text: widget.state.currentSchoolYear);
    bool busy = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(
                'Confirm Term Rollover',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All currently active courses will be archived (keeping lessons, quizzes, activities, and historical grades). Program Head can then post versions for the new term.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: semCtrl,
                      decoration: InputDecoration(
                        labelText: 'New Semester',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: yearCtrl,
                      decoration: InputDecoration(
                        labelText: 'School Year',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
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
                          final sem = semCtrl.text.trim();
                          final yr = yearCtrl.text.trim();
                          if (sem.isEmpty || yr.isEmpty) return;
                          setDialogState(() => busy = true);
                          final count = await widget.state.changeSchoolTerm(sem, yr);
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Switched term to $sem $yr · archived $count course(s).'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF9E0B0F),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(busy ? 'Switching...' : 'Confirm & Archive'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
