import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';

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
  final List<HeaderNotification> notifications;
  final int unreadCount;
  final bool Function(String id)? isNotificationRead;
  final Function(HeaderNotification)? onNotificationTap;
  final VoidCallback? onMarkAllRead;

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
    this.notifications = const [],
    this.unreadCount = 0,
    this.isNotificationRead,
    this.onNotificationTap,
    this.onMarkAllRead,
  }) : super(key: key);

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
                  if (unreadCount > 0)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          unreadCount > 9 ? '9+' : '$unreadCount',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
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
            ],
          ),
        ],
      ),
    );
  }

  void _showNotificationsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Notifications', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              if (unreadCount > 0 && onMarkAllRead != null)
                TextButton(
                  onPressed: () {
                    onMarkAllRead!();
                    Navigator.of(dialogCtx).pop();
                  },
                  child: const Text(
                    'Mark all read',
                    style: TextStyle(fontSize: 12, color: Color(0xFF0D9488)),
                  ),
                ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: notifications.isEmpty
                ? Text(
                    'No notifications yet.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < notifications.length; i++) ...[
                          if (i > 0) const Divider(height: 12),
                          _buildNotificationAlert(
                            dialogCtx,
                            notifications[i],
                            unread: !(isNotificationRead?.call(notifications[i].id) ?? false),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Close', style: TextStyle(color: Color(0xFF0D9488))),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotificationAlert(
    BuildContext dialogCtx,
    HeaderNotification item, {
    required bool unread,
  }) {
    final (IconData icon, Color color) = switch (item.kind) {
      'announcement' => (Icons.campaign_outlined, const Color(0xFF0D9488)),
      'quiz' => (Icons.quiz_outlined, const Color(0xFF7C3AED)),
      'activity' => (Icons.assignment_outlined, const Color(0xFF2563EB)),
      'lesson' => (Icons.menu_book_outlined, const Color(0xFFD97706)),
      'grade' => (Icons.grade_outlined, const Color(0xFF059669)),
      'comment' => (Icons.mode_comment_outlined, const Color(0xFFB45309)),
      _ => (Icons.notifications_outlined, const Color(0xFF475569)),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onNotificationTap == null
          ? null
          : () {
              Navigator.of(dialogCtx).pop();
              onNotificationTap!(item);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: unread ? const Color(0xFFF0FDFA) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            if (item.time.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(item.time, style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF94A3B8))),
            ],
          ],
        ),
      ),
    );
  }
}
