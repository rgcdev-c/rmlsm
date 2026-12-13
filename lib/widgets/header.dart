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
  final String searchHint;
  final ValueChanged<String>? onSearchChanged;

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
    this.searchHint = 'Search classes...',
    this.onSearchChanged,
  }) : super(key: key);

  static const _kPrimary = Color(0xFF9E0B0F);
  static const _kPrimarySoft = Color(0xFFFEF2F2);
  static const _kOnPrimarySoft = Color(0xFF7F1D1D);
  static const _kSecondarySoft = Color(0xFFECFDF5);
  static const _kOnSecondarySoft = Color(0xFF065F46);
  static const _kOutlineVariant = Color(0xFFE2E8F0);
  static const _kBackground = Color(0xFFF8FAFC);
  static const _kOnSurface = Color(0xFF0F172A);
  static const _kMuted = Color(0xFF475569);
  static const _kSubtle = Color(0xFF627188);

  @override
  Widget build(BuildContext context) {
    final isTeacher = currentRole == 'teacher';
    final width = MediaQuery.sizeOf(context).width;
    final showSearch = width >= 820;
    final showRolePill = width >= 540;

    return Container(
      height: 70,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: width < 600 ? 14 : 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _kOutlineVariant)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (showMenuButton) ...[
            InkWell(
              onTap: () => Scaffold.of(context).openDrawer(),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kOutlineVariant),
                ),
                child: const Icon(Icons.menu, size: 20, color: _kMuted),
              ),
            ),
            const SizedBox(width: 12),
          ],

          // Left Breadcrumb + Page Title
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
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _kSubtle,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: width < 600 ? 16 : 18,
                    fontWeight: FontWeight.w600,
                    color: _kOnSurface,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Right Subject Switcher, Search, Notification Bell, Mode Pill
          Row(
            children: [
              if (activePersona != 'super_admin' &&
                  (availableCourses.length > 1 ||
                      (activePersona == 'program_head' && availableCourses.isNotEmpty)) &&
                  onCourseChanged != null &&
                  width >= 640) ...[
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: _kBackground,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kOutlineVariant),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: availableCourses.any((c) => c.id == activeCourseId)
                          ? activeCourseId
                          : availableCourses.first.id,
                      isDense: true,
                      icon: const Icon(Icons.expand_more, size: 16, color: _kSubtle),
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _kOnSurface,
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
                const SizedBox(width: 12),
              ],

              if (showSearch) ...[
                Container(
                  width: width >= 1150 ? 240 : 188,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _kBackground,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kOutlineVariant),
                  ),
                  child: TextField(
                    style: GoogleFonts.inter(fontSize: 13, color: _kOnSurface),
                    decoration: InputDecoration(
                      filled: false,
                      prefixIcon: const Icon(Icons.search, size: 17, color: _kSubtle),
                      prefixIconConstraints: const BoxConstraints(minWidth: 36),
                      hintText: searchHint,
                      hintStyle: GoogleFonts.inter(fontSize: 12.5, color: _kSubtle),
                      contentPadding: const EdgeInsets.symmetric(vertical: 9),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                    onChanged: onSearchChanged,
                    onSubmitted: onSearchChanged == null
                        ? (value) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Searching for: "$value"')),
                            );
                          }
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
              ],

              // Notification Bell (40x40 bordered icon button + crimson numeric badge)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  InkWell(
                    onTap: () => _showNotificationsDialog(context),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kOutlineVariant),
                      ),
                      child: const Icon(
                        Icons.notifications_none_outlined,
                        size: 20,
                        color: _kMuted,
                      ),
                    ),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _kPrimary,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Text(
                          unreadCount > 9 ? '9+' : '$unreadCount',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),

              if (showRolePill) ...[
                const SizedBox(width: 12),
                Builder(builder: (_) {
                  final (label, bg, fg) = switch (activePersona) {
                    'super_admin' => ('Super Admin', _kPrimarySoft, _kOnPrimarySoft),
                    'program_head' => ('Program Head', const Color(0xFFFFFBEB), const Color(0xFF92400E)),
                    'student' => ('Student Mode', _kSecondarySoft, _kOnSecondarySoft),
                    _ => isTeacher
                        ? ('Teacher Mode', _kPrimarySoft, _kOnPrimarySoft)
                        : ('Student Mode', _kSecondarySoft, _kOnSecondarySoft),
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _kOutlineVariant),
                    ),
                    child: Text(
                      label,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: _kOutlineVariant),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
          contentPadding: EdgeInsets.zero,
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Notifications',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _kOnSurface,
                ),
              ),
              if (unreadCount > 0 && onMarkAllRead != null)
                TextButton(
                  onPressed: () {
                    onMarkAllRead!();
                    Navigator.of(dialogCtx).pop();
                  },
                  child: Text(
                    'Mark all read',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _kPrimary,
                    ),
                  ),
                ),
            ],
          ),
          content: Container(
            width: 400,
            constraints: const BoxConstraints(maxHeight: 380),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: _kOutlineVariant),
                bottom: BorderSide(color: _kOutlineVariant),
              ),
            ),
            child: notifications.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No notifications yet.',
                      style: GoogleFonts.inter(fontSize: 13, color: _kMuted),
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < notifications.length; i++) ...[
                          if (i > 0) const Divider(height: 1, color: _kOutlineVariant),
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
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(
                'Close',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: _kPrimary,
                ),
              ),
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
    final (IconData icon, Color bg, Color fg) = switch (item.kind) {
      'announcement' => (Icons.campaign_outlined, _kPrimarySoft, _kOnPrimarySoft),
      'quiz' => (Icons.quiz_outlined, const Color(0xFFFFFBEB), const Color(0xFF92400E)),
      'activity' => (Icons.assignment_outlined, _kSecondarySoft, _kOnSecondarySoft),
      'lesson' => (Icons.auto_stories_outlined, const Color(0xFFF1F5F9), _kMuted),
      'grade' => (Icons.grade_outlined, const Color(0xFFEFF6FF), const Color(0xFF1E40AF)),
      'comment' => (Icons.mode_comment_outlined, const Color(0xFFFFFBEB), const Color(0xFF92400E)),
      _ => (Icons.notifications_outlined, const Color(0xFFF1F5F9), _kMuted),
    };

    return InkWell(
      onTap: onNotificationTap == null
          ? null
          : () {
              Navigator.of(dialogCtx).pop();
              onNotificationTap!(item);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: unread ? _kBackground : Colors.white,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: unread ? FontWeight.w600 : FontWeight.w500,
                      color: _kOnSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.time.isNotEmpty ? '${item.body} • ${item.time}' : item.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 12, color: _kMuted),
                  ),
                ],
              ),
            ),
            if (unread) ...[
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 5),
                decoration: const BoxDecoration(color: _kPrimary, shape: BoxShape.circle),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
