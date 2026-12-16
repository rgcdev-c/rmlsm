import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import '../widgets/schedule_picker.dart';

class FacultyMonitorView extends StatelessWidget {
  final AppStateController state;
  final Function(String) onNavigate;

  const FacultyMonitorView({
    Key? key,
    required this.state,
    required this.onNavigate,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final teachers = state.teachers;
        final allCourses = state.allCourses;

        final isMobile = MediaQuery.sizeOf(context).width < 640;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                        state.isReadOnlyMonitor
                            ? 'Read-only oversight across all faculty, class records, and quizzes.'
                            : 'Monitor all faculty, inspect class records, and manage Program Head roles.',
                        style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Faculty Directory',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _statPill(Icons.calendar_today_outlined, state.currentTermLabel),
                      _statPill(Icons.people_outline, '${teachers.length} Faculty'),
                      _statPill(Icons.menu_book_outlined, '${allCourses.length} Courses'),
                      if (state.isProgramHead || state.isSuperAdmin)
                        ElevatedButton.icon(
                          onPressed: () => _showAddTeacherDialog(context),
                          icon: const Icon(Icons.person_add_outlined, size: 16),
                          label: const Text('Pre-Register Professor'),
                        ),
                      if (state.isSuperAdmin)
                        OutlinedButton.icon(
                          onPressed: () => _showChangeTermDialog(context),
                          icon: const Icon(Icons.swap_horiz, size: 16),
                          label: const Text('Change School Term'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF9E0B0F),
                            side: const BorderSide(color: Color(0xFF9E0B0F)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (state.courseChangeNotifications.isNotEmpty) ...[
                const SizedBox(height: 16),
                _changeNotificationsCard(),
              ],
              if (state.isProgramHead || state.isSuperAdmin) ...[
                const SizedBox(height: 16),
                _submissionTracker(),
              ],
              const SizedBox(height: 20),
              if (teachers.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'No faculty accounts found yet.',
                    style: GoogleFonts.inter(color: const Color(0xFF64748B)),
                  ),
                )
              else
                ...teachers.map((teacher) {
                  final ownedCourses = allCourses
                      .where((c) => teacher.courseIds.contains(c.id))
                      .toList();
                  return _teacherCard(context, teacher, ownedCourses,
                      initiallyExpanded: teachers.length == 1);
                }),
            ],
          ),
        );
      },
    );
  }

  /// Program Head tracker: every section's LEC/LAB sheet status for both periods,
  /// with the approve/reopen action for whatever has been submitted.
  Widget _submissionTracker() {
    final rows = <Widget>[];
    for (final sec in state.sections) {
      final course = state.allCourses.where((c) => c.id == sec.courseId);
      if (course.isEmpty) continue;
      final hasLab = course.first.schedule.contains('LAB:');
      for (final isLab in hasLab ? const [false, true] : const [false]) {
        for (final period in const [GradingPeriod.midterm, GradingPeriod.finalPeriod]) {
          final approval = state.sheetApprovalFor(sec.id, period, isLab: isLab);
          if (approval.submittedBy.isEmpty && approval.status == 'draft') continue;
          final (String label, Color bg, Color fg) = switch (approval.status) {
            'approved' => ('Approved & Locked', const Color(0xFFECFDF5), const Color(0xFF065F46)),
            'submitted' => ('Submitted', const Color(0xFFEFF6FF), const Color(0xFF1E40AF)),
            'reopen_requested' => ('Reopen requested', const Color(0xFFFFFBEB), const Color(0xFF92400E)),
            _ => ('Draft', const Color(0xFFF1F5F9), const Color(0xFF475569)),
          };
          rows.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${sec.name} · ${isLab ? 'LAB' : 'LEC'} · '
                  '${period == GradingPeriod.midterm ? 'Midterm' : 'Final Term'}',
                  style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration:
                      BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                  child: Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
                ),
                Text(
                  approval.approvedBy.isNotEmpty
                      ? 'by ${approval.approvedBy}'
                      : approval.submittedBy,
                  style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                ),
                if (approval.status == 'submitted' || approval.status == 'reopen_requested')
                  OutlinedButton(
                    onPressed: () => state.approveGradeSheet(sec.id, period, isLab: isLab),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      foregroundColor: const Color(0xFF065F46),
                      side: const BorderSide(color: Color(0xFFA7F3D0)),
                    ),
                    child: const Text('Approve & Lock',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                if (approval.isApproved)
                  OutlinedButton(
                    onPressed: () => state.reopenGradeSheet(sec.id, period, isLab: isLab),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      foregroundColor: const Color(0xFF475569),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: const Text('Reopen',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ));
        }
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Grade Sheet Submissions',
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 15, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A))),
          const SizedBox(height: 4),
          Text('Draft → Submitted → Approved & Locked across every section.',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
          const Divider(height: 20),
          ...rows,
        ],
      ),
    );
  }

  void _showAddTeacherDialog(BuildContext context) {    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    String selectedRole = 'teacher';
    String? error;
    bool saving = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('Pre-Register Professor'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Enter the professor\'s Google / GRC email. When they click Sign in with Google, they will automatically get their assigned role and classes.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  enabled: !saving,
                  decoration: const InputDecoration(labelText: 'Full Name (e.g., Prof. Juan Dela Cruz)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  enabled: !saving,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Google / GRC Email (e.g., jdelacruz@grc.edu.ph)'),
                ),
                if (state.isSuperAdmin) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: const [
                      DropdownMenuItem(value: 'teacher', child: Text('Teacher')),
                      DropdownMenuItem(value: 'program_head', child: Text('Program Head')),
                    ],
                    onChanged: saving
                        ? null
                        : (v) {
                            if (v != null) setDialogState(() => selectedRole = v);
                          },
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      final err = await state.addTeacherAccount(
                        name: nameCtrl.text,
                        email: emailCtrl.text,
                        role: selectedRole,
                      );
                      if (err != null) {
                        setDialogState(() {
                          saving = false;
                          error = err;
                        });
                        return;
                      }
                      if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added ${nameCtrl.text.trim()} (${emailCtrl.text.trim().toLowerCase()}).'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Pre-Register Account'),
            ),
          ],
        ),
      ),
    ).then((_) {
      Future.delayed(const Duration(milliseconds: 300), () {
        nameCtrl.dispose();
        emailCtrl.dispose();
      });
    });
  }

  Widget _statPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF9E0B0F)),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _teacherCard(BuildContext context, Teacher teacher, List<Course> ownedCourses,
      {bool initiallyExpanded = false}) {
    final isTargetSuperAdmin = teacher.email.toLowerCase() == kSuperAdminEmail;
    final canEditRole = state.isSuperAdmin && !isTargetSuperAdmin;

    return Container(
      key: ValueKey(teacher.id),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        collapsedShape: const Border(),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        tilePadding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        title: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF9E0B0F),
                    child: Text(
                      teacher.name.isNotEmpty ? teacher.name[0].toUpperCase() : 'T',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        teacher.name,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        teacher.email,
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (state.isProgramHead || state.isSuperAdmin)
                    OutlinedButton.icon(
                      onPressed: () => _showAssignSubjectsDialog(context, teacher),
                      icon: const Icon(Icons.assignment_ind_outlined, size: 15),
                      label: const Text('Assign Subject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF9E0B0F),
                        side: const BorderSide(color: Color(0xFF9E0B0F)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  if (canEditRole)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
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
                            DropdownMenuItem(value: 'teacher', child: Text('Role: Teacher')),
                            DropdownMenuItem(value: 'program_head', child: Text('Role: Program Head')),
                          ],
                          onChanged: (newRole) {
                            if (newRole != null && newRole != teacher.role) {
                              state.updateTeacherRole(teacher.id, newRole);
                            }
                          },
                        ),
                      ),
                    )
                  else
                    _roleBadge(isTargetSuperAdmin ? 'super_admin' : teacher.role),
                ],
              ),
            ],
          ),
        children: [
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          if (ownedCourses.isEmpty)
            Text(
              'No courses assigned yet.',
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF94A3B8)),
            )
          else
            ..._subjectGroups(context, ownedCourses),
        ],
      ),
    );
  }

  Widget _changeNotificationsCard() {
    final notes = state.courseChangeNotifications.take(4).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_outlined, size: 18, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recent Teacher Course Content Changes (${state.courseChangeNotifications.length})',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF92400E),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => onNavigate('audit-log'),
                child: Text(
                  'View All',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...notes.map((n) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• [${n.category}] ${n.actor}: ${n.description} (${n.timestamp})',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF78350F)),
                ),
              )),
        ],
      ),
    );
  }

  void _showChangeTermDialog(BuildContext context) {
    final semCtrl = TextEditingController(text: state.currentSemester);
    final yearCtrl = TextEditingController(text: state.currentSchoolYear);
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
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All currently active courses will be archived (keeping their lessons, quizzes, activities, and historical grades). Program Head can then pick which course version to post for the new term.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: semCtrl,
                      decoration: InputDecoration(
                        labelText: 'New Semester',
                        hintText: 'e.g. 2nd Semester',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: yearCtrl,
                      decoration: InputDecoration(
                        labelText: 'School Year',
                        hintText: 'e.g. 2026-2027',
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
                          final count = await state.changeSchoolTerm(sem, yr);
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
                  child: Text(busy ? 'Switching...' : 'Archive & Switch Term'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAssignSubjectsDialog(BuildContext context, Teacher teacher) {
    final currentAssigned = teacher.courseIds.toSet();
    final selectedToKeepOrAdd = Set<String>.from(currentAssigned);
    final scheduleCtrl = TextEditingController();
    final courses = state.allCourses;
    bool busy = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Text(
                'Assign Subject Version · ${teacher.name}',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SizedBox(
                  width: double.maxFinite,
                  child: courses.isEmpty
                    ? Text(
                        'No subjects exist yet. Create a course first.',
                        style: GoogleFonts.inter(color: const Color(0xFF64748B)),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Active term: ${state.currentTermLabel}. Selecting an archived/past version will clone its lessons, quizzes, and activities into the new term as the next version.',
                              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                            ),
                            const SizedBox(height: 10),
                            ...courses.map((course) {
                              final checked = selectedToKeepOrAdd.contains(course.id);
                              final conflictTeacher = state.findAssignmentConflict(teacher.id, course);
                              final hasConflict = conflictTeacher != null && !checked;
                              final isCurrentTermActive = !course.isArchived &&
                                  course.semester == state.currentSemester &&
                                  course.schoolYear == state.currentSchoolYear;
                              return CheckboxListTile(
                                value: checked,
                                activeColor: const Color(0xFF9E0B0F),
                                contentPadding: EdgeInsets.zero,
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${course.subject} (${course.versionLabel})',
                                        style: GoogleFonts.inter(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: hasConflict ? const Color(0xFF94A3B8) : null,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: hasConflict
                                            ? const Color(0xFFFFF1F2)
                                            : (isCurrentTermActive
                                                ? const Color(0xFFECFDF5)
                                                : const Color(0xFFF1F5F9)),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        hasConflict
                                            ? 'Conflict · ${conflictTeacher.name}'
                                            : (course.isArchived
                                                ? 'Archived · Clone to ${state.currentTermLabel}'
                                                : (isCurrentTermActive ? 'Active' : 'Past Term')),
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: hasConflict
                                              ? const Color(0xFFBE123C)
                                              : (isCurrentTermActive
                                                  ? const Color(0xFF047857)
                                                  : const Color(0xFF64748B)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  'By ${state.courseAuthorLabel(course.id)} · ${course.semester} ${course.schoolYear} · ${course.schedule}',
                                  style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                                ),
                                onChanged: (busy || (hasConflict && scheduleCtrl.text.trim().isEmpty))
                                    ? null
                                    : (v) {
                                        setDialogState(() {
                                          if (v == true) {
                                            selectedToKeepOrAdd.add(course.id);
                                          } else {
                                            selectedToKeepOrAdd.remove(course.id);
                                          }
                                        });
                                      },
                              );
                            }),
                            const SizedBox(height: 10),
                            TextField(
                              controller: scheduleCtrl,
                              onChanged: (_) => setDialogState(() {}),
                              style: GoogleFonts.inter(fontSize: 12.5),
                              decoration: InputDecoration(
                                labelText: 'New Class Schedule (optional)',
                                hintText: 'e.g. TTh 1:00 PM - 2:30 PM (to clone a version to a new time)',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                          final directIds = <String>[];
                          final toCloneIds = <String>[];

                          final customSched = scheduleCtrl.text.trim();
                          for (final cid in selectedToKeepOrAdd) {
                            final c = courses.firstWhere((x) => x.id == cid);
                            final isNewlyPicked = !currentAssigned.contains(cid);
                            final needsClone = isNewlyPicked &&
                                (c.isArchived ||
                                    c.semester != state.currentSemester ||
                                    c.schoolYear != state.currentSchoolYear ||
                                    customSched.isNotEmpty);
                            if (needsClone) {
                              toCloneIds.add(cid);
                            } else {
                              directIds.add(cid);
                            }
                          }

                          final err = await state.setTeacherCourses(teacher.id, directIds);
                          if (err != null) {
                            setDialogState(() => busy = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(err), backgroundColor: Colors.red),
                              );
                            }
                            return;
                          }
                          for (final srcId in toCloneIds) {
                            final res = await state.postCourseVersionForTeacher(
                              teacherId: teacher.id,
                              sourceCourseId: srcId,
                              scheduleOverride: customSched.isNotEmpty ? customSched : null,
                            );
                            if (res.error != null) {
                              setDialogState(() => busy = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(res.error!), backgroundColor: Colors.red),
                                );
                              }
                              return;
                            }
                          }
                          if (dialogContext.mounted) Navigator.pop(dialogContext);
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF9E0B0F),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(busy ? 'Posting...' : 'Post & Save Assignment'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _roleBadge(String role) {
    final (label, bg, fg) = switch (role) {
      'super_admin' => ('Super Admin', const Color(0xFFFEF2F2), const Color(0xFF9E0B0F)),
      'program_head' => ('Program Head', const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      _ => ('Teacher', const Color(0xFFFEF2F2), const Color(0xFF7F1D1D)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  // One accordion per subject: versions stay inside, all their sections show as labels in the header.
  List<Widget> _subjectGroups(BuildContext context, List<Course> courses) {
    final bySubject = <String, List<Course>>{};
    for (final c in courses) {
      bySubject.putIfAbsent(c.subject, () => []).add(c);
    }
    return bySubject.entries.map((entry) {
      final versions = entry.value;
      final sections = [
        for (final c in versions)
          ...state.sections.where((s) => s.courseId == c.id),
      ];
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: ExpansionTile(
          initiallyExpanded: bySubject.length == 1,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          title: Text(
            entry.key,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          subtitle: sections.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: sections
                        .map((sec) => ActionChip(
                              label: Text(
                                sec.name,
                                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: const Color(0xFFF8FAFC),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              onPressed: () {
                                state.setActiveSection(sec.id);
                                onNavigate('gradebook');
                              },
                            ))
                        .toList(),
                  ),
                ),
          children: [
            for (final c in versions) _courseRow(context, c, showSections: false),
          ],
        ),
      );
    }).toList();
  }

  Widget _courseRow(BuildContext context, Course course, {bool showDeploy = false, bool showSections = true}) {
    final courseSections = state.sections.where((s) => s.courseId == course.id).toList();
    // enrolledStudentIds is legacy and stays empty on the section-enrollment path; count by section like Courses/Dashboard.
    final studentCount = state.studentCountForSections(courseSections.map((s) => s.id));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                    '${course.subject} (${course.versionLabel})${course.isArchived ? ' · ARCHIVED' : ''}',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: course.isArchived ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    '${courseSections.length} sections · $studentCount students · ${course.semester} ${course.schoolYear} · ${course.schedule}',
                    style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (showDeploy && (state.isProgramHead || state.isSuperAdmin))
                    ElevatedButton.icon(
                      onPressed: () => showDeployToTeachersDialog(context, state, course),
                      icon: const Icon(Icons.send_outlined, size: 15),
                      label: const Text('Deploy to Teachers'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () {
                      state.setActiveCourse(course.id);
                      onNavigate('gradebook');
                    },
                    icon: const Icon(Icons.table_chart_outlined, size: 15),
                    label: const Text('Grade Sheet'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF9E0B0F),
                      side: const BorderSide(color: Color(0xFF9E0B0F)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      state.setActiveCourse(course.id);
                      onNavigate('activities');
                    },
                    icon: const Icon(Icons.quiz_outlined, size: 15),
                    label: const Text('Classwork & Quizzes'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF475569),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (showSections && courseSections.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Sections:',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                ),
                ...courseSections.map((sec) => ActionChip(
                      label: Text(
                        sec.name,
                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      onPressed: () {
                        state.setActiveSection(sec.id);
                        onNavigate('gradebook');
                      },
                    )),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

void showDeployToTeachersDialog(
  BuildContext context,
  AppStateController state,
  Course sourceCourse, {
  bool defaultHasLab = false,
}) {
  final teachers = state.teachers;
  final selectedIds = <String>{};
  var nextSectionNum = 301;
  ({TextEditingController section, TextEditingController schedId, SchedulePickerValue schedule}) newSlot() => (
        section: TextEditingController(text: '${nextSectionNum++}'),
        schedId: TextEditingController(),
        schedule: SchedulePickerValue(hasLab: defaultHasLab),
      );
    final slotsByTeacher = <String, List<({TextEditingController section, TextEditingController schedId, SchedulePickerValue schedule})>>{
      for (final t in teachers) t.id: [newSlot()],
    };
    String? deployError;
    bool isDeploying = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final totalSections = selectedIds.fold<int>(
            0,
            (sum, tid) => sum + (slotsByTeacher[tid]?.length ?? 0),
          );
          return AlertDialog(
            title: Text('Deploy "${sourceCourse.subject}"'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pick 1 or more teachers, add as many sections as they handle, and set each section\'s 5-digit Sched ID (students enroll with it) and LEC / LAB schedule. Every section gets the same lessons, classwork, and quizzes for ${state.currentTermLabel}.',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                    ),
                    const SizedBox(height: 14),
                    if (teachers.isEmpty)
                      const Text('No teacher accounts found yet.')
                    else
                      ...teachers.map((teacher) {
                        final checked = selectedIds.contains(teacher.id);
                        final slots = slotsByTeacher[teacher.id]!;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: checked ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: checked ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CheckboxListTile(
                                value: checked,
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  teacher.name,
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  teacher.email,
                                  style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                                ),
                                onChanged: isDeploying
                                    ? null
                                    : (val) => setDialogState(() {
                                          if (val == true) {
                                            selectedIds.add(teacher.id);
                                          } else {
                                            selectedIds.remove(teacher.id);
                                          }
                                          deployError = null;
                                        }),
                              ),
                              if (checked) ...[
                                for (var i = 0; i < slots.length; i++) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: slots[i].section,
                                                enabled: !isDeploying,
                                                decoration: InputDecoration(
                                                  labelText: 'Section ${i + 1} (e.g., 301)',
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: TextField(
                                                controller: slots[i].schedId,
                                                enabled: !isDeploying,
                                                keyboardType: TextInputType.number,
                                                inputFormatters: [
                                                  FilteringTextInputFormatter.digitsOnly,
                                                  LengthLimitingTextInputFormatter(5),
                                                ],
                                                decoration: const InputDecoration(
                                                  labelText: 'Sched ID (5 numbers)',
                                                  hintText: 'e.g. 12345',
                                                ),
                                              ),
                                            ),
                                            if (slots.length > 1) ...[
                                              const SizedBox(width: 6),
                                              IconButton(
                                                tooltip: 'Remove section',
                                                icon: const Icon(Icons.close, size: 18, color: Color(0xFF64748B)),
                                                onPressed: isDeploying
                                                    ? null
                                                    : () => setDialogState(() {
                                                          final removed = slots.removeAt(i);
                                                          removed.section.dispose();
                                                          removed.schedId.dispose();
                                                          deployError = null;
                                                        }),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        SchedulePickerWidget(
                                          value: slots[i].schedule,
                                          enabled: !isDeploying,
                                          onChanged: () => setDialogState(() => deployError = null),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                TextButton.icon(
                                  onPressed: isDeploying
                                      ? null
                                      : () => setDialogState(() {
                                            slots.add(newSlot());
                                            deployError = null;
                                          }),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Add another section'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFF9E0B0F),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  ),
                                ),
                              ],
                            ],
                          ),
                            ),
                          ),
                        );
                      }),
                    if (deployError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        deployError!,
                        style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isDeploying ? null : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: (totalSections == 0 || isDeploying)
                    ? null
                    : () async {
                        final assignments = <({String teacherId, String sectionName, String schedule, String schedId})>[];
                        final usedIds = <String>{};
                        for (final tid in selectedIds) {
                          final teacher = teachers.firstWhere((t) => t.id == tid);
                          for (final slot in slotsByTeacher[tid]!) {
                            final sec = slot.section.text.trim();
                            if (sec.isEmpty) {
                              setDialogState(() => deployError = 'Enter a section name for ${teacher.name}.');
                              return;
                            }
                            final idErr = state.validateSchedId(slot.schedId.text);
                            if (idErr != null || !usedIds.add(slot.schedId.text.trim())) {
                              setDialogState(() => deployError =
                                  '${teacher.name} (Sec $sec): ${idErr ?? 'Sched ID ${slot.schedId.text.trim()} is entered twice.'}');
                              return;
                            }
                            final err = slot.schedule.validate();
                            if (err != null) {
                              setDialogState(() => deployError = '${teacher.name} (Sec $sec): $err');
                              return;
                            }
                            assignments.add((
                              teacherId: tid,
                              sectionName: sec,
                              schedule: slot.schedule.format(),
                              schedId: slot.schedId.text.trim(),
                            ));
                          }
                        }
                        setDialogState(() => isDeploying = true);
                        final res = await state.deployCourseTemplateToTeachers(
                          sourceCourseId: sourceCourse.id,
                          assignments: assignments,
                        );
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                        if (context.mounted) {
                          final msg = res.errors.isEmpty
                              ? 'Deployed "${sourceCourse.subject}" to ${res.deployed} section${res.deployed == 1 ? '' : 's'}!'
                              : 'Deployed ${res.deployed}; errors: ${res.errors.join('; ')}';
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(msg),
                              backgroundColor:
                                  res.errors.isEmpty ? const Color(0xFF9E0B0F) : Colors.orange,
                            ),
                          );
                        }
                      },
                icon: isDeploying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_outlined, size: 16),
                label: Text(
                  isDeploying
                      ? 'Deploying...'
                      : 'Deploy $totalSections Section${totalSections == 1 ? '' : 's'}',
                ),
              ),
            ],
          );
        },
      ),
    ).then((_) {
      Future.delayed(const Duration(milliseconds: 300), () {
        for (final slots in slotsByTeacher.values) {
          for (final s in slots) {
            s.section.dispose();
            s.schedId.dispose();
          }
        }
      });
    });
  }
