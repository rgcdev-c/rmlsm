import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SidebarWidget extends StatelessWidget {
  final String currentRoute;
  final Function(String) onNavigate;
  final String currentRole;
  final Function(String) onRoleChanged;
  final String? studentName;
  final String? teacherName;
  final bool canSwitchRole;
  final bool isSuperAdmin;
  final bool hasProgramHeadRole;
  final String activePersona;
  final Function(String)? onPersonaChanged;
  final VoidCallback? onLogout;

  const SidebarWidget({
    Key? key,
    required this.currentRoute,
    required this.onNavigate,
    required this.currentRole,
    required this.onRoleChanged,
    this.studentName,
    this.teacherName,
    this.canSwitchRole = false,
    this.isSuperAdmin = false,
    this.hasProgramHeadRole = false,
    this.activePersona = 'teacher',
    this.onPersonaChanged,
    this.onLogout,
  }) : super(key: key);

  static const _kSidebarBg = Color(0xFF0F172A);
  static const _kSidebarHover = Color(0xFF1E293B);
  static const _kSidebarBorder = Color(0xFF1E293B);
  static const _kSidebarMuted = Color(0xFF94A3B8);
  static const _kOnSidebar = Color(0xFFF8FAFC);
  static const _kPrimary = Color(0xFF9E0B0F);
  static const _kSecondary = Color(0xFF059669);

  @override
  Widget build(BuildContext context) {
    final bool isTeacher = currentRole == 'teacher';

    return Container(
      width: 260,
      height: double.infinity,
      decoration: const BoxDecoration(
        color: _kSidebarBg,
        border: Border(right: BorderSide(color: _kSidebarBorder)),
      ),
      child: Column(
        children: [
          // Brand Header (70px height matching topbar)
          Container(
            height: 70,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _kSidebarBorder)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/grc_ccs_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.school, color: _kPrimary, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CCS LMS',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _kOnSidebar,
                          letterSpacing: -0.1,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'College of Computer Studies',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _kSidebarMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Grouped Navigation Links
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (activePersona == 'super_admin') ...[
                  _buildMenuSection('Admin'),
                  _buildMenuItem('nav-admin-accounts', 'Accounts & School Year', Icons.admin_panel_settings_outlined, 'admin-accounts'),
                  _buildMenuItem('nav-template', 'Grading Setup', Icons.tune, 'template'),
                  const SizedBox(height: 20),
                  _buildMenuSection('Reports & History'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_outlined, 'audit-log'),
                ] else if (activePersona == 'program_head') ...[
                  _buildMenuSection('Department'),
                  _buildMenuItem('nav-faculty-monitor', 'Teachers', Icons.supervisor_account_outlined, 'faculty-monitor'),
                  _buildMenuItem('nav-curriculum', 'Subjects', Icons.subject_outlined, 'curriculum'),
                  _buildMenuItem('nav-ph-syllabus', 'Course Syllabus', Icons.description_outlined, 'syllabus'),
                  _buildMenuItem('nav-courses', 'Courses', Icons.menu_book_outlined, 'courses'),
                  const SizedBox(height: 20),
                  _buildMenuSection('Reports & History'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_outlined, 'audit-log'),
                ] else if (isTeacher) ...[
                  _buildMenuSection('Main'),
                  _buildMenuItem('nav-dashboard', 'Home', Icons.home_outlined, 'dashboard'),
                  _buildMenuItem('nav-courses', 'Courses', Icons.menu_book_outlined, 'courses'),
                  _buildMenuItem('nav-workspace', 'Class Page', Icons.class_outlined, 'workspace'),
                  const SizedBox(height: 20),
                  _buildMenuSection('Class Tools'),
                  _buildMenuItem('nav-syllabus', 'Course Syllabus', Icons.description_outlined, 'syllabus'),
                  _buildMenuItem('nav-lessons', 'Lessons', Icons.auto_stories_outlined, 'lessons'),
                  _buildMenuItem('nav-attendance', 'Attendance', Icons.fact_check_outlined, 'attendance'),
                  _buildMenuItem('nav-activities', 'Classwork & Quizzes', Icons.assignment_outlined, 'activities'),
                  const SizedBox(height: 20),
                  _buildMenuSection('Grading'),
                  _buildMenuItem('nav-gradebook', 'Grade Sheet', Icons.table_chart_outlined, 'gradebook'),
                  _buildMenuItem('nav-template', 'Grading Setup', Icons.tune, 'template'),
                  const SizedBox(height: 20),
                  _buildMenuSection('More'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_outlined, 'audit-log'),
                ] else ...[
                  _buildMenuSection('Student'),
                  _buildMenuItem('nav-student-view', 'Home', Icons.home_outlined, 'student-view'),
                  _buildMenuItem('nav-student-grade-summary', 'My Grades', Icons.receipt_long_outlined, 'student-grade-summary'),
                  _buildMenuItem('nav-student-lessons', 'Lessons', Icons.auto_stories_outlined, 'lessons'),
                ],
              ],
            ),
          ),

          // Sidebar Footer: User Profile, Persona Switcher, Sign Out
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: _kSidebarBg,
              border: Border(top: BorderSide(color: _kSidebarBorder)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isTeacher ? _kPrimary : _kSecondary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        () {
                          final raw = (isTeacher ? teacherName : studentName)?.trim() ?? '';
                          if (raw.isEmpty) return isTeacher ? 'TC' : 'ST';
                          final parts = raw.split(RegExp(r'\s+'));
                          if (parts.length >= 2) {
                            return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
                          }
                          return raw.substring(0, raw.length >= 2 ? 2 : 1).toUpperCase();
                        }(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isTeacher
                                ? (teacherName ?? 'Teacher')
                                : (studentName ??
                                    (teacherName != null ? '$teacherName (Test)' : 'Student')),
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: _kOnSidebar,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '${_personaLabel()} • CCS',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: _kSidebarMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if ((isSuperAdmin || hasProgramHeadRole) && onPersonaChanged != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _kSidebarHover,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: activePersona,
                        isExpanded: true,
                        isDense: true,
                        dropdownColor: _kSidebarHover,
                        icon: const Icon(Icons.unfold_more, size: 16, color: _kSidebarMuted),
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _kOnSidebar,
                        ),
                        items: isSuperAdmin
                            ? const [
                                DropdownMenuItem(value: 'super_admin', child: Text('Super Admin View')),
                                DropdownMenuItem(value: 'program_head', child: Text('Program Head View')),
                                DropdownMenuItem(value: 'teacher', child: Text('Teacher View')),
                                DropdownMenuItem(value: 'student', child: Text('Student Preview')),
                              ]
                            : const [
                                DropdownMenuItem(value: 'program_head', child: Text('Program Head View')),
                                DropdownMenuItem(value: 'teacher', child: Text('Teacher View')),
                              ],
                        onChanged: (value) {
                          if (value != null) onPersonaChanged!(value);
                        },
                      ),
                    ),
                  ),
                ] else if (canSwitchRole) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final nextRole = isTeacher ? 'student' : 'teacher';
                        onRoleChanged(nextRole);
                        onNavigate(isTeacher ? 'student-view' : 'dashboard');
                      },
                      icon: const Icon(Icons.sync, size: 15),
                      label: Text(isTeacher ? 'Student Preview' : 'Teacher View'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _kSidebarHover,
                        foregroundColor: _kOnSidebar,
                        side: const BorderSide(color: Color(0xFF334155)),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
                if (onLogout != null) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: onLogout,
                      icon: const Icon(Icons.logout, size: 15),
                      label: const Text('Sign Out'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kSidebarMuted,
                        side: const BorderSide(color: Color(0xFF334155)),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _personaLabel() {
    switch (activePersona) {
      case 'super_admin':
        return 'Super Admin';
      case 'program_head':
        return 'Program Head';
      case 'student':
        return 'Student';
      default:
        return currentRole == 'teacher' ? 'Faculty' : 'Student';
    }
  }

  Widget _buildMenuSection(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: _kSidebarMuted,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildMenuItem(String id, String label, IconData icon, String targetRoute) {
    final bool isSelected = currentRoute == targetRoute;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onNavigate(targetRoute),
          borderRadius: BorderRadius.circular(8),
          hoverColor: _kSidebarHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected ? _kPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: isSelected ? Colors.white : _kSidebarMuted,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: isSelected ? Colors.white : _kSidebarMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
