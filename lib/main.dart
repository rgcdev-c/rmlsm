import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

// State
import 'state/app_state.dart';

// View Imports
import 'views/dashboard_view.dart';
import 'views/courses_view.dart';
import 'views/workspace_view.dart';
import 'views/lessons_view.dart';
import 'views/attendance_view.dart';
import 'views/activities_view.dart';
import 'views/discussions_view.dart';
import 'views/submission_checking_view.dart';
import 'views/gradebook_view.dart';
import 'views/template_view.dart';
import 'views/student_view.dart';
import 'views/student_grade_summary_view.dart';
import 'views/printable_report_view.dart';
import 'views/audit_log_view.dart';
import 'views/login_view.dart';
import 'services/supabase_service.dart';

// Widget Imports
import 'widgets/sidebar.dart';
import 'widgets/header.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseService.instance.initialize();
  runApp(const GradeCraftApp());
}

class GradeCraftApp extends StatelessWidget {
  const GradeCraftApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GradeCraft Academic Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        primaryColor: const Color(0xFF0D9488),
        sliderTheme: SliderThemeData(
          activeTrackColor: const Color(0xFF0D9488),
          thumbColor: const Color(0xFF0D9488),
          overlayColor: const Color(0xFF0D9488).withOpacity(0.2),
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: MaterialStateProperty.resolveWith<Color>((states) {
            if (states.contains(MaterialState.selected)) {
              return const Color(0xFF0D9488);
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

  @override
  void initState() {
    super.initState();
    _stateController = AppStateController();
  }

  // Route-specific headers mapping
  Map<String, Map<String, String>> _getRouteHeaderConfig() {
    final activeSubject = _stateController.activeCourse.subject;
    return {
      'dashboard': {
        'title': 'Teacher Command Center',
        'breadcrumb': 'Dashboard / Overview',
      },
      'courses': {
        'title': 'My Academic Courses',
        'breadcrumb': 'Academics / Course List',
      },
      'workspace': {
        'title': '$activeSubject Workspace',
        'breadcrumb': 'Academics / Subject Workspace',
      },
      'lessons': {
        'title': 'Lessons & Syllabus Notes',
        'breadcrumb': 'Modules / Study Sheets',
      },
      'attendance': {
        'title': 'Attendance Session Logs',
        'breadcrumb': 'Modules / Daily Register',
      },
      'activities': {
        'title': 'Create Graded Activity',
        'breadcrumb': 'Modules / Graded Items',
      },
      'discussions': {
        'title': 'Recitation Discussions',
        'breadcrumb': 'Modules / Forum Moderation',
      },
      'submission-checking': {
        'title': 'Evaluate Work Uploads',
        'breadcrumb': 'Modules / Submission Checking',
      },
      'gradebook': {
        'title': 'Excel Gradebook Sheet Matrix',
        'breadcrumb': 'Gradebook / Spreadsheet Sync',
      },
      'template': {
        'title': 'Grading Template Setup',
        'breadcrumb': 'Gradebook / Category Weights',
      },
      'student-view': {
        'title': 'Student Hub Workspace',
        'breadcrumb': 'Student / Classroom Feed',
      },
      'student-grade-summary': {
        'title': 'Academic Grade breakdown',
        'breadcrumb': 'Student / Grading Breakdown',
      },
      'report': {
        'title': 'A4 Department printable sheet',
        'breadcrumb': 'Utilities / Printed Reports',
      },
      'audit-log': {
        'title': 'Academic Audit Log history',
        'breadcrumb': 'Utilities / Log History',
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
              'title': 'GradeCraft Workspace',
              'breadcrumb': 'Workspace / Central Hub',
            };

        return Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) {
              bool isDesktop = constraints.maxWidth > 768;

              return Row(
                children: [
                  // Sidebar: persistent on desktop, hidden (or accessible drawer) on mobile/tablet
                  if (isDesktop)
                    SidebarWidget(
                      currentRoute: _stateController.currentRoute,
                      onNavigate: _stateController.navigateTo,
                      currentRole: _stateController.currentRole,
                      onRoleChanged: _stateController.setRole,
                      studentName: _stateController.currentStudent?.name,
                      teacherName: _stateController.currentTeacher.name,
                      onLogout: () => _stateController.logout(),
                    ),

                  // View Area containing Header + Content Viewport
                  Expanded(
                    child: Column(
                      children: [
                        // Header Bar with Breadcrumb and controls
                        HeaderWidget(
                          title: headerConfig['title']!,
                          breadcrumb: headerConfig['breadcrumb']!,
                          currentRole: _stateController.currentRole,
                          subjectCode: _stateController.activeSubjectCode,
                        ),

                        // Central Viewport Router Area
                        Expanded(
                          child: Container(
                            color: const Color(0xFFF8FAFC),
                            child: _renderActiveView(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          // Drawer layout support for tablet/mobile
          drawer: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth > 768) return const SizedBox.shrink();
              return Drawer(
                child: SidebarWidget(
                  currentRoute: _stateController.currentRoute,
                  onNavigate: (route) {
                    _stateController.navigateTo(route);
                    Navigator.of(context).pop(); // dismiss drawer
                  },
                  currentRole: _stateController.currentRole,
                  onRoleChanged: _stateController.setRole,
                  studentName: _stateController.currentStudent?.name,
                  teacherName: _stateController.currentTeacher.name,
                  onLogout: () => _stateController.logout(),
                ),
              );
            },
          ),
        );
      },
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
      case 'discussions':
        return DiscussionsView(state: _stateController);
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
      default:
        return DashboardView(onNavigate: _stateController.navigateTo, state: _stateController);
    }
  }
}
