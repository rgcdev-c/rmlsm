import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:google_fonts/google_fonts.dart';

// State & Models
import 'state/app_state.dart';
import 'models/gradebook_models.dart';

// View Imports
import 'views/dashboard_view.dart';
import 'views/courses_view.dart';
import 'views/workspace_view.dart';
import 'views/lessons_view.dart';
import 'views/attendance_view.dart';
import 'views/activities_view.dart';
import 'views/submission_checking_view.dart';
import 'views/gradebook_view.dart';
import 'views/template_view.dart';
import 'views/student_view.dart';
import 'views/student_grade_summary_view.dart';
import 'views/printable_report_view.dart';
import 'views/audit_log_view.dart';
import 'views/login_view.dart';
import 'views/faculty_monitor_view.dart';
import 'views/curriculum_view.dart';
import 'views/syllabus_view.dart';
import 'views/admin_accounts_view.dart';
import 'services/supabase_service.dart';
import 'services/push_service.dart';

// Widget Imports
import 'widgets/sidebar.dart';
import 'widgets/header.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseService.instance.initialize();
  // Chrome only treats the page as installable once a service worker exists;
  // registering here does not ask the student for anything.
  PushService.ensureWorker();
  runApp(const GradeCraftApp());
}

class GradeCraftApp extends StatelessWidget {
  const GradeCraftApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    const crimson = Color(0xFF9E0B0F);
    const emerald = Color(0xFF059669);
    const slate900 = Color(0xFF0F172A);
    const slate600 = Color(0xFF475569);
    const borderCol = Color(0xFFCBD5E1);
    const surfaceBorder = Color(0xFFE2E8F0);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: crimson,
      brightness: Brightness.light,
    ).copyWith(
      primary: crimson,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFFEF2F2),
      onPrimaryContainer: const Color(0xFF7F1D1D),
      secondary: emerald,
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFECFDF5),
      onSecondaryContainer: const Color(0xFF065F46),
      surface: Colors.white,
      onSurface: slate900,
      surfaceContainerHighest: const Color(0xFFF1F5F9),
      outline: borderCol,
      outlineVariant: surfaceBorder,
    );

    return MaterialApp(
      title: 'CCS LMS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        primaryColor: crimson,
        textTheme: GoogleFonts.interTextTheme(),
        dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: surfaceBorder),
          ),
          titleTextStyle: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: slate900,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: surfaceBorder),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          labelStyle: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500, color: slate600),
          floatingLabelStyle: GoogleFonts.inter(fontSize: 12.5, color: crimson, fontWeight: FontWeight.w600),
          hintStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF627188)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: surfaceBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: surfaceBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: crimson, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFE11D48)),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: crimson,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: slate900,
            side: const BorderSide(color: surfaceBorder),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: slate600,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
        dividerTheme: const DividerThemeData(color: surfaceBorder, thickness: 1),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: slate900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: crimson,
          thumbColor: crimson,
          overlayColor: crimson.withValues(alpha: 0.16),
        ),
        checkboxTheme: CheckboxThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          fillColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.selected)) {
              return crimson;
            }
            return Colors.transparent;
          }),
        ),
      ),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {PointerDeviceKind.mouse, PointerDeviceKind.touch, PointerDeviceKind.trackpad},
      ),
      home: const MainAppShell(),
    );
  }
}

class MainAppShell extends StatefulWidget {
  const MainAppShell({Key? key}) : super(key: key);

  @override
  State<MainAppShell> createState() => _MainAppShellState();
}

class _MainAppShellState extends State<MainAppShell> {
  late final AppStateController _stateController;
  String _headerSearch = '';

  @override
  void initState() {
    super.initState();
    _stateController = AppStateController();
  }

  // Route-specific headers mapping
  Map<String, Map<String, String>> _getRouteHeaderConfig() {
    return {
      'dashboard': {
        'title': 'Home',
        'breadcrumb': 'Main / Home',
      },
      'courses': {
        'title': 'Courses',
        'breadcrumb': 'Main / Courses',
      },
      'workspace': {
        'title': 'Class Page',
        'breadcrumb': 'Main / Class Page',
      },
      'lessons': {
        'title': 'Lessons',
        'breadcrumb': 'Class Tools / Lessons',
      },
      'attendance': {
        'title': 'Attendance',
        'breadcrumb': 'Class Tools / Attendance',
      },
      'activities': {
        'title': 'Classwork & Quizzes',
        'breadcrumb': 'Class Tools / Classwork',
      },
      'submission-checking': {
        'title': 'Submission Checking',
        'breadcrumb': 'Class Tools / Submissions',
      },
      'gradebook': {
        'title': 'Grade Sheet',
        'breadcrumb': 'Grading / Grade Sheet',
      },
      'template': {
        'title': 'Grading Setup',
        'breadcrumb': 'Grading / Weights & Scale',
      },
      'student-view': {
        'title': 'Home',
        'breadcrumb': 'Student / Class Feed',
      },
      'student-grade-summary': {
        'title': 'My Grades',
        'breadcrumb': 'Student / Grades',
      },
      'report': {
        'title': 'Print Reports',
        'breadcrumb': 'More / Print Reports',
      },
      'audit-log': {
        'title': 'Activity History',
        'breadcrumb': 'More / Activity History',
      },
      'faculty-monitor': {
        'title': 'Teachers',
        'breadcrumb': 'Department / Teachers',
      },
      'curriculum': {
        'title': 'Master Curriculum & Deployment',
        'breadcrumb': 'Department / Subjects',
      },
      'syllabus': {
        'title': 'Course Syllabus',
        'breadcrumb': 'Class Tools / Syllabus',
      },
      'admin-accounts': {
        'title': 'Accounts & School Year',
        'breadcrumb': 'Admin / Accounts & School Year',
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _stateController,
      builder: (context, child) {
        if (!_stateController.isAuthenticated) {
          return LoginView(state: _stateController);
        }

        final headerConfig = _getRouteHeaderConfig()[_stateController.currentRoute] ??
            {
              'title': 'CCS LMS',
              'breadcrumb': 'Main / Home',
            };

        final screenWidth = MediaQuery.sizeOf(context).width;
        final isDesktop = screenWidth >= 1024;
        final isMobile = screenWidth < 640;

        return Scaffold(
          body: Row(
            children: [
              // Sidebar: persistent on desktop, drawer on tablet/mobile
              if (isDesktop)
                SidebarWidget(
                  currentRoute: _stateController.currentRoute,
                  onNavigate: _stateController.navigateTo,
                  currentRole: _stateController.currentRole,
                  onRoleChanged: _stateController.setRole,
                  studentName: _stateController.currentStudent?.name,
                  teacherName: _stateController.currentTeacher.name,
                  canSwitchRole: _stateController.isSignedInAsTeacher,
                  isSuperAdmin: _stateController.isSuperAdmin,
                  hasProgramHeadRole: _stateController.hasProgramHeadRole,
                  activePersona: _stateController.activePersona,
                  onPersonaChanged: _stateController.setPersona,
                  onLogout: () => _stateController.logout(),
                ),

              // View Area containing Header + Content Viewport
              Expanded(
                child: Column(
                  children: [
                    // Header Bar with Breadcrumb and controls
                    HeaderWidget(
                      key: ValueKey(_stateController.currentRoute),
                      searchHint: _stateController.currentRoute == 'curriculum'
                          ? 'Search master subjects...'
                          : 'Search classes...',
                      onSearchChanged: (v) => setState(() => _headerSearch = v),
                      title: headerConfig['title']!,
                      breadcrumb: headerConfig['breadcrumb']!,
                      currentRole: _stateController.currentRole,
                      activePersona: _stateController.activePersona,
                      subjectCode: _stateController.activeSubjectCode,
                      showMenuButton: !isDesktop,
                      availableCourses: () {
                        final active = _stateController.courses.where((c) => !c.isArchived).toList();
                        if (_stateController.currentRole == 'student') {
                          final real = active
                              .where((c) => c.section.toLowerCase() != 'template')
                              .toList();
                          if (real.isNotEmpty) return real;
                        }
                        if (_stateController.isProgramHead &&
                            _stateController.currentRoute == 'gradebook') {
                          final assignedIds =
                              _stateController.teachers.expand((t) => t.courseIds).toSet();
                          final assigned = active.where((c) => assignedIds.contains(c.id)).toList();
                          if (assigned.isNotEmpty) {
                            // One entry per (teacher, subject); sections are picked inside Grade Sheet.
                            final byGroup = <String, Course>{};
                            for (final c in assigned) {
                              final key =
                                  '${_stateController.courseAuthorLabel(c.id)}||${c.subject.toLowerCase()}';
                              if (!byGroup.containsKey(key) ||
                                  c.id == _stateController.activeCourseId) {
                                byGroup[key] = c;
                              }
                            }
                            return byGroup.values.toList();
                          }
                        }
                        return active;
                      }(),
                      activeCourseId: _stateController.activeCourseId,
                      courseLabelBuilder: (c) {
                        if (_stateController.isProgramHead) {
                          final owner = _stateController.courseAuthorLabel(c.id);
                          return owner == 'Unassigned'
                              ? '${c.subject} (Template)'
                              : '$owner — ${c.subject}';
                        }
                        return '${c.subject} (Sec ${c.section})';
                      },
                      userName: _stateController.currentRole == 'teacher'
                          ? _stateController.currentTeacher.name
                          : _stateController.currentStudent?.name,
                      userEmail: _stateController.currentRole == 'teacher'
                          ? _stateController.currentTeacher.email
                          : _stateController.currentStudent?.email,
                      onLogout: () => _stateController.logout(),
                      notifications: _stateController.headerNotifications,
                      unreadCount: _stateController.unreadNotificationCount,
                      isNotificationRead: _stateController.isNotificationRead,
                      onMarkAllRead: _stateController.markAllNotificationsRead,
                      onNotificationTap: (item) {
                        _stateController.markNotificationRead(item.id);
                        if (item.sectionId.isNotEmpty &&
                            item.sectionId != _stateController.activeSectionId) {
                          _stateController.setActiveSection(item.sectionId);
                        }
                        if (item.route.isNotEmpty) {
                          _stateController.navigateTo(item.route);
                        }
                      },
                      // Only show the subject switcher on screens scoped to a single course.
                      onCourseChanged: const {
                        'workspace',
                        'syllabus',
                        'lessons',
                        'attendance',
                        'activities',
                        'submission-checking',
                        'gradebook',
                        'report',
                        'student-view',
                        'student-grade-summary',
                      }.contains(_stateController.currentRoute)
                          ? _stateController.setActiveCourse
                          : null,
                    ),

                    // Subtle non-blocking sync indicator while Supabase refreshes
                    if (_stateController.isRefreshing)
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: Color(0xFF9E0B0F),
                        backgroundColor: Color(0xFFFEF2F2),
                      ),

                    // Central Viewport Router Area with smooth fade transition
                    Expanded(
                      child: Container(
                        color: const Color(0xFFF8FAFC),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 160),
                          switchInCurve: Curves.easeOut,
                          layoutBuilder: (currentChild, previousChildren) => Stack(
                            alignment: Alignment.topLeft,
                            fit: StackFit.expand,
                            children: [
                              ...previousChildren,
                              if (currentChild != null) currentChild,
                            ],
                          ),
                          child: KeyedSubtree(
                            key: ValueKey(_stateController.currentRoute),
                            child: _renderActiveView(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          drawer: isDesktop
              ? null
              : Drawer(
                  width: 260,
                  child: SidebarWidget(
                    currentRoute: _stateController.currentRoute,
                    onNavigate: (route) {
                      _stateController.navigateTo(route);
                      Navigator.of(context).pop();
                    },
                    currentRole: _stateController.currentRole,
                    onRoleChanged: _stateController.setRole,
                    studentName: _stateController.currentStudent?.name,
                    teacherName: _stateController.currentTeacher.name,
                    canSwitchRole: _stateController.isSignedInAsTeacher,
                    isSuperAdmin: _stateController.isSuperAdmin,
                    hasProgramHeadRole: _stateController.hasProgramHeadRole,
                    activePersona: _stateController.activePersona,
                    onPersonaChanged: (persona) {
                      _stateController.setPersona(persona);
                      Navigator.of(context).pop();
                    },
                    onLogout: () => _stateController.logout(),
                  ),
                ),
          bottomNavigationBar: isMobile ? _buildMobileBottomNav() : null,
        );
      },
    );
  }

  Widget _buildMobileBottomNav() {
    final persona = _stateController.activePersona;
    final items = switch (persona) {
      'super_admin' => const [
          ('admin-accounts', 'Admin', Icons.admin_panel_settings_outlined),
          ('template', 'Grading', Icons.tune),
          ('report', 'Reports', Icons.print_outlined),
          ('audit-log', 'History', Icons.history_outlined),
        ],
      'program_head' => const [
          ('faculty-monitor', 'Teachers', Icons.supervisor_account_outlined),
          ('courses', 'Courses', Icons.school_outlined),
          ('gradebook', 'Grades', Icons.table_chart_outlined),
          ('report', 'Reports', Icons.print_outlined),
        ],
      'student' => const [
          ('student-view', 'Home', Icons.dashboard_outlined),
          ('student-grade-summary', 'Grades', Icons.receipt_long_outlined),
          ('lessons', 'Lessons', Icons.auto_stories_outlined),
        ],
      _ => const [
          ('dashboard', 'Home', Icons.dashboard_outlined),
          ('courses', 'Courses', Icons.school_outlined),
          ('activities', 'Work', Icons.assignment_outlined),
          ('gradebook', 'Grades', Icons.table_chart_outlined),
        ],
    };

    final activeIdx = items.indexWhere((i) => i.$1 == _stateController.currentRoute);
    return BottomNavigationBar(
      currentIndex: activeIdx == -1 ? 0 : activeIdx,
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: const Color(0xFF9E0B0F),
      unselectedItemColor: const Color(0xFF627188),
      selectedFontSize: 11,
      unselectedFontSize: 11,
      onTap: (index) => _stateController.navigateTo(items[index].$1),
      items: items
          .map((item) => BottomNavigationBarItem(
                icon: Icon(item.$3, size: 22),
                label: item.$2,
              ))
          .toList(),
    );
  }

  Widget _renderActiveView() {
    switch (_stateController.currentRoute) {
      case 'dashboard':
        return DashboardView(onNavigate: _stateController.navigateTo, state: _stateController);
      case 'courses':
        return CoursesView(
          onNavigate: _stateController.navigateTo,
          state: _stateController,
        );
      case 'workspace':
        return WorkspaceView(
          onNavigate: _stateController.navigateTo,
          state: _stateController,
        );
      case 'lessons':
        return LessonsView(state: _stateController);
      case 'attendance':
        return AttendanceView(state: _stateController);
      case 'activities':
        return ActivitiesView(state: _stateController);
      case 'submission-checking':
        return SubmissionCheckingView(state: _stateController);
      case 'gradebook':
        return GradebookView(state: _stateController);
      case 'template':
        return TemplateView(state: _stateController);
      case 'student-view':
        // The student hub carries the online submission and quiz-taking flow.
        // It was previously shadowed by WorkspaceView, leaving students unable
        // to submit work at all.
        return StudentView(
          onNavigate: _stateController.navigateTo,
          state: _stateController,
        );
      case 'student-grade-summary':
        return StudentGradeSummaryView(state: _stateController);
      case 'report':
        return PrintableReportView(state: _stateController);
      case 'audit-log':
        return AuditLogView(state: _stateController);
      case 'faculty-monitor':
        return FacultyMonitorView(
          state: _stateController,
          onNavigate: _stateController.navigateTo,
        );
      case 'curriculum':
        return CurriculumView(
          state: _stateController,
          onNavigate: _stateController.navigateTo,
          searchQuery: _headerSearch,
        );
      case 'syllabus':
        return SyllabusView(
          state: _stateController,
          onNavigate: _stateController.navigateTo,
        );
      case 'admin-accounts':
        return AdminAccountsView(state: _stateController);
      default:
        return DashboardView(onNavigate: _stateController.navigateTo, state: _stateController);
    }
  }
}
