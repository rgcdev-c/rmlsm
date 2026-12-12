import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/load_assignment_parser.dart';
import '../widgets/schedule_picker.dart';

class CoursesView extends StatefulWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const CoursesView({Key? key, required this.onNavigate, required this.state}) : super(key: key);

  @override
  State<CoursesView> createState() => _CoursesViewState();
}

class _CoursesViewState extends State<CoursesView> {
  final _inviteCodeController = TextEditingController();
  bool _isSubmittingCode = false;
  int _activeTab = 0; // 0: Active, 1: Archived

  @override
  void dispose() {
    _inviteCodeController.dispose();
    super.dispose();
  }

  /// Renames the subject shown on the course card the teacher owns.
  void _showRenameSubjectDialog(Course course) {
    final ctrl = TextEditingController(text: course.subject);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Rename Subject',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Subject title',
            helperText: 'Include the code, e.g. "ADVMOB: Advanced Mobile Computing".',
          ),
          onSubmitted: (value) {
            widget.state.updateCourseSubject(course.id, value);
            Navigator.of(dialogContext).pop();
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () {
              widget.state.updateCourseSubject(course.id, ctrl.text);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).then((_) => ctrl.dispose());
  }

  Future<void> _handleArchiveCourse(Course course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Archive Course',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        content: Text(
          'Are you sure you want to archive "${course.subject}"? This will hide it from the active course list, but it can still be accessed and restored from the Archived tab.',
          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Archive'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.state.archiveCourse(course.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Course "${course.id.toUpperCase()}" archived successfully.'),
          backgroundColor: const Color(0xFF0D9488),
        ),
      );
    }
  }

  Future<void> _handleUnarchiveCourse(Course course) async {
    await widget.state.unarchiveCourse(course.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Course "${course.id.toUpperCase()}" restored to active courses.'),
        backgroundColor: const Color(0xFF0D9488),
      ),
    );
  }

  Future<void> _handleDeleteCourse(Course course) async {
    final codeController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 28),
              const SizedBox(width: 8),
              Text(
                'Permanently Delete Course',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                  fontSize: 20,
                ),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This action is IRREVERSIBLE. It will permanently delete "${course.subject}" along with all sections, lessons, announcements, and student gradebook records.',
                  style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 16),
                Text(
                  'Please type the course join code (${course.inviteCode}) to confirm:',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: codeController,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: course.inviteCode,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim() != course.inviteCode) {
                      return 'Code does not match';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(context).pop(true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Delete Permanently'),
            ),
          ],
        );
      },
    );

    // Wait for the dialog close animation before disposing so TextFormField doesn't rebuild on a disposed controller.
    Future.delayed(const Duration(milliseconds: 300), codeController.dispose);

    if (confirmed == true) {
      await widget.state.deleteCourse(course.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Course "${course.inviteCode}" and all associated data have been permanently deleted.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Widget _buildTabButton(int index, String label, int count) {
    final isSelected = _activeTab == index;
    return InkWell(
      onTap: () {
        setState(() {
          _activeTab = index;
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    spreadRadius: 0,
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFF1F5F9) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                count.toString(),
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final isTeacher = widget.state.currentRole == 'teacher';
        
        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(isTeacher),
                const SizedBox(height: 24),
                isTeacher ? _buildTeacherView() : _buildStudentView(),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- HEADER SECTION ---
  Widget _buildHeader(bool isTeacher) {
    final isMobile = MediaQuery.sizeOf(context).width < 640;
    return SizedBox(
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
                isTeacher
                    ? 'Manage your courses and sections.'
                    : 'View your enrolled courses and grades.',
                style: GoogleFonts.inter(
                  fontSize: isMobile ? 12.5 : 14,
                  color: const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isTeacher ? 'Courses' : 'My Courses',
                style: GoogleFonts.outfit(
                  fontSize: isMobile ? 22 : 28,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          if (widget.state.isProgramHead)
            ElevatedButton.icon(
              onPressed: () => _showCreateCourseModal(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(
                'New Course',
                style: GoogleFonts.inter(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            )
          else if (isTeacher)
            ElevatedButton.icon(
              onPressed: _handleImportLoadExcel,
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: Text(
                'Import Load (.xlsx)',
                style: GoogleFonts.inter(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
        ],
      ),
    );
  }

  // --- TEACHER VIEW ---
  Widget _buildTeacherView() {
    final allVisible = widget.state.courses;
    // In Program Head view, show one master card per subject (hide deployed teacher copies
    // whose parent template exists; those appear as Assigned Teachers inside the master card).
    final allIds = allVisible.map((c) => c.id).toSet();
    final courses = widget.state.isProgramHead
        ? allVisible
            .where((c) => c.sourceCourseId.isEmpty || !allIds.contains(c.sourceCourseId))
            .toList()
        : allVisible;

    List<List<Course>> groupBySubject(List<Course> list) {
      final map = <String, List<Course>>{};
      for (final c in list) {
        map.putIfAbsent(c.subject.toLowerCase(), () => []).add(c);
      }
      return map.values.toList();
    }

    final activeGroups = groupBySubject(courses.where((c) => !c.isArchived).toList());
    final archivedGroups = groupBySubject(courses.where((c) => c.isArchived).toList());
    final displayedGroups = _activeTab == 0 ? activeGroups : archivedGroups;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Premium Course Status Tabs
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTabButton(0, 'Active Courses', activeGroups.length),
              const SizedBox(width: 4),
              _buildTabButton(1, 'Archived', archivedGroups.length),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (displayedGroups.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 80.0),
              child: Column(
                children: [
                  Icon(
                    _activeTab == 0 ? Icons.school_outlined : Icons.archive_outlined,
                    size: 64,
                    color: const Color(0xFFCBD5E1),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _activeTab == 0 ? 'No Active Courses Yet' : 'No Archived Courses',
                    style: GoogleFonts.outfit(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _activeTab == 0
                        ? (widget.state.isProgramHead
                            ? 'Click New Course above to add your first course.'
                            : 'No courses assigned to you yet.')
                        : 'Archived courses stay here so you can restore them anytime.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              int crossAxisCount = 1;
              if (constraints.maxWidth > 1100) {
                crossAxisCount = 3;
              } else if (constraints.maxWidth > 700) {
                crossAxisCount = 2;
              }

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 24,
                  mainAxisSpacing: 24,
                  childAspectRatio: 0.72,
                ),
                itemCount: displayedGroups.length,
                itemBuilder: (context, index) {
                  final group = displayedGroups[index];
                  return _buildTeacherCourseCard(group.first, groupedCourses: group);
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildTeacherCourseCard(Course course, {List<Course> groupedCourses = const []}) {
    final group = groupedCourses.isEmpty ? [course] : groupedCourses;
    final courseById = {for (final c in group) c.id: c};
    final rawSections =
        widget.state.sections.where((s) => courseById.containsKey(s.courseId)).toList();
    final nonTemplate = rawSections.where((s) => s.name.toLowerCase() != 'template').toList();
    final courseSections = nonTemplate.isNotEmpty ? nonTemplate : rawSections;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            spreadRadius: 0,
            blurRadius: 6,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(15),
                topRight: Radius.circular(15),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        course.semester.toUpperCase(),
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          course.schoolYear,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (widget.state.isProgramHead) ...[
                          const SizedBox(width: 4),
                          PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert, color: Colors.white, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 170),
                            tooltip: 'Course Options',
                            onSelected: (val) {
                              if (val == 'rename') {
                                _showRenameSubjectDialog(course);
                              } else if (val == 'archive') {
                                _handleArchiveCourse(course);
                              } else if (val == 'unarchive') {
                                _handleUnarchiveCourse(course);
                              } else if (val == 'delete') {
                                _handleDeleteCourse(course);
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'rename',
                                child: Row(
                                  children: [
                                    const Icon(Icons.drive_file_rename_outline,
                                        size: 16, color: Color(0xFF475569)),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Rename Subject',
                                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A)),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: course.isArchived ? 'unarchive' : 'archive',
                                child: Row(
                                  children: [
                                    Icon(
                                      course.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
                                      size: 16,
                                      color: const Color(0xFF475569),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      course.isArchived ? 'Unarchive' : 'Archive',
                                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A)),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.delete_outline_outlined,
                                      size: 16,
                                      color: Colors.redAccent,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Delete Course',
                                      style: GoogleFonts.inter(fontSize: 13, color: Colors.redAccent, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  course.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),

          // Body: Program Head sees Assigned Teachers; Teacher sees Sections
          if (widget.state.isProgramHead)
            ..._buildProgramHeadAssignedTeachers(course, groupedCourses: group)
          else ...[
          // Active Sections Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Sections (${courseSections.length})',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showCreateSectionModal(context, course.id),
                  icon: const Icon(Icons.add, size: 14, color: Color(0xFF0D9488)),
                  label: Text(
                    'Add Section',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0D9488),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),

          // List of sections (scrollable viewport)
          Expanded(
            child: courseSections.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        'No sections added. Click "Add Section" above to add one manually.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: courseSections.length,
                    itemBuilder: (context, index) {
                      final section = courseSections[index];
                      final sectionCourse = courseById[section.courseId] ?? course;
                      final studentCount = widget.state.studentCountForSection(section.id);

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0FDFA),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Icon(Icons.class_outlined, size: 14, color: Color(0xFF0D9488)),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Section ${section.name}',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 4,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          section.labInviteCode.isNotEmpty
                                              ? 'LEC: ${section.inviteCode}'
                                              : 'Code: ${section.inviteCode}',
                                          style: GoogleFonts.robotoMono(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF475569),
                                          ),
                                        ),
                                      ),
                                      if (section.labInviteCode.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFCCFBF1),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            'LAB: ${section.labInviteCode}',
                                            style: GoogleFonts.robotoMono(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF0F766E),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.schedule, size: 12, color: Color(0xFF64748B)),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      sectionCourse.schedule.isNotEmpty
                                          ? sectionCourse.schedule
                                          : 'No LEC / LAB time set',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: sectionCourse.schedule.isNotEmpty
                                            ? const Color(0xFF475569)
                                            : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _showEditScheduleModal(context, sectionCourse),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.edit_outlined, size: 13, color: Color(0xFF0D9488)),
                                          const SizedBox(width: 3),
                                          Text(
                                            'Edit Time',
                                            style: GoogleFonts.inter(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF0D9488),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => _confirmDeleteSection(section, course.subject, studentCount),
                                    borderRadius: BorderRadius.circular(4),
                                    child: const Padding(
                                      padding: EdgeInsets.all(3),
                                      child: Tooltip(
                                        message: 'Delete section',
                                        child: Icon(Icons.delete_outline, size: 15, color: Color(0xFFDC2626)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  InkWell(
                                    onTap: studentCount == 0
                                        ? null
                                        : () => _showSectionRosterDialog(section, course.subject),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                      child: Text(
                                        '$studentCount enrolled student${studentCount == 1 ? '' : 's'}',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: studentCount > 0
                                              ? const Color(0xFF0D9488)
                                              : const Color(0xFF64748B),
                                          fontWeight: studentCount > 0 ? FontWeight.w600 : FontWeight.normal,
                                          decoration: studentCount > 0 ? TextDecoration.underline : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      OutlinedButton(
                                        onPressed: () {
                                          widget.state.setActiveSection(section.id);
                                          widget.onNavigate('workspace');
                                        },
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Text(
                                          'Workspace',
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF475569),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      ElevatedButton(
                                        onPressed: () {
                                          widget.state.setActiveSection(section.id);
                                          widget.onNavigate('gradebook');
                                        },
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          backgroundColor: const Color(0xFF0D9488),
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Text(
                                          'Gradebook',
                                          style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  void _showSectionRosterDialog(Section section, String subject) {
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final roster = widget.state.studentsInSection(section.id);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Text(
              'Section ${section.name} Roster (${roster.length})',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            content: SizedBox(
              width: 440,
              height: 360,
              child: roster.isEmpty
                  ? Center(
                      child: Text(
                        'No students enrolled in this section.',
                        style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: roster.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      itemBuilder: (_, i) {
                        final s = roster[i];
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          title: Text(
                            s.name,
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            s.studentId,
                            style: GoogleFonts.robotoMono(fontSize: 11, color: const Color(0xFF64748B)),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove from section',
                            icon: const Icon(Icons.person_remove_outlined, size: 18, color: Color(0xFFDC2626)),
                            onPressed: () async {
                              final ok = await widget.state.unenrollStudentFromSection(s.studentId, section.id);
                              if (dialogCtx.mounted) setDialogState(() {});
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Removed ${s.name} from Section ${section.name}.'
                                          : 'Could not remove student.',
                                    ),
                                    backgroundColor: ok ? const Color(0xFF0D9488) : const Color(0xFFDC2626),
                                  ),
                                );
                              }
                            },
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmDeleteSection(Section section, String subject, int studentCount) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          'Delete Section ${section.name}?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        content: Text(
          'This will permanently remove Section ${section.name} from "$subject"'
          '${studentCount > 0 ? ' along with $studentCount enrolled student record${studentCount == 1 ? '' : 's'}' : ''}'
          ' and its activities, attendance, and grades.',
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
              await widget.state.deleteSection(section.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Section ${section.name} deleted.'),
                    backgroundColor: const Color(0xFFDC2626),
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showSchedIdDialog(Section section) {
    final ctrl = TextEditingController(
      text: RegExp(r'^\d{5}$').hasMatch(section.inviteCode) ? section.inviteCode : '',
    );
    final labCtrl = TextEditingController(
      text: RegExp(r'^\d{5}$').hasMatch(section.labInviteCode) ? section.labInviteCode : '',
    );
    String? error;
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text('Sched ID — Section ${section.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: InputDecoration(
                  labelText: 'LEC Sched ID (5 numbers)',
                  helperText: 'Students type this to enroll in LEC.',
                  errorText: error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: labCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: const InputDecoration(
                  labelText: 'LAB Sched ID (optional, 5 numbers)',
                  helperText: 'Leave blank for LEC-only subjects.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final err = await widget.state.updateSectionSchedId(
                  section.id,
                  ctrl.text,
                  labRaw: labCtrl.text,
                );
                if (err != null) {
                  setDialogState(() => error = err);
                } else if (dialogCtx.mounted) {
                  Navigator.pop(dialogCtx);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).then((_) => Future.delayed(const Duration(milliseconds: 300), () {
          ctrl.dispose();
          labCtrl.dispose();
        }));
  }

  Future<void> _handleImportLoadExcel() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final bytes = picked.files.first.bytes;
    if (bytes == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the selected Excel file.'), backgroundColor: Colors.red),
        );
      }
      return;
    }

    List<ParsedLoadSection> parsed;
    try {
      parsed = LoadAssignmentParser.parseBytes(bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to parse Excel file: $e'), backgroundColor: Colors.red),
        );
      }
      return;
    }

    if (parsed.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No sections found in this Excel sheet. Check that it has the load timetable or Subject/Section columns.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    final selected = List<bool>.filled(parsed.length, true);
    bool importing = false;

    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final count = selected.where((v) => v).length;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'Import Sections from Load Assignment',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            content: SizedBox(
              width: 620,
              height: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Found ${parsed.length} section(s). Uncheck any you want to skip — existing sections with the same name will update their Sched IDs and time.',
                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      itemCount: parsed.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      itemBuilder: (_, i) {
                        final item = parsed[i];
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          activeColor: const Color(0xFF0D9488),
                          value: selected[i],
                          onChanged: importing
                              ? null
                              : (v) => setDialogState(() => selected[i] = v ?? false),
                          title: Text(
                            '${item.displaySubject} — ${item.sectionName}',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            [
                              if (item.lecSchedId.isNotEmpty) 'LEC ID: ${item.lecSchedId}',
                              if (item.labSchedId.isNotEmpty) 'LAB ID: ${item.labSchedId}',
                              if (item.combinedSchedule.isNotEmpty) item.combinedSchedule,
                            ].join(' · '),
                            style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: importing ? null : () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                ),
                onPressed: importing || count == 0
                    ? null
                    : () async {
                        setDialogState(() => importing = true);
                        final chosen = [
                          for (var i = 0; i < parsed.length; i++)
                            if (selected[i]) parsed[i],
                        ];
                        final res = await widget.state.importLoadAssignmentSections(chosen);
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Imported ${res.created} new and ${res.updated} updated section(s).',
                              ),
                              backgroundColor: const Color(0xFF0D9488),
                            ),
                          );
                        }
                      },
                child: Text(importing ? 'Importing…' : 'Import $count Section${count == 1 ? '' : 's'}'),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildProgramHeadAssignedTeachers(Course masterCourse,
      {List<Course> groupedCourses = const []}) {
    // One card per subject: gather every teacher's deployed copies and direct
    // assignments across all courses sharing this subject, grouped by teacher.
    final masters = groupedCourses.isEmpty ? [masterCourse] : groupedCourses;
    final masterIds = masters.map((c) => c.id).toSet();
    final byTeacher = <Teacher, List<Course>>{};
    void assign(Teacher t, Course c) {
      final list = byTeacher.putIfAbsent(t, () => []);
      if (!list.any((x) => x.id == c.id)) list.add(c);
    }

    for (final copy in widget.state.allCourses) {
      if (copy.isArchived || !masterIds.contains(copy.sourceCourseId)) continue;
      for (final t in widget.state.teachers) {
        if (t.courseIds.contains(copy.id)) assign(t, copy);
      }
    }
    for (final t in widget.state.teachers) {
      for (final m in masters) {
        if (t.courseIds.contains(m.id)) assign(t, m);
      }
    }
    for (final list in byTeacher.values) {
      list.sort((a, b) => a.section.compareTo(b.section));
    }
    final entries = byTeacher.entries.toList();

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Assigned Teachers (${entries.length})',
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                widget.state.setActiveCourse(masterCourse.id);
                widget.onNavigate('activities');
              },
              icon: const Icon(Icons.edit_note, size: 15, color: Color(0xFF0D9488)),
              label: Text(
                'Edit Content',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0D9488),
                ),
              ),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: entries.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    'No teachers assigned yet.\nGo to Teachers to deploy this subject.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final teacher = entry.key;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: const Color(0xFFCCFBF1),
                                child: Text(
                                  teacher.name.isNotEmpty ? teacher.name[0].toUpperCase() : 'T',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F766E),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  teacher.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          for (final course in entry.value)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Section ${course.section}${course.schedule.isNotEmpty ? ' · ${course.schedule}' : ''}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.inter(
                                            fontSize: 11,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                        Builder(builder: (_) {
                                          final secs = widget.state.sections
                                              .where((s) => s.courseId == course.id)
                                              .toList();
                                          if (secs.isEmpty) return const SizedBox.shrink();
                                          final sec = secs.first;
                                          final isSched = RegExp(r'^\d{5}$').hasMatch(sec.inviteCode);
                                          return InkWell(
                                            onTap: () => _showSchedIdDialog(sec),
                                            child: Padding(
                                              padding: const EdgeInsets.only(top: 3),
                                              child: Text(
                                                isSched
                                                    ? 'Sched ID: ${sec.inviteCode}  ·  Edit'
                                                    : 'Set Sched ID (5 numbers)',
                                                style: GoogleFonts.inter(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: isSched ? const Color(0xFF0F766E) : const Color(0xFFD97706),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  TextButton(
                                    onPressed: () {
                                      widget.state.setActiveCourse(course.id);
                                      widget.onNavigate('gradebook');
                                    },
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFF0D9488),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text('Grades', style: TextStyle(fontSize: 11.5)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    ];
  }

  // --- STUDENT VIEW ---
  Widget _buildStudentView() {
    final student = widget.state.currentStudent;
    if (student == null) {
      return Center(
        child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0D9488))),
      );
    }

    final studentSectionId = student.sectionId;
    final studentSection = widget.state.sections.firstWhere(
      (s) => s.id == studentSectionId,
      orElse: () => const Section(id: '', name: '', courseId: '', inviteCode: ''),
    );

    // If student section or course is not loaded or missing
    if (studentSection.id.isEmpty) {
      return _buildEnrollmentForm();
    }

    final studentCourse = widget.state.courses.firstWhere(
      (c) => c.id == studentSection.courseId,
      orElse: () => const Course(
        id: '',
        subject: 'Unknown Course',
        section: '',
        semester: '',
        schoolYear: '',
        schedule: '',
        inviteCode: '',
        enrolledStudentIds: [],
        modules: [],
        lessons: [],
        attendanceSessions: [],
        activities: [],
        gradeTemplate: GradeTemplate(
          id: 'default',
          name: 'Standard Weights',
          categories: [],
          rules: [],
        ),
      ),
    );

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              spreadRadius: 0,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0D9488), Color(0xFF0F766E)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(19),
                  topRight: Radius.circular(19),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'ENROLLED COURSE SECTION',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    studentCourse.subject,
                    style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Schedule: ${studentCourse.schedule}',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.white.withOpacity(0.9),
                    ),
                  ),
                ],
              ),
            ),

            // Details
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  _buildDetailRow('Assigned Class Section', 'Section ${studentSection.name}'),
                  const Divider(height: 32, color: Color(0xFFF1F5F9)),
                  _buildDetailRow('Academic Semester', studentCourse.semester),
                  const Divider(height: 32, color: Color(0xFFF1F5F9)),
                  _buildDetailRow('Academic School Year', studentCourse.schoolYear),
                  const Divider(height: 32, color: Color(0xFFF1F5F9)),
                  _buildDetailRow('Verification Student ID', student.studentId),
                  const SizedBox(height: 32),
                  
                  // Action buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            widget.state.setActiveSection(studentSection.id);
                            widget.onNavigate('workspace');
                          },
                          icon: const Icon(Icons.school_outlined, size: 18),
                          label: Text(
                            'Course Syllabus Hub',
                            style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            widget.state.setActiveSection(studentSection.id);
                            widget.onNavigate('gradebook');
                          },
                          icon: const Icon(Icons.insights_outlined, size: 18),
                          label: Text(
                            'My Gradebook',
                            style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            color: const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 13,
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildEnrollmentForm() {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              spreadRadius: 0,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFECFDF5),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.school_outlined, size: 48, color: Color(0xFF0D9488)),
            ),
            const SizedBox(height: 20),
            Text(
              'Join a Class Section',
              style: GoogleFonts.outfit(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Enter the section invite code provided by your instructor to link your student account and access your class syllabus and gradebook records.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF64748B),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _inviteCodeController,
              decoration: InputDecoration(
                labelText: 'Section Invite Code',
                hintText: 'e.g., MATH-201-301',
                prefixIcon: const Icon(Icons.key_outlined, size: 18),
                labelStyle: GoogleFonts.inter(fontSize: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF0D9488), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSubmittingCode ? null : _handleEnrollmentSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                child: _isSubmittingCode
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                      )
                    : Text(
                        'Enroll in Section',
                        style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleEnrollmentSubmit() async {
    final code = _inviteCodeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter an invite code.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSubmittingCode = true);

    try {
      final success = widget.state.joinCourseWithInviteCode(
        widget.state.currentStudent!.studentId,
        code,
      );

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully enrolled using code "$code"!'),
            backgroundColor: const Color(0xFF0D9488),
          ),
        );
        _inviteCodeController.clear();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid invite code or already enrolled. Please double-check your code.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to join course: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => _isSubmittingCode = false);
    }
  }

  // --- MODAL FORMS ---
  void _showEditScheduleModal(BuildContext context, Course course) {
    final scheduleValue = SchedulePickerValue(
      hasLab: course.schedule.contains('LAB:'),
    );
    final meetingCtrl = TextEditingController(text: course.meetingLink);
    String? error;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text('Edit LEC / LAB Time — ${course.subject}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (course.schedule.isNotEmpty) ...[
                    Text(
                      'Current: ${course.schedule}',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SchedulePickerWidget(
                    value: scheduleValue,
                    onChanged: () => setDialogState(() => error = null),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: meetingCtrl,
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Online class link (Google Meet / Zoom)',
                      hintText: 'https://meet.google.com/...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Shown to students as a "Join online class" button.',
                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final err = scheduleValue.validate();
                if (err != null) {
                  setDialogState(() => error = err);
                  return;
                }
                final formatted = scheduleValue.format();
                var link = meetingCtrl.text.trim();
                if (link.isNotEmpty && !link.startsWith('http')) link = 'https://$link';
                await widget.state.updateCourseSchedule(course.id, formatted, meetingLink: link);
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Schedule updated: $formatted'),
                      backgroundColor: const Color(0xFF0D9488),
                    ),
                  );
                }
              },
              child: const Text('Save Schedule'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateCourseModal(BuildContext context) {
    final isTemplateMode = widget.state.activePersona == 'program_head' ||
        widget.state.activePersona == 'super_admin';
    final formKey = GlobalKey<FormState>();
    final subjectCodeController = TextEditingController();
    final courseTitleController = TextEditingController();
    final sectionController = TextEditingController(text: '301');
    final inviteCodeController = TextEditingController();
    final scheduleValue = SchedulePickerValue();
    String? scheduleError;

    // Auto-update section invite code when typing subject and section
    void updateInviteCode() {
      final subj = subjectCodeController.text.trim().toUpperCase().replaceAll(' ', '-');
      final sec = sectionController.text.trim().toUpperCase();
      if (subj.isNotEmpty && sec.isNotEmpty) {
        inviteCodeController.text = '$subj-$sec';
      }
    }

    subjectCodeController.addListener(updateInviteCode);
    sectionController.addListener(updateInviteCode);

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                isTemplateMode ? 'Add New Subject' : 'Add New Class',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
              ),
              content: SizedBox(
                width: 460,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isTemplateMode) ...[
                          Text(
                            'Create the subject first, add its lessons and quizzes, then set each section and schedule when you deploy it to teachers.',
                            style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: subjectCodeController,
                          decoration: const InputDecoration(labelText: 'Subject Code (e.g., MATH-201)'),
                          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: courseTitleController,
                          decoration: const InputDecoration(labelText: 'Subject Name (e.g., Discrete Mathematics)'),
                          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                        ),
                        if (!isTemplateMode) ...[
                          const SizedBox(height: 12),
                          SchedulePickerWidget(
                            value: scheduleValue,
                            onChanged: () => setDialogState(() => scheduleError = null),
                          ),
                          if (scheduleError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              scheduleError!,
                              style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
                            ),
                          ],
                        ],
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today_outlined, size: 15, color: Color(0xFF475569)),
                              const SizedBox(width: 8),
                              Text(
                                'School Term: ${widget.state.currentTermLabel}',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isTemplateMode) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: sectionController,
                                  decoration: const InputDecoration(labelText: 'First Section (e.g., 301)'),
                                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: inviteCodeController,
                                  decoration: const InputDecoration(labelText: 'Section Join Code'),
                                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (!isTemplateMode) {
                      final err = scheduleValue.validate();
                      if (err != null) {
                        setDialogState(() => scheduleError = err);
                        return;
                      }
                    }
                    if (formKey.currentState!.validate()) {
                      final code = subjectCodeController.text.trim();
                      final name = courseTitleController.text.trim();
                      final courseId = code.toLowerCase().replaceAll(' ', '-');
                      final sectionName = isTemplateMode ? 'Template' : sectionController.text.trim();
                      final sectionId = '$courseId-${sectionName.toLowerCase()}';
                      final joinCode = isTemplateMode
                          ? '${code.toUpperCase().replaceAll(' ', '-')}-TPL'
                          : inviteCodeController.text.trim().toUpperCase();

                      await widget.state.addCourse(
                        id: courseId,
                        subject: '$code: $name',
                        sectionList: isTemplateMode ? 'Template' : sectionName,
                        semester: widget.state.currentSemester,
                        schoolYear: widget.state.currentSchoolYear,
                        schedule: isTemplateMode ? '' : scheduleValue.format(),
                        inviteCode: code.toUpperCase(),
                      );

                      // Create default section so lessons and quizzes can be added before deploying.
                      await widget.state.addSection(
                        id: sectionId,
                        name: sectionName,
                        courseId: courseId,
                        inviteCode: joinCode,
                      );

                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isTemplateMode
                                  ? 'Subject "$code" created! Add lessons/quizzes, then deploy it to teachers.'
                                  : 'Class "$code" (Section $sectionName) created!',
                            ),
                            backgroundColor: const Color(0xFF0D9488),
                          ),
                        );
                      }
                    }
                  },
                  child: Text(isTemplateMode ? 'Create Subject' : 'Create Class'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showCreateSectionModal(BuildContext context, String courseId) {
    final formKey = GlobalKey<FormState>();
    final sectionNameController = TextEditingController();
    final inviteCodeController = TextEditingController();
    final labInviteCodeController = TextEditingController();

    // Auto-update section invite code when typing section name
    sectionNameController.addListener(() {
      final sec = sectionNameController.text.trim().toUpperCase();
      if (sec.isNotEmpty) {
        inviteCodeController.text = '${courseId.toUpperCase()}-$sec';
      }
    });

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Add Manual Section',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: sectionNameController,
                  decoration: const InputDecoration(labelText: 'Section Name (e.g., 302, 303)'),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: inviteCodeController,
                  decoration: const InputDecoration(labelText: 'LEC Sched ID / Join Code'),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: labInviteCodeController,
                  decoration: const InputDecoration(labelText: 'LAB Sched ID (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final sectionName = sectionNameController.text.trim();
                  final sectionId = '$courseId-${sectionName.toLowerCase()}';

                  await widget.state.addSection(
                    id: sectionId,
                    name: sectionName,
                    courseId: courseId,
                    inviteCode: inviteCodeController.text.trim().toUpperCase(),
                    labInviteCode: labInviteCodeController.text.trim().toUpperCase(),
                  );

                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Section "$sectionName" created successfully!'),
                      backgroundColor: const Color(0xFF0D9488),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
              child: const Text('Add Section'),
            ),
          ],
        );
      },
    );
  }
}
