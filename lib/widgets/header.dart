import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HeaderWidget extends StatelessWidget {
  final String title;
  final String breadcrumb;
  final String currentRole;
  final String subjectCode;

  const HeaderWidget({
    Key? key,
    required this.title,
    required this.breadcrumb,
    required this.currentRole,
    required this.subjectCode,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    bool isTeacher = currentRole == 'teacher';

    return Container(
      height: 70,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left breadcrumb and Title
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  breadcrumb.toUpperCase(),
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
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),

          // Right Search, Notifs and Profile Avatar
          Row(
            children: [
              // Search input field
              Container(
                width: 240,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A)),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF64748B)),
                    hintText: 'Search ledger subjects...',
                    hintStyle: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: InputBorder.none,
                  ),
                  onSubmitted: (value) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Searching ledger for: "$value"')),
                    );
                  },
                ),
              ),
              const SizedBox(width: 20),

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
              const SizedBox(width: 8),

              // Active Role visual indicator pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isTeacher ? const Color(0xFFCCFBF1) : const Color(0xFFE0E7FF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isTeacher ? 'Teacher Mode' : 'Student Mode',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isTeacher ? const Color(0xFF115E59) : const Color(0xFF3730A3),
                  ),
                ),
              ),
              const SizedBox(width: 12),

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
                    isTeacher ? 'MC' : 'AA',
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
          title: Text('Alert Notifications', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildNotificationAlert('Quiz 2 submission uploaded', 'Aldrin L. Alcantara uploaded Math Assignment 2 pdf.', '10m ago'),
              const Divider(height: 16),
              _buildNotificationAlert('Gradebook Sync complete', 'Spreadsheet formulas recalculated for $subjectCode.', '1h ago'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Dismiss All Alerts', style: TextStyle(color: Color(0xFF0D9488))),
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
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('My Credentials', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                currentRole == 'teacher' ? 'Margaret Christensen' : 'Aldrin L. Alcantara',
                style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              Text(
                currentRole == 'teacher' ? 'Lead Subject Instructor' : '$subjectCode Student',
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text('Account Preferences'),
                onTap: () => Navigator.of(context).pop(),
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Log out Session', style: TextStyle(color: Colors.red)),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}
