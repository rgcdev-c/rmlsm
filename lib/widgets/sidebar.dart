import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SidebarWidget extends StatelessWidget {
  final String currentRoute;
  final Function(String) onNavigate;
  final String currentRole;
  final Function(String) onRoleChanged;
  final String? studentName;
  final String? teacherName;
  final VoidCallback? onLogout;

  const SidebarWidget({
    Key? key,
    required this.currentRoute,
    required this.onNavigate,
    required this.currentRole,
    required this.onRoleChanged,
    this.studentName,
    this.teacherName,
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
                  'GradeCraft',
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
                if (isTeacher) ...[
                  _buildMenuSection('Academics'),
                  _buildMenuItem('nav-dashboard', 'Dashboard', Icons.dashboard_outlined, 'dashboard'),
                  _buildMenuItem('nav-courses', 'Courses Overview', Icons.school_outlined, 'courses'),
                  _buildMenuItem('nav-workspace', 'Classroom Hub', Icons.class_outlined, 'workspace'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Course Modules'),
                  _buildMenuItem('nav-lessons', 'Lessons Outline', Icons.auto_stories_outlined, 'lessons'),
                  _buildMenuItem('nav-attendance', 'Attendance Sheet', Icons.event_available_outlined, 'attendance'),
                  _buildMenuItem('nav-activities', 'New Graded Work', Icons.assignment_outlined, 'activities'),
                  const SizedBox(height: 16),
                  _buildMenuSection('Gradebook Tools'),
                  _buildMenuItem('nav-gradebook', 'Ledger Sheet Matrix', Icons.table_chart_outlined, 'gradebook'),
                  _buildMenuItem('nav-template', 'Grading Template Setup', Icons.settings_applications_outlined, 'template'),
                ] else ...[
                  _buildMenuSection('Student Workspace'),
                  _buildMenuItem('nav-student-view', 'Dashboard Hub', Icons.dashboard_outlined, 'student-view'),
                  _buildMenuItem('nav-student-grade-summary', 'Grade breakdown', Icons.receipt_long_outlined, 'student-grade-summary'),
                  _buildMenuItem('nav-student-lessons', 'Course Lessons', Icons.auto_stories_outlined, 'lessons'),
                ],
                const SizedBox(height: 16),
                _buildMenuSection('Utilities'),
                _buildMenuItem('nav-report', 'Printable Reports', Icons.print_outlined, 'report'),
                _buildMenuItem('nav-audit-log', 'Audit History Log', Icons.history_toggle_off_outlined, 'audit-log'),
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
                        isTeacher
                            ? 'MC'
                            : (studentName != null && studentName!.trim().isNotEmpty
                                ? (() {
                                    final parts = studentName!.trim().split(' ');
                                    if (parts.length >= 2) {
                                      return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
                                    } else if (parts.isNotEmpty) {
                                      return parts[0][0].toUpperCase();
                                    }
                                    return 'ST';
                                  })()
                                : 'AA'),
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
                                ? (teacherName ?? 'Prof. Margaret C.')
                                : (studentName ?? 'Aldrin L. Alcantara'),
                            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            isTeacher ? 'Role: Lead Teacher' : 'Role: Course Student',
                            style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isTeacher) ...[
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
