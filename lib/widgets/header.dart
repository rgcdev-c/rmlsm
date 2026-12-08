import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';

class HeaderWidget extends StatelessWidget {
  final String title;
  final String breadcrumb;
  final String currentRole;
  final String activePersona;
  final String subjectCode;
  final bool showMenuButton;
  final List<Course> availableCourses;
  final String activeCourseId;
  final Function(String)? onCourseChanged;
  final String Function(Course)? courseLabelBuilder;
  final String? userName;
  final String? userEmail;
  final VoidCallback? onLogout;

  const HeaderWidget({
    Key? key,
    required this.title,
    required this.breadcrumb,
    required this.currentRole,
    this.activePersona = 'teacher',
    required this.subjectCode,
    this.showMenuButton = false,
    this.availableCourses = const [],
    this.activeCourseId = '',
    this.onCourseChanged,
    this.courseLabelBuilder,
    this.userName,
    this.userEmail,
    this.onLogout,
  }) : super(key: key);

  String _initials() {
    final raw = (userName ?? '').trim();
    if (raw.isEmpty) return currentRole == 'teacher' ? 'TC' : 'ST';
    final parts = raw.split(RegExp(r'\s+'));
    if (parts.length >= 2) return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    return raw.substring(0, raw.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isTeacher = currentRole == 'teacher';
    final width = MediaQuery.sizeOf(context).width;
    final showSearch = width >= 820;
    final showRolePill = width >= 540;

    return Container(
      height: 70,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: width < 600 ? 12 : 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (showMenuButton) ...[
            IconButton(
              icon: const Icon(Icons.menu, color: Color(0xFF0F172A)),
              tooltip: 'Open navigation',
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: 4),
          ],
          // Left breadcrumb and Title
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  breadcrumb.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF94A3B8),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.outfit(
                    fontSize: width < 600 ? 16 : 18,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Right Subject Switcher, Search, Notifs and Profile Avatar
          Row(
            children: [
              if (activePersona != 'super_admin' &&
                  (availableCourses.length > 1 ||
                      (activePersona == 'program_head' && availableCourses.isNotEmpty)) &&
                  onCourseChanged != null &&
                  width >= 640) ...[
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: availableCourses.any((c) => c.id == activeCourseId)
                          ? activeCourseId
                          : availableCourses.first.id,
                      isDense: true,
                      icon: const Icon(Icons.expand_more, size: 16, color: Color(0xFF475569)),
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                      items: availableCourses
                          .map((c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  courseLabelBuilder?.call(c) ?? '${c.subject} (Sec ${c.section})',
                                ),
                              ))
                          .toList(),
                      onChanged: (id) {
                        if (id != null) onCourseChanged!(id);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              if (showSearch) ...[
                // Search input field
                Container(
                  width: width >= 1150 ? 240 : 180,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: TextField(
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A)),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF64748B)),
                      hintText: 'Search classes...',
                      hintStyle: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (value) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Searching for: "$value"')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
              ],

              // Notification bell trigger with unread badge count
              Stack(
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_none_outlined, color: Color(0xFF475569)),
                    onPressed: () {
                      _showNotificationsDialog(context);
                    },
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
              if (showRolePill) ...[
                const SizedBox(width: 6),
                // Active Role / Persona visual indicator pill
                Builder(builder: (_) {
                  final (label, bg, fg) = switch (activePersona) {
                    'super_admin' => ('Super Admin', const Color(0xFFF3E8FF), const Color(0xFF6B21A8)),
                    'program_head' => ('Program Head', const Color(0xFFFEF3C7), const Color(0xFF92400E)),
                    'student' => ('Student Mode', const Color(0xFFE0E7FF), const Color(0xFF3730A3)),
                    _ => isTeacher
                        ? ('Teacher Mode', const Color(0xFFCCFBF1), const Color(0xFF115E59))
                        : ('Student Mode', const Color(0xFFE0E7FF), const Color(0xFF3730A3)),
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      label,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: fg,
                      ),
                    ),
                  );
                }),
              ],
              const SizedBox(width: 10),

              // Initials avatar trigger
              InkWell(
                onTap: () {
                  _showProfileOptionsDialog(context);
                },
                borderRadius: BorderRadius.circular(99),
                child: CircleAvatar(
                  backgroundColor: const Color(0xFF0D9488),
                  radius: 18,
                  child: Text(
                    _initials(),
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showNotificationsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Notifications', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildNotificationAlert('Quiz 2 submission uploaded', 'Aldrin L. Alcantara uploaded Math Assignment 2 pdf.', '10m ago'),
              const Divider(height: 16),
              _buildNotificationAlert('Grades updated', 'Grade sheet recalculated for $subjectCode.', '1h ago'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close', style: TextStyle(color: Color(0xFF0D9488))),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotificationAlert(String title, String desc, String time) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 4),
          decoration: const BoxDecoration(color: Color(0xFF0D9488), shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B))),
              const SizedBox(height: 2),
              Text(desc, style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B))),
            ],
          ),
        ),
        Text(time, style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF94A3B8))),
      ],
    );
  }

  void _showProfileOptionsDialog(BuildContext context) {
    final displayName = (userName != null && userName!.trim().isNotEmpty)
        ? userName!.trim()
        : (currentRole == 'teacher' ? 'Teacher' : 'Student');
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: Text('Account', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayName,
                style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              if (userEmail != null && userEmail!.isNotEmpty)
                Text(
                  userEmail!,
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                ),
              const SizedBox(height: 12),
              const Divider(),
              if (onLogout != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title: const Text('Sign Out', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.of(dialogCtx).pop();
                    onLogout!();
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
