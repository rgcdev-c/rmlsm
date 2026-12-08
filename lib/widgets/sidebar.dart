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

  @override
  Widget build(BuildContext context) {
    bool isTeacher = currentRole == 'teacher';

    return Container(
      width: 260,
      height: double.infinity,
      color: const Color(0xFF0F172A), // Slate 900
      child: Column(
        children: [
          // Sidebar Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.school, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Text(
                  'CCS LMS',
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),

          // Sidebar Menu Items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                if (activePersona == 'super_admin') ...[
                  _buildMenuSection('Admin'),
                  _buildMenuItem('nav-admin-accounts', 'Accounts & School Year', Icons.admin_panel_settings_outlined, 'admin-accounts'),
                  _buildMenuItem('nav-template', 'Grading Setup', Icons.settings_applications_outlined, 'template'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Reports & History'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_outlined, 'audit-log'),
                ] else if (activePersona == 'program_head') ...[
                  _buildMenuSection('Department'),
                  _buildMenuItem('nav-faculty-monitor', 'Teachers', Icons.supervisor_account_outlined, 'faculty-monitor'),
                  _buildMenuItem('nav-curriculum', 'Subjects', Icons.menu_book_outlined, 'curriculum'),
                  _buildMenuItem('nav-courses', 'Courses', Icons.school_outlined, 'courses'),
                  _buildMenuItem('nav-gradebook', 'Grade Sheets', Icons.table_chart_outlined, 'gradebook'),
                  _buildMenuItem('nav-activities', 'Classwork & Quizzes', Icons.quiz_outlined, 'activities'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Reports & History'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_outlined, 'audit-log'),
                ] else if (isTeacher) ...[
                  _buildMenuSection('Main'),
                  _buildMenuItem('nav-dashboard', 'Home', Icons.dashboard_outlined, 'dashboard'),
                  _buildMenuItem('nav-courses', 'Courses', Icons.school_outlined, 'courses'),
                  _buildMenuItem('nav-workspace', 'Class Page', Icons.class_outlined, 'workspace'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Class Tools'),
                  _buildMenuItem('nav-lessons', 'Lessons', Icons.auto_stories_outlined, 'lessons'),
                  _buildMenuItem('nav-attendance', 'Attendance', Icons.event_available_outlined, 'attendance'),
                  _buildMenuItem('nav-activities', 'Classwork & Quizzes', Icons.assignment_outlined, 'activities'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Grading'),
                  _buildMenuItem('nav-gradebook', 'Grade Sheet', Icons.table_chart_outlined, 'gradebook'),
                  _buildMenuItem('nav-template', 'Grading Setup', Icons.settings_applications_outlined, 'template'),
                ] else ...[
                  _buildMenuSection('Student'),
                  _buildMenuItem('nav-student-view', 'Home', Icons.dashboard_outlined, 'student-view'),
                  _buildMenuItem('nav-student-grade-summary', 'My Grades', Icons.receipt_long_outlined, 'student-grade-summary'),
                  _buildMenuItem('nav-student-lessons', 'Lessons', Icons.auto_stories_outlined, 'lessons'),
                ],
                if (isTeacher && activePersona != 'super_admin' && activePersona != 'program_head') ...[
                  const SizedBox(height: 16),
                  _buildMenuSection('More'),
                  _buildMenuItem('nav-report', 'Print Reports', Icons.print_outlined, 'report'),
                  _buildMenuItem('nav-audit-log', 'Activity History', Icons.history_toggle_off_outlined, 'audit-log'),
                ],
              ],
            ),
          ),

          // Sidebar Footer Role Switcher
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B), // Slate 800
              border: Border(top: BorderSide(color: Color(0xFF334155))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFF0D9488),
                      radius: 18,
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
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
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
                            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            _personaLabel(),
                            style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF94A3B8)),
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
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: activePersona,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        iconEnabledColor: const Color(0xFF94A3B8),
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        items: isSuperAdmin
                            ? const [
                                DropdownMenuItem(value: 'super_admin', child: Text('Super Admin View')),
                                DropdownMenuItem(value: 'program_head', child: Text('Program Head View')),
                                DropdownMenuItem(value: 'teacher', child: Text('Teacher View')),
                                DropdownMenuItem(value: 'student', child: Text('Student View (Test)')),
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
                    child: ElevatedButton.icon(
                      onPressed: () {
                        String nextRole = isTeacher ? 'student' : 'teacher';
                        onRoleChanged(nextRole);
                        onNavigate(isTeacher ? 'student-view' : 'dashboard');
                      },
                      icon: const Icon(Icons.sync, size: 14),
                      label: Text(isTeacher ? 'Switch to Student View' : 'Switch to Teacher View'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF334155),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        textStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                ],
                if (onLogout != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onLogout,
                      icon: const Icon(Icons.logout, size: 14),
                      label: const Text('Sign Out'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFDA4AF),
                        side: const BorderSide(color: Color(0xFFF43F5E)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        textStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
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
        return currentRole == 'teacher' ? 'Teacher' : 'Student';
    }
  }

  Widget _buildMenuSection(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF64748B),
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _buildMenuItem(String id, String label, IconData icon, String targetRoute) {
    bool isSelected = currentRoute == targetRoute;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: InkWell(
        onTap: () => onNavigate(targetRoute),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF1E293B) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: isSelected ? const Color(0xFF0D9488) : const Color(0xFF94A3B8),
                size: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                  ),
                ),
              ),
              if (isSelected)
                Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0D9488),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
