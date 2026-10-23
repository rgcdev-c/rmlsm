import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';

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

    codeController.dispose();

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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isTeacher 
                ? 'Create, organize, and manage academic courses and sections.'
                : 'View your enrolled course section and performance records.',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isTeacher ? 'My Academic Courses' : 'My Enrolled Courses',
              style: GoogleFonts.outfit(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        if (isTeacher)
          ElevatedButton.icon(
            onPressed: () => _showCreateCourseModal(context),
            icon: const Icon(Icons.add, size: 18),
            label: Text(
              'Create New Course',
              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
      ],
    );
  }

  // --- TEACHER VIEW ---
  Widget _buildTeacherView() {
    final courses = widget.state.courses;
    final activeCourses = courses.where((c) => !c.isArchived).toList();
    final archivedCourses = courses.where((c) => c.isArchived).toList();
    final displayedCourses = _activeTab == 0 ? activeCourses : archivedCourses;
    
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
              _buildTabButton(0, 'Active Courses', activeCourses.length),
              const SizedBox(width: 4),
              _buildTabButton(1, 'Archived', archivedCourses.length),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (displayedCourses.isEmpty)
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
                        ? 'Create your first academic course parent record to start managing sections.'
                        : 'Courses you archive will be kept here securely. You can restore them anytime.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                  ),
                  if (_activeTab == 0) ...[
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () => _showCreateCourseModal(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Course Now'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ]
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
                itemCount: displayedCourses.length,
                itemBuilder: (context, index) {
                  final course = displayedCourses[index];
                  return _buildTeacherCourseCard(course);
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildTeacherCourseCard(Course course) {
    // Filter sections that belong to this course
    final courseSections = widget.state.sections.where((s) => s.courseId == course.id).toList();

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
                        const SizedBox(width: 4),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert, color: Colors.white, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 150),
                          tooltip: 'Course Options',
                          onSelected: (val) {
                            if (val == 'archive') {
                              _handleArchiveCourse(course);
                            } else if (val == 'unarchive') {
                              _handleUnarchiveCourse(course);
                            } else if (val == 'delete') {
                              _handleDeleteCourse(course);
                            }
                          },
                          itemBuilder: (context) => [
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
                const SizedBox(height: 4),
                Text(
                  course.schedule,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFFCBD5E1),
                  ),
                ),
              ],
            ),
          ),

          // Course overall invite code
          Container(
            color: const Color(0xFFF1F5F9),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Global Join Code:',
                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF475569), fontWeight: FontWeight.w500),
                ),
                Text(
                  course.inviteCode,
                  style: GoogleFonts.robotoMono(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),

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
                      final studentCount = widget.state.allStudents.where((s) => s.sectionId == section.id).length;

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
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Code: ${section.inviteCode}',
                                      style: GoogleFonts.robotoMono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '$studentCount enrolled student${studentCount == 1 ? '' : 's'}',
                                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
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
          const SizedBox(height: 8),
        ],
      ),
    );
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
  void _showCreateCourseModal(BuildContext context) {
    final formKey = GlobalKey<FormState>();
    final subjectCodeController = TextEditingController();
    final courseTitleController = TextEditingController();
    final semesterController = TextEditingController(text: '1st Semester');
    final schoolYearController = TextEditingController(text: '2026-2027');
    final scheduleController = TextEditingController(text: 'MW 9:00 AM - 10:30 AM');
    final sectionController = TextEditingController(text: '301');
    final inviteCodeController = TextEditingController();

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
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Create New Course Subject',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: subjectCodeController,
                    decoration: const InputDecoration(labelText: 'Subject Code (e.g., MATH-201)'),
                    validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: courseTitleController,
                    decoration: const InputDecoration(labelText: 'Course Title (e.g., Discrete Mathematics)'),
                    validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: scheduleController,
                    decoration: const InputDecoration(labelText: 'Class Schedule (e.g., MW 9:00 AM - 10:30 AM)'),
                    validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: semesterController,
                          decoration: const InputDecoration(labelText: 'Semester'),
                          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: schoolYearController,
                          decoration: const InputDecoration(labelText: 'School Year'),
                          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: sectionController,
                          decoration: const InputDecoration(labelText: 'Initial Section (e.g., 301)'),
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
              ),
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
                  final code = subjectCodeController.text.trim();
                  final name = courseTitleController.text.trim();
                  final courseId = code.toLowerCase().replaceAll(' ', '-');
                  final sectionName = sectionController.text.trim();
                  final sectionId = '$courseId-${sectionName.toLowerCase()}';

                  // Create parent course record
                  await widget.state.addCourse(
                    id: courseId,
                    subject: '$code: $name',
                    sectionList: sectionName,
                    semester: semesterController.text.trim(),
                    schoolYear: schoolYearController.text.trim(),
                    schedule: scheduleController.text.trim(),
                    inviteCode: code.toUpperCase(),
                  );

                  // Create child initial section record
                  await widget.state.addSection(
                    id: sectionId,
                    name: sectionName,
                    courseId: courseId,
                    inviteCode: inviteCodeController.text.trim().toUpperCase(),
                  );

                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Course "$code" and initial Section "$sectionName" created successfully!'),
                      backgroundColor: const Color(0xFF0D9488),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488), foregroundColor: Colors.white),
              child: const Text('Create Course'),
            ),
          ],
        );
      },
    );
  }

  void _showCreateSectionModal(BuildContext context, String courseId) {
    final formKey = GlobalKey<FormState>();
    final sectionNameController = TextEditingController();
    final inviteCodeController = TextEditingController();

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
                  decoration: const InputDecoration(labelText: 'Section Join Invite Code'),
                  validator: (v) => v == null || v.isEmpty ? 'Required' : null,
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
