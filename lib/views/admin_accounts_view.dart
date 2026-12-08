import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';

class AdminAccountsView extends StatefulWidget {
  final AppStateController state;

  const AdminAccountsView({Key? key, required this.state}) : super(key: key);

  @override
  State<AdminAccountsView> createState() => _AdminAccountsViewState();
}

class _AdminAccountsViewState extends State<AdminAccountsView> {
  String _studentQuery = '';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final teachers = state.teachers;
        final allStudents = state.allStudents;
        final q = _studentQuery.trim().toLowerCase();
        final filteredStudents = q.isEmpty
            ? allStudents
            : allStudents
                .where((s) =>
                    s.name.toLowerCase().contains(q) ||
                    s.studentId.toLowerCase().contains(q) ||
                    s.email.toLowerCase().contains(q))
                .toList();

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
                        style: GoogleFonts.outfit(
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
                          color: const Color(0xFFF3E8FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFD8B4FE)),
                        ),
                        child: Text(
                          'Active Term: ${state.currentTermLabel}',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF6B21A8),
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showChangeTermDialog(context),
                        icon: const Icon(Icons.swap_horiz, size: 16),
                        label: const Text('Change School Term'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6B21A8),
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
                title: 'Student Accounts (${allStudents.length})',
                subtitle: 'Search enrolled students, reassign their section, or remove accounts.',
                trailing: SizedBox(
                  width: 240,
                  height: 36,
                  child: TextField(
                    onChanged: (v) => setState(() => _studentQuery = v),
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search name, ID, email...',
                      prefixIcon: const Icon(Icons.search, size: 16),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                child: filteredStudents.isEmpty
                    ? Text(
                        'No matching student accounts.',
                        style: GoogleFonts.inter(color: const Color(0xFF64748B)),
                      )
                    : Column(
                        children: filteredStudents.map((s) => _studentRow(context, s)).toList(),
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
                    title,
                    style: GoogleFonts.outfit(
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
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          child,
        ],
      ),
    );
  }

  Widget _teacherRow(BuildContext context, Teacher teacher) {
    final isSelfAdmin = teacher.email.toLowerCase() == kSuperAdminEmail;
    return Container(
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
                color: const Color(0xFFF3E8FF),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Super Admin',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF6B21A8),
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

  Widget _studentRow(BuildContext context, Student student) {
    final sections = widget.state.sections;
    final hasSection = sections.any((s) => s.id == student.sectionId);

    return Container(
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
                '${student.name} (${student.studentId})',
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
              Text(
                student.email.isNotEmpty ? student.email : 'No email recorded',
                style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sections.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: hasSection ? student.sectionId : null,
                      hint: Text('Assign section', style: GoogleFonts.inter(fontSize: 12)),
                      isDense: true,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                      items: sections
                          .map((sec) => DropdownMenuItem(
                                value: sec.id,
                                child: Text('${sec.courseId.toUpperCase()} · ${sec.name}'),
                              ))
                          .toList(),
                      onChanged: (secId) {
                        if (secId != null) {
                          widget.state.moveStudentToSection(student.studentId, secId);
                        }
                      },
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove student account',
                icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                onPressed: () => _confirmDelete(
                  context,
                  title: 'Remove ${student.name}?',
                  message: 'This removes the student profile and their grade records.',
                  onConfirm: () => widget.state.deleteStudentAccount(student.studentId),
                ),
              ),
            ],
          ),
        ],
      ),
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
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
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
                'Change School Term',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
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
                                backgroundColor: const Color(0xFF0D9488),
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6B21A8),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(busy ? 'Switching...' : 'Archive & Switch Term'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
