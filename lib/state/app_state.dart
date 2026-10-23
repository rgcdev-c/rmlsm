import 'package:flutter/foundation.dart';
import '../models/gradebook_models.dart';
import '../services/supabase_service.dart';
import '../services/grade_calculation_service.dart';

class AppStateController extends ChangeNotifier {
  // Global View Navigation State
  String _currentRoute = 'dashboard';
  String _currentRole = 'teacher';

  bool _isAuthenticated = false;
  String? _currentStudentId;
  Student? _currentStudent;

  String get currentRoute => _currentRoute;
  String get currentRole => _currentRole;
  bool get isAuthenticated => _isAuthenticated;
  String? get currentStudentId => _currentStudentId;
  Student? get currentStudent => _currentStudent;
  
  String get activeStudentId => _currentStudentId ?? _activeSectionId;

  void navigateTo(String route) {
    _currentRoute = route;
    notifyListeners();
  }

  void setRole(String role) {
    _currentRole = role;
    notifyListeners();
  }

  Future<bool> handleGoogleSignIn(String email) async {
    final db = SupabaseService.instance;
    final studentRecord = await db.getStudentByEmail(email);
    
    if (studentRecord != null) {
      _currentStudent = studentRecord;
      _currentStudentId = studentRecord.studentId;
      _activeSectionId = studentRecord.sectionId;
      _currentRole = 'student';
      _isAuthenticated = true;
      _currentRoute = 'student-view';
      
      addAuditItem(
        'STUDENT SIGN IN',
        'Student ${studentRecord.name} signed in successfully via Google.',
        studentRecord.name,
      );
      
      notifyListeners();
      return true; // Successfully logged in, profile exists!
    }
    
    return false; // Profile completion required!
  }

  Future<void> registerStudentProfile({
    required String studentId,
    required String firstName,
    required String lastName,
    required String sectionId,
    required String email,
  }) async {
    final newStudent = Student(
      studentId: studentId,
      name: '$firstName $lastName',
      firstName: firstName,
      lastName: lastName,
      email: email,
      sectionId: sectionId,
    );

    final db = SupabaseService.instance;
    await db.upsertStudent(newStudent);

    // Sync state: Add to local array if not exists
    final idx = _students.indexWhere((s) => s.studentId == studentId);
    if (idx != -1) {
      _students[idx] = newStudent;
    } else {
      _students.add(newStudent);
    }

    _currentStudent = newStudent;
    _currentStudentId = studentId;
    _activeSectionId = sectionId;
    _currentRole = 'student';
    _isAuthenticated = true;
    _currentRoute = 'student-view';

    addAuditItem(
      'STUDENT REGISTERED',
      'New Student $firstName $lastName (ID: $studentId) registered and linked to Section $sectionId.',
      '$firstName $lastName',
    );

    notifyListeners();
  }

  void bypassAsTeacher() {
    _isAuthenticated = true;
    _currentRole = 'teacher';
    _currentStudent = null;
    _currentStudentId = null;
    _currentRoute = 'dashboard';
    
    addAuditItem(
      'TEACHER BYPASS',
      'Teacher role selected via bypass auth command center.',
      'Lead Teacher',
    );
    
    notifyListeners();
  }

  Future<void> logout() async {
    _isAuthenticated = false;
    _currentStudent = null;
    _currentStudentId = null;
    _currentRoute = 'dashboard';
    _currentRole = 'teacher';
    
    // Also sign out globally from Supabase to prevent instant auto-relogin loops
    await SupabaseService.instance.signOut();
    
    notifyListeners();
  }

  Future<void> addCourse({
    required String id,
    required String subject,
    required String sectionList,
    required String semester,
    required String schoolYear,
    required String schedule,
    required String inviteCode,
  }) async {
    final newCourse = Course(
      id: id,
      subject: subject,
      section: sectionList,
      semester: semester,
      schoolYear: schoolYear,
      schedule: schedule,
      inviteCode: inviteCode,
      enrolledStudentIds: [],
      modules: [],
      lessons: [],
      attendanceSessions: [],
      activities: [],
      gradeTemplate: const GradeTemplate(
        id: 'default',
        name: 'Standard Weights',
        categories: [],
        rules: [],
      ),
    );

    _courses.add(newCourse);
    await SupabaseService.instance.upsertCourse(newCourse);

    addAuditItem(
      'COURSE CREATED',
      'Created course $subject ($id) with schedule $schedule.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );

    notifyListeners();
  }

  Future<void> archiveCourse(String courseId) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx != -1) {
      final course = _courses[idx];
      final updatedCourse = course.copyWith(isArchived: true);
      _courses[idx] = updatedCourse;
      await SupabaseService.instance.upsertCourse(updatedCourse);

      addAuditItem(
        'COURSE ARCHIVED',
        'Archived course "${course.subject}" (${course.id}).',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );

      notifyListeners();
    }
  }

  Future<void> unarchiveCourse(String courseId) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx != -1) {
      final course = _courses[idx];
      final updatedCourse = course.copyWith(isArchived: false);
      _courses[idx] = updatedCourse;
      await SupabaseService.instance.upsertCourse(updatedCourse);

      addAuditItem(
        'COURSE RESTORED',
        'Restored archived course "${course.subject}" (${course.id}).',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );

      notifyListeners();
    }
  }

  Future<void> deleteCourse(String courseId) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx != -1) {
      final course = _courses[idx];

      // Collect all section IDs for this course before removing sections
      final deletedSectionIds = _sections
          .where((s) => s.courseId == courseId)
          .map((s) => s.id)
          .toSet();

      _courses.removeAt(idx);

      // Clean up local sections belonging to this course
      _sections.removeWhere((s) => s.courseId == courseId);

      // Clean up lessons belonging to this course
      _lessons.removeWhere((l) => l.courseId == courseId);

      // Clean up announcements belonging to this course
      _announcements.removeWhere((a) => a.courseId == courseId);

      // Clean up activities, scores, and attendance belonging to this course's sections
      _activities.removeWhere((a) => deletedSectionIds.contains(a.sectionId));
      _scores.removeWhere((sc) {
        final act = _activities.indexWhere((a) => a.id == sc.activityId);
        // If the activity was already removed, clean the score too
        return act == -1 && deletedSectionIds.isNotEmpty;
      });
      _attendanceSessions.removeWhere((s) => deletedSectionIds.contains(s.sectionId));

      // If the deleted course was active, switch active course
      if (_activeCourseId == courseId) {
        if (_courses.isNotEmpty) {
          _activeCourseId = _courses.first.id;
          final courseSections = _sections.where((s) => s.courseId == _activeCourseId).toList();
          if (courseSections.isNotEmpty) {
            _activeSectionId = courseSections.first.id;
          } else {
            _activeSectionId = '';
          }
        } else {
          _activeCourseId = '';
          _activeSectionId = '';
        }
      }

      await SupabaseService.instance.deleteCourse(courseId);

      addAuditItem(
        'COURSE DELETED',
        'Permanently deleted course "${course.subject}" (${course.id}) and all its associated data.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );

      notifyListeners();
    }
  }


  Future<void> addSection({
    required String id,
    required String name,
    required String courseId,
    required String inviteCode,
  }) async {
    final newSection = Section(
      id: id,
      name: name,
      courseId: courseId,
      inviteCode: inviteCode,
    );

    _sections.add(newSection);
    await SupabaseService.instance.upsertSection(newSection);

    // Also update the course's section string to include the new section name
    final courseIdx = _courses.indexWhere((c) => c.id == courseId);
    if (courseIdx != -1) {
      final course = _courses[courseIdx];
      final currentSections = course.section.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      if (!currentSections.contains(name)) {
        currentSections.add(name);
        final updatedCourse = course.copyWith(section: currentSections.join(', '));
        _courses[courseIdx] = updatedCourse;
        await SupabaseService.instance.upsertCourse(updatedCourse);
      }
    }

    addAuditItem(
      'SECTION CREATED',
      'Created section $name for course $courseId with invite code $inviteCode.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );

    notifyListeners();
  }

  // Core Gradebook Data Registers
  final List<Student> _students = [];
  final List<GradingCategory> _categories = [];
  final List<Activity> _activities = [];
  final List<GradeRecord> _scores = [];
  final List<AuditLogEntry> _auditLog = [];
  final List<Course> _courses = [];
  final List<AttendanceSession> _attendanceSessions = [];
  final List<Section> _sections = [];
  final List<Lesson> _lessons = [];
  final List<Announcement> _announcements = [];
  final List<DiscussionReply> _discussionReplies = [];
  final List<EquivalentGradeRule> _equivalentRules = [];
  GradingSettings _gradingSettings = kDefaultGradingSettings;

  GradingSettings get gradingSettings => _gradingSettings;

  Future<void> saveGradingSettings(GradingSettings s) async {
    final previous = _gradingSettings;
    _gradingSettings = s;
    GradeCalculationService.settings = s;
    await SupabaseService.instance.saveGradingSettings(s);

    addAuditItem(
      'GRADE FORMULA UPDATED',
      'Changed the institution-wide grade computation settings.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: 'base ${previous.transmutationBase.toStringAsFixed(0)} · '
          'MTG ${(previous.midtermShare * 100).toStringAsFixed(0)}%',
      newValue: 'base ${s.transmutationBase.toStringAsFixed(0)} · '
          'MTG ${(s.midtermShare * 100).toStringAsFixed(0)}%',
      sourceLabel: 'Grading Template',
    );
    notifyListeners();
  }

  // Active Multi-Course and Multi-Section State (resolved from DB on first load)
  String _activeCourseId = '';
  String _activeSectionId = '';

  String get activeCourseId => _activeCourseId;
  String get activeSectionId => _activeSectionId;
  List<Section> get sections => List.unmodifiable(_sections);
  List<Student> get allStudents => List.unmodifiable(_students);

  /// Resolves the active Course object from _activeCourseId.
  Course get activeCourse {
    return _courses.firstWhere(
      (c) => c.id == _activeCourseId,
      orElse: () => _courses.isNotEmpty ? _courses.first : const Course(
        id: '',
        subject: 'No Course',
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
        gradeTemplate: GradeTemplate(id: 'default', name: 'Default', categories: [], rules: []),
      ),
    );
  }

  /// Resolves the active Section object from _activeSectionId.
  Section get activeSection {
    return _sections.firstWhere(
      (s) => s.id == _activeSectionId,
      orElse: () => _sections.isNotEmpty ? _sections.first : const Section(
        id: '',
        name: 'No Section',
        courseId: '',
        inviteCode: '',
      ),
    );
  }

  /// Extracts the subject code (e.g. MATH-201) from activeCourse.subject.
  String get activeSubjectCode {
    final sub = activeCourse.subject;
    if (sub.contains(':')) {
      return sub.split(':').first.trim();
    }
    return sub;
  }

  // Dynamic getters filtered by the active section context
  List<Student> get students => List.unmodifiable(_students.where((s) => s.sectionId == _activeSectionId));
  List<GradingCategory> get categories => List.unmodifiable(_categories);
  List<Activity> get activities => List.unmodifiable(_activities.where((a) => a.sectionId == _activeSectionId));
  List<Activity> get allActivities => List.unmodifiable(_activities);
  List<GradeRecord> get scores => List.unmodifiable(_scores);
  List<AuditLogEntry> get auditLog => List.unmodifiable(_auditLog);
  List<Course> get courses => List.unmodifiable(_courses);
  List<AttendanceSession> get attendanceSessions => List.unmodifiable(_attendanceSessions.where((s) => s.sectionId == _activeSectionId));
  List<Lesson> get lessons => List.unmodifiable(_lessons.where((l) => l.sectionId == _activeSectionId));
  List<Lesson> get allLessons => List.unmodifiable(_lessons);
  List<Announcement> get announcements => List.unmodifiable(_announcements.where((a) => a.sectionId == _activeSectionId));
  List<DiscussionReply> get discussionReplies {
    final activeLessonIds = lessons.map((l) => l.id).toSet();
    return List.unmodifiable(_discussionReplies.where((r) => activeLessonIds.contains(r.lessonId)));
  }

  /// Returns all sections belonging to the active course.
  List<Section> get activeCourseSections {
    return _sections.where((sec) => sec.courseId == _activeCourseId).toList();
  }

  // --- DASHBOARD SUMMARY METRICS ---

  /// Student submissions that still need the teacher's attention: online work
  /// that has been handed in but contains at least one answer awaiting a score.
  int get pendingSubmissionCount {
    final activityById = {for (final a in _activities) a.id: a};
    var count = 0;
    for (final rec in _scores) {
      if (rec.answers.isEmpty) continue;
      final act = activityById[rec.activityId];
      if (act == null || !act.isPublished) continue;
      if (rec.answers.any((a) => !a.isGraded)) count++;
    }
    return count;
  }

  /// Graded work that is past its due date but has no score recorded yet.
  int get ungradedPastDueCount {
    var count = 0;
    final now = DateTime.now();
    for (final act in _activities) {
      if (!act.countsTowardGrade) continue;
      final due = DateTime.tryParse(act.date);
      if (due == null || now.isBefore(due)) continue;
      final roster = _students.where((s) => s.sectionId == act.sectionId);
      for (final stud in roster) {
        final rec = _scores.firstWhere(
          (sc) => sc.studentId == stud.studentId && sc.activityId == act.id,
          orElse: () => const GradeRecord(studentId: '', activityId: '', rawScore: -1),
        );
        if (rec.studentId.isEmpty || (rec.rawScore <= 0 && rec.answers.isEmpty && rec.remarks.isEmpty)) {
          count++;
        }
      }
    }
    return count;
  }

  /// Attendance sessions recorded across every section the teacher owns.
  int get attendanceSessionCount => _attendanceSessions.length;

  /// Activities still held as drafts — their scores are not released to students.
  int get unpublishedActivityCount => _activities.where((a) => !a.isPublished).length;

  List<Activity> get unpublishedActivities =>
      List.unmodifiable(_activities.where((a) => !a.isPublished));

  /// Most recent audit entries, for the dashboard activity feed.
  List<AuditLogEntry> recentActivity([int limit = 8]) =>
      List.unmodifiable(_auditLog.take(limit));

  late Teacher _currentTeacher;
  Teacher get currentTeacher => _currentTeacher;

  // Initialize App State — data is loaded entirely from Supabase
  AppStateController() {
    _initPlaceholder();
    _initDatabase();
  }

  /// False until the first database sync has been attempted. Screens use it to
  /// tell "the data is still coming" apart from "no data is ever coming",
  /// instead of showing a spinner that never resolves.
  bool _bootstrapped = false;
  bool get isBootstrapped => _bootstrapped;

  /// False when the app was launched without SUPABASE_URL / SUPABASE_ANON_KEY,
  /// in which case nothing is ever read from or written to the database.
  bool get isDatabaseConnected => SupabaseService.instance.isConfigured;

  Future<void> _initDatabase() async {
    final db = SupabaseService.instance;
    await db.initialize();

    if (db.isConfigured) {
      try {
        await refreshAllData();
      } catch (e) {
        debugPrint('Error syncing with Supabase: $e');
      }
    } else {
      debugPrint(
        'GradeCraft is running without Supabase credentials. Launch with '
        './run.ps1 (or the bundled VS Code configuration) to load saved data.',
      );
    }

    _bootstrapped = true;
    notifyListeners();
  }

  Future<void> refreshAllData() async {
    final db = SupabaseService.instance;
    if (!db.isConfigured) return;
    try {
      final dbTeachers = await db.getTeachers();
      final dbCourses = await db.getCourses();
      final dbSections = await db.getSections();
      final dbStudents = await db.getStudents();
      final dbCategories = await db.getGradingCategories();
      final dbActivities = await db.getActivities();
      final dbScores = await db.getGradeRecords();
      final dbAttendance = await db.getAttendanceSessions();
      final dbAudit = await db.getAuditLogs();
      final dbLessons = await db.getLessons();
      final dbAnnouncements = await db.getAnnouncements();
      final dbReplies = await db.getDiscussionReplies();
      final dbRules = await db.getEquivalentGradeRules();
      final dbSettings = await db.getGradingSettings();

      if (dbTeachers.isNotEmpty) {
        _currentTeacher = dbTeachers.first;
      }
      if (dbCourses.isNotEmpty) {
        _courses.clear();
        _courses.addAll(dbCourses);
      }
      if (dbSections.isNotEmpty) {
        _sections.clear();
        _sections.addAll(dbSections);
      }
      if (dbStudents.isNotEmpty) {
        _students.clear();
        _students.addAll(dbStudents);
      }
      // These collections mirror the database exactly. Replacing them only when
      // the fetch came back non-empty meant a record deleted from another device
      // (or the last row of a table) never disappeared locally.
      _categories
        ..clear()
        ..addAll(dbCategories);
      _activities
        ..clear()
        ..addAll(dbActivities);
      _scores
        ..clear()
        ..addAll(dbScores);
      _attendanceSessions
        ..clear()
        ..addAll(dbAttendance);
      _auditLog
        ..clear()
        ..addAll(dbAudit);
      _lessons
        ..clear()
        ..addAll(dbLessons);
      _announcements
        ..clear()
        ..addAll(dbAnnouncements);
      _discussionReplies
        ..clear()
        ..addAll(dbReplies);
      _equivalentRules
        ..clear()
        ..addAll(dbRules);

      // Applied globally so every screen transmutes grades the same way.
      if (dbSettings != null) {
        _gradingSettings = dbSettings;
        GradeCalculationService.settings = dbSettings;
      }

      // A brand-new installation has no grading template rows at all, which used
      // to make every weight edit a silent no-op. Seed the standard template once.
      if (_categories.isEmpty) {
        await _seedDefaultCategories();
      }

      // Resolve active course and section to valid loaded values
      // (handles cold start where _activeCourseId and _activeSectionId were '' placeholders)
      if (_courses.isNotEmpty) {
        final courseExists = _courses.any((c) => c.id == _activeCourseId);
        if (!courseExists) {
          _activeCourseId = _courses.first.id;
        }
      } else {
        _activeCourseId = '';
        _activeSectionId = '';
      }

      if (_sections.isNotEmpty && _activeCourseId.isNotEmpty) {
        final sectionExists = _sections.any((s) => s.id == _activeSectionId);
        if (!sectionExists) {
          final courseSections = _sections.where((s) => s.courseId == _activeCourseId).toList();
          _activeSectionId = courseSections.isNotEmpty ? courseSections.first.id : '';
        }
      } else if (_activeCourseId.isEmpty) {
        _activeSectionId = '';
      }

      // Handle active persistent Google Auth Session
      final sUser = db.currentUser;
      if (sUser != null && sUser.email != null) {
        final email = sUser.email!;
        final student = await db.getStudentByEmail(email);
        if (student != null) {
          _currentStudent = student;
          _currentStudentId = student.studentId;
          _activeSectionId = student.sectionId;
          _currentRole = 'student';
          _isAuthenticated = true;
          _currentRoute = 'student-view';
          debugPrint('Restored persistent Google Sign-In student session: ${student.name}');
        }
      }
      notifyListeners();
      debugPrint('Successfully refreshed GradeCraft datasets from Supabase!');
    } catch (e) {
      debugPrint('Error refreshing database data: $e');
    }
  }

  /// Writes the standard grading template to the database the first time the
  /// app runs against an empty schema.
  Future<void> _seedDefaultCategories() async {
    _categories.addAll(kDefaultGradingCategories);
    for (final cat in kDefaultGradingCategories) {
      await SupabaseService.instance.upsertGradingCategory(cat);
    }
    debugPrint('Seeded ${kDefaultGradingCategories.length} default grading categories.');
  }

  void _initPlaceholder() {
    // Minimal placeholder Teacher — replaced immediately after DB sync completes
    _currentTeacher = const Teacher(
      id: '',
      name: 'Loading...',
      email: '',
      avatarUrl: '',
      courseIds: [],
    );
    // All other lists start empty — Supabase data is loaded in _initDatabase()
  }


  // Mutators and state modifiers

  void setActiveCourse(String courseId) {
    if (_courses.any((c) => c.id == courseId) && courseId != _activeCourseId) {
      _activeCourseId = courseId;

      // Auto-select the first section of the new course
      final courseSections = _sections.where((s) => s.courseId == courseId).toList();
      if (courseSections.isNotEmpty) {
        _activeSectionId = courseSections.first.id;
      }

      addAuditItem(
        'COURSE SWAPPED',
        'Switched active course context to "$courseId". Sections, roster, and grades re-partitioned.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
      refreshAllData();
    }
  }

  void setActiveSection(String sectionId) {
    if (_sections.any((s) => s.id == sectionId)) {
      _activeSectionId = sectionId;

      // Keep _activeCourseId in sync with the section's parent course
      final section = _sections.firstWhere((s) => s.id == sectionId);
      if (section.courseId != _activeCourseId) {
        _activeCourseId = section.courseId;
      }

      addAuditItem(
        'SECTION SWAPPED',
        'Switched active dashboard view context to section "$sectionId". Roster and grades partitioned.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
      refreshAllData();
    }
  }

  void addActivity(Activity activity, {String? targetSectionId}) {
    final finalSectionId = targetSectionId ?? activity.sectionId;
    // copyWith keeps every field (instructions, availability window, online
    // submission, gradebook linkage, draft state) — rebuilding the object by
    // hand silently dropped them before.
    final sectionedActivity = activity.copyWith(sectionId: finalSectionId);
    _activities.add(sectionedActivity);
    SupabaseService.instance.upsertActivity(sectionedActivity);

    // Automatically assign 0.0 defaults for all students in the target section for this new activity
    final targetStudents = _students.where((s) => s.sectionId == finalSectionId).toList();
    for (var stud in targetStudents) {
      final gr = GradeRecord(
        studentId: stud.studentId,
        activityId: sectionedActivity.id,
        rawScore: 0.0,
      );
      _scores.add(gr);
      SupabaseService.instance.upsertGradeRecord(gr);
    }

    addAuditItem(
      sectionedActivity.isPublished ? 'ACTIVITY CREATED' : 'ACTIVITY DRAFTED',
      'Created ${sectionedActivity.isPublished ? 'published' : 'draft'} activity "${activity.title}" '
          '(HPS: ${activity.hps.toInt()}) in category ${activity.categoryName} assigned to Section $finalSectionId.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      newValue: 'HPS ${activity.hps.toInt()} · ${activity.categoryName}',
      sourceId: sectionedActivity.id,
      sourceLabel: activity.title,
    );

    notifyListeners();
  }

  Future<void> deleteActivity(String activityId) async {
    _activities.removeWhere((a) => a.id == activityId);
    _scores.removeWhere((sc) => sc.activityId == activityId);
    await SupabaseService.instance.deleteActivity(activityId);
    notifyListeners();
  }

  Future<void> updateActivity(Activity activity) async {
    final idx = _activities.indexWhere((a) => a.id == activity.id);
    if (idx != -1) {
      _activities[idx] = activity;
    } else {
      _activities.add(activity);
    }
    await SupabaseService.instance.upsertActivity(activity);
    notifyListeners();
  }

  void saveStudentScore(String studentId, String activityId, double rawScore, {List<QuizSubmissionAnswer> answers = const [], String remarks = ''}) {
    final act = _activities.firstWhere((a) => a.id == activityId, orElse: () => Activity(id: activityId, title: 'Activity', categoryName: 'General', hps: 100, date: '', period: GradingPeriod.midterm, sectionId: ''));
    final stud = _students.firstWhere((s) => s.studentId == studentId, orElse: () => Student(studentId: studentId, name: studentId));

    // Capture the prior value before it is replaced, so the audit trail can show
    // what the gradebook cell actually changed from.
    final existingIdx = _scores.indexWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final String previous = existingIdx == -1
        ? '—'
        : '${_trim(_scores[existingIdx].rawScore)}/${_trim(act.hps)}';

    _scores.removeWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final gr = GradeRecord(
      studentId: studentId,
      activityId: activityId,
      rawScore: rawScore,
      remarks: remarks,
      answers: answers,
    );
    _scores.add(gr);
    SupabaseService.instance.upsertGradeRecord(gr);

    addAuditItem(
      'GRADE POSTED',
      'Recorded score for ${stud.name} on "${act.title}" (${act.categoryName}, ${_periodLabel(act.period)}).',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: previous,
      newValue: '${_trim(rawScore)}/${_trim(act.hps)}',
      sourceId: act.id,
      sourceLabel: act.title,
      targetStudent: stud.name,
    );

    notifyListeners();
  }

  void updateActivityHps(String activityId, double newHps) {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx != -1) {
      final oldAct = _activities[idx];
      final updatedAct = oldAct.copyWith(hps: newHps);
      _activities[idx] = updatedAct;
      SupabaseService.instance.upsertActivity(updatedAct);

      addAuditItem(
        'HPS UPDATED',
        'Updated Highest Possible Score for "${oldAct.title}".',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
        previousValue: 'HPS ${_trim(oldAct.hps)}',
        newValue: 'HPS ${_trim(newHps)}',
        sourceId: oldAct.id,
        sourceLabel: oldAct.title,
      );

      notifyListeners();
    }
  }

  /// Re-points an activity at a different grading category and/or period.
  void remapActivity(String activityId, {String? categoryName, GradingPeriod? period}) {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx == -1) return;
    final oldAct = _activities[idx];
    final updated = oldAct.copyWith(categoryName: categoryName, period: period);
    _activities[idx] = updated;
    SupabaseService.instance.upsertActivity(updated);

    addAuditItem(
      'CATEGORY REMAPPED',
      'Changed the gradebook column "${oldAct.title}" feeds into.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: '${oldAct.categoryName} · ${_periodLabel(oldAct.period)}',
      newValue: '${updated.categoryName} · ${_periodLabel(updated.period)}',
      sourceId: oldAct.id,
      sourceLabel: oldAct.title,
    );
    notifyListeners();
  }

  /// Publishes a draft activity (or returns a published one to draft).
  void setActivityPublished(String activityId, bool published) {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx == -1) return;
    final oldAct = _activities[idx];
    if (oldAct.isPublished == published) return;
    final updated = oldAct.copyWith(isPublished: published);
    _activities[idx] = updated;
    SupabaseService.instance.upsertActivity(updated);

    addAuditItem(
      published ? 'GRADES PUBLISHED' : 'RETURNED TO DRAFT',
      published
          ? 'Published "${oldAct.title}" — its scores now count toward computed grades and are visible to students.'
          : 'Returned "${oldAct.title}" to draft — its scores are withheld from students and excluded from computation.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: oldAct.isPublished ? 'Published' : 'Draft',
      newValue: published ? 'Published' : 'Draft',
      sourceId: oldAct.id,
      sourceLabel: oldAct.title,
    );
    notifyListeners();
  }

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  static String _periodLabel(GradingPeriod p) {
    switch (p) {
      case GradingPeriod.prelim:
        return 'Prelim';
      case GradingPeriod.midterm:
        return 'Midterm';
      case GradingPeriod.finalPeriod:
        return 'Final Term';
    }
  }

  void saveAttendanceSession(AttendanceSession session) {
    final sectionedSession = session.copyWith(sectionId: _activeSectionId);

    final idx = _attendanceSessions.indexWhere((s) => s.id == sectionedSession.id);
    if (idx != -1) {
      _attendanceSessions[idx] = sectionedSession;
    } else {
      _attendanceSessions.add(sectionedSession);
    }
    SupabaseService.instance.upsertAttendanceSession(sectionedSession);

    final present = sectionedSession.records.values
        .where((s) => s == AttendanceStatus.present)
        .length;

    addAuditItem(
      'ATTENDANCE LOGGED',
      'Saved attendance session "${session.title}" (${session.date}) on the '
          '${_periodLabel(sectionedSession.period)} sheet — $present of '
          '${session.records.length} present.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      newValue: '$present/${session.records.length} present',
      sourceId: sectionedSession.id,
      sourceLabel: session.title,
    );

    // Attendance feeds the gradebook the moment a session is saved — the AT
    // column's HPS is the number of sessions held, exactly as in the template.
    if (attendanceLinked) {
      syncAttendanceToGradebook(silent: true);
    }

    notifyListeners();
  }

  Future<void> deleteAttendanceSession(String sessionId) async {
    final idx = _attendanceSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final removed = _attendanceSessions.removeAt(idx);
    await SupabaseService.instance.deleteAttendanceSession(sessionId);

    addAuditItem(
      'ATTENDANCE DELETED',
      'Removed attendance session "${removed.title}" (${removed.date}). '
          'The ${_periodLabel(removed.period)} attendance column was recomputed.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: '${removed.records.length} marks',
      newValue: '—',
      sourceId: removed.id,
      sourceLabel: removed.title,
    );

    if (attendanceLinked) syncAttendanceToGradebook(silent: true);
    notifyListeners();
  }

  /// Whether attendance should feed the gradebook at all. Mirrors the
  /// "Attendance" category being present in the grading template.
  bool _attendanceLinked = true;
  bool get attendanceLinked => _attendanceLinked;

  double _attendanceLateWeight = 0.8;
  double _attendanceExcusedWeight = 1.0;

  double get attendanceLateWeight => _attendanceLateWeight;
  double get attendanceExcusedWeight => _attendanceExcusedWeight;

  void setAttendanceLinkage({
    bool? linked,
    double? lateWeight,
    double? excusedWeight,
  }) {
    _attendanceLinked = linked ?? _attendanceLinked;
    _attendanceLateWeight = lateWeight ?? _attendanceLateWeight;
    _attendanceExcusedWeight = excusedWeight ?? _attendanceExcusedWeight;
    if (_attendanceLinked) {
      syncAttendanceToGradebook(silent: true);
    }
    notifyListeners();
  }

  /// Number of attendance sessions held for the active section in a period —
  /// this is the HPS of that period's AT column.
  int attendanceSessionCountFor(GradingPeriod period) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return _attendanceSessions
        .where((s) =>
            s.sectionId == _activeSectionId &&
            (s.period == GradingPeriod.prelim ? GradingPeriod.midterm : s.period) == target)
        .length;
  }

  /// Rebuilds the AT column of each grading period from the attendance register.
  ///
  /// Mirrors the template: the AT column's HPS is the number of sessions held
  /// in that term (11 midterm / 5 final in the sample sheet) and a student's raw
  /// score is the number of those sessions they attended. Late and excused marks
  /// are weighted per the linkage settings.
  void syncAttendanceToGradebook({
    double lateWeight = -1,
    double excusedWeight = -1,
    bool silent = false,
  }) {
    final late = lateWeight >= 0 ? lateWeight : _attendanceLateWeight;
    final excused = excusedWeight >= 0 ? excusedWeight : _attendanceExcusedWeight;

    final activeSessions =
        _attendanceSessions.where((s) => s.sectionId == _activeSectionId).toList();
    final activeStudents =
        _students.where((s) => s.sectionId == _activeSectionId).toList();

    // Group the register by the sheet each session belongs to.
    final byPeriod = <GradingPeriod, List<AttendanceSession>>{};
    for (final s in activeSessions) {
      final p = s.period == GradingPeriod.prelim ? GradingPeriod.midterm : s.period;
      byPeriod.putIfAbsent(p, () => []).add(s);
    }
    if (byPeriod.isEmpty) return;

    for (final entry in byPeriod.entries) {
      final period = entry.key;
      final sessions = entry.value;

      // HPS == number of class meetings held this term.
      final double hps = sessions.length.toDouble();
      final attActivityId = 'att_${_activeSectionId}_${period.name}';
      final existingIdx = _activities.indexWhere((a) => a.id == attActivityId);

      final latestDate = sessions.map((s) => s.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

      final attActivity = existingIdx == -1
          ? Activity(
              id: attActivityId,
              title: 'Attendance (${sessions.length} sessions)',
              categoryName: 'Attendance',
              hps: hps,
              date: latestDate,
              period: period,
              sectionId: _activeSectionId,
              activityType: 'Attendance-based activity',
            )
          : _activities[existingIdx].copyWith(
              hps: hps,
              date: latestDate,
              title: 'Attendance (${sessions.length} sessions)',
              sectionId: _activeSectionId,
            );

      if (existingIdx == -1) {
        _activities.add(attActivity);
      } else {
        _activities[existingIdx] = attActivity;
      }
      SupabaseService.instance.upsertActivity(attActivity);

      for (final stud in activeStudents) {
        double earned = 0.0;
        var absences = 0;

        for (final session in sessions) {
          final status = session.records[stud.studentId];
          // An unmarked student is treated as absent for that meeting, so the
          // denominator always equals the number of sessions held.
          switch (status) {
            case AttendanceStatus.present:
              earned += 1.0;
              break;
            case AttendanceStatus.late:
              earned += late;
              break;
            case AttendanceStatus.excused:
              earned += excused;
              break;
            case AttendanceStatus.absent:
            case null:
              absences++;
              break;
          }
        }

        _scores.removeWhere(
            (sc) => sc.studentId == stud.studentId && sc.activityId == attActivityId);
        final gr = GradeRecord(
          studentId: stud.studentId,
          activityId: attActivityId,
          rawScore: double.parse(earned.toStringAsFixed(2)),
          remarks: 'Attended ${earned.toStringAsFixed(earned == earned.roundToDouble() ? 0 : 2)}'
              ' of ${sessions.length} sessions'
              '${absences > 0 ? ' · $absences absent' : ''}',
        );
        _scores.add(gr);
        SupabaseService.instance.upsertGradeRecord(gr);
      }
    }

    if (silent) return;

    final summary = byPeriod.entries
        .map((e) => '${_periodLabel(e.key)} ${e.value.length} sessions')
        .join(' · ');

    addAuditItem(
      'ATTENDANCE SYNCED',
      'Rebuilt the attendance column of each grading period from the register.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      newValue: summary,
      sourceLabel: 'Attendance',
    );

    notifyListeners();
  }
  // --- GRADING TEMPLATE: CATEGORIES ---

  /// Sets a category weight, creating the category when it does not exist yet.
  /// The previous implementation was a silent no-op on any installation whose
  /// grading_categories table had not been seeded.
  void updateCategoryWeight(String name, double percent, GradingPeriod period, {bool silent = false}) {
    final idx = _categories.indexWhere(
        (c) => c.name.toLowerCase() == name.toLowerCase() && c.period == period);
    final updatedCat = GradingCategory(name: name, weight: percent / 100.0, period: period);
    final String previous = idx == -1 ? '—' : '${(_categories[idx].weight * 100).toStringAsFixed(0)}%';

    if (idx != -1) {
      _categories[idx] = updatedCat;
    } else {
      _categories.add(updatedCat);
    }
    SupabaseService.instance.upsertGradingCategory(updatedCat);

    if (!silent) {
      addAuditItem(
        'FORMULA EDIT',
        'Altered the "$name" component weight for the ${_periodLabel(period)} period.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
        previousValue: previous,
        newValue: '${percent.toStringAsFixed(0)}%',
        sourceLabel: '$name (${_periodLabel(period)})',
      );
      notifyListeners();
    }
  }

  /// Applies a whole set of category weights at once and logs a single entry.
  void saveGradingTemplate(List<GradingCategory> updated) {
    final before = <String, double>{
      for (final c in _categories) '${c.name}|${c.period.name}': c.weight * 100.0
    };

    for (final cat in updated) {
      updateCategoryWeight(cat.name, cat.weight * 100.0, cat.period, silent: true);
    }

    final changed = updated
        .where((c) => (before['${c.name}|${c.period.name}'] ?? -1) != c.weight * 100.0)
        .map((c) => '${c.name} ${_periodLabel(c.period)} '
            '${(before['${c.name}|${c.period.name}'] ?? 0).toStringAsFixed(0)}%→${(c.weight * 100).toStringAsFixed(0)}%')
        .toList();

    addAuditItem(
      'TEMPLATE UPDATE',
      'Applied grading template weights across ${updated.length} categories.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: changed.isEmpty ? '' : 'unchanged where not listed',
      newValue: changed.isEmpty ? 'No weight changes' : changed.join(' · '),
      sourceLabel: 'Grading Template',
    );

    notifyListeners();
  }

  /// Adds a teacher-defined category (e.g. Projects, Portfolio, Fieldwork).
  /// Custom categories participate in the computation exactly like built-in ones.
  bool addGradingCategory(String name, double percent, GradingPeriod period) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final exists = _categories
        .any((c) => c.name.toLowerCase() == trimmed.toLowerCase() && c.period == period);
    if (exists) return false;

    final cat = GradingCategory(name: trimmed, weight: percent / 100.0, period: period);
    _categories.add(cat);
    SupabaseService.instance.upsertGradingCategory(cat);

    addAuditItem(
      'CATEGORY ADDED',
      'Added the "$trimmed" grading category to the ${_periodLabel(period)} period.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: '—',
      newValue: '$trimmed at ${percent.toStringAsFixed(0)}%',
      sourceLabel: trimmed,
    );
    notifyListeners();
    return true;
  }

  /// Removes a category. Built-in examination categories cannot be removed
  /// because the period computation is defined in terms of them.
  bool deleteGradingCategory(String name, GradingPeriod period) {
    if (isExamCategory(name)) return false;
    final idx = _categories.indexWhere(
        (c) => c.name.toLowerCase() == name.toLowerCase() && c.period == period);
    if (idx == -1) return false;

    final removed = _categories.removeAt(idx);
    SupabaseService.instance.deleteGradingCategory(removed.name, period);

    addAuditItem(
      'CATEGORY REMOVED',
      'Removed the "$name" grading category from the ${_periodLabel(period)} period. '
          'Activities mapped to it no longer contribute to the computed grade.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: '$name at ${(removed.weight * 100).toStringAsFixed(0)}%',
      newValue: '—',
      sourceLabel: name,
    );
    notifyListeners();
    return true;
  }

  /// All category names known for a period, in template order.
  List<GradingCategory> categoriesForPeriod(GradingPeriod period) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return _categories
        .where((c) => (c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period) == target)
        .toList();
  }

  // --- GRADING TEMPLATE: TRANSMUTATION TABLE ---

  List<EquivalentGradeRule> get equivalentRules =>
      List.unmodifiable(_equivalentRules.isEmpty ? kDefaultEquivalentGradeRules : _equivalentRules);

  Future<void> saveEquivalentRules(List<EquivalentGradeRule> rules) async {
    final sorted = [...rules]..sort((a, b) => b.minPercentage.compareTo(a.minPercentage));
    _equivalentRules
      ..clear()
      ..addAll(sorted);
    await SupabaseService.instance.replaceEquivalentGradeRules(sorted);

    addAuditItem(
      'GRADE SCALE UPDATED',
      'Saved the equivalent grade and remarks transmutation table (${sorted.length} bands).',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      newValue: sorted
          .map((r) => '${r.minPercentage.toStringAsFixed(1)}-${r.maxPercentage.toStringAsFixed(1)}→${r.numericGrade.toStringAsFixed(2)}')
          .join(' · '),
      sourceLabel: 'Transmutation Table',
    );
    notifyListeners();
  }

  Future<void> restoreDefaultEquivalentRules() async {
    await saveEquivalentRules(List.of(kDefaultEquivalentGradeRules));
  }

  // --- STUDENT GRADE VISIBILITY ---

  /// Whether students of [courseId] may see their computed standing.
  bool gradesVisibleFor(String courseId) {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return true;
    return _courses[idx].showGradesToStudents;
  }

  bool get activeCourseGradesVisible => gradesVisibleFor(_activeCourseId);

  Future<void> setGradeVisibility(String courseId, bool visible) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    final course = _courses[idx];
    if (course.showGradesToStudents == visible) return;

    final updated = course.copyWith(showGradesToStudents: visible);
    _courses[idx] = updated;
    await SupabaseService.instance.upsertCourse(updated);

    addAuditItem(
      'GRADE VISIBILITY',
      visible
          ? 'Released computed grade standing to students of "${course.subject}".'
          : 'Hid computed grade standing from students of "${course.subject}".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: course.showGradesToStudents ? 'Visible' : 'Hidden',
      newValue: visible ? 'Visible' : 'Hidden',
      sourceLabel: course.subject,
    );
    notifyListeners();
  }

  void enrollStudentInCourse(String studentId, String courseId) {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx != -1) {
      final course = _courses[idx];
      if (!course.enrolledStudentIds.contains(studentId)) {
        final updatedStudents = List<String>.from(course.enrolledStudentIds)..add(studentId);

        final updatedCourse = course.copyWith(enrolledStudentIds: updatedStudents);
        _courses[idx] = updatedCourse;
        SupabaseService.instance.upsertCourse(updatedCourse);

        notifyListeners();
      }
    }
  }

  bool joinCourseWithInviteCode(String studentId, String inviteCode) {
    final sanitizedCode = inviteCode.trim().toUpperCase();

    // Check if inviteCode matches any Section invite code first!
    final secIdx = _sections.indexWhere((s) => s.inviteCode.toUpperCase() == sanitizedCode);
    if (secIdx != -1) {
      final section = _sections[secIdx];
      final courseIdx = _courses.indexWhere((c) => c.id == section.courseId);
      if (courseIdx != -1) {
        final course = _courses[courseIdx];
        if (!course.enrolledStudentIds.contains(studentId)) {
          final updatedStudents = List<String>.from(course.enrolledStudentIds)..add(studentId);

          final updatedStudent = Student(
            studentId: studentId,
            name: _currentStudent?.name ?? 'Joined Student $studentId',
            inviteCodeUsed: inviteCode,
            sectionId: section.id,
            firstName: _currentStudent?.firstName ?? '',
            lastName: _currentStudent?.lastName ?? '',
          );

          final sIdx = _students.indexWhere((s) => s.studentId == studentId);
          if (sIdx != -1) {
            _students[sIdx] = updatedStudent;
          } else {
            _students.add(updatedStudent);
          }

          _currentStudent = updatedStudent;
          _activeSectionId = section.id;
          SupabaseService.instance.upsertStudent(updatedStudent);

          final updatedCourse = course.copyWith(enrolledStudentIds: updatedStudents);
          _courses[courseIdx] = updatedCourse;
          SupabaseService.instance.upsertCourse(updatedCourse);

          addAuditItem(
            'STUDENT ENROLLED',
            'Student $studentId joined Section "${section.name}" of "${course.subject}" using code "$inviteCode".',
            'System Auto-Enroll',
          );

          notifyListeners();
          return true;
        }
      }
    }

    // Fallback: Check if inviteCode matches Course overall invite code
    final idx = _courses.indexWhere((c) => c.inviteCode.toUpperCase() == sanitizedCode);
    if (idx != -1) {
      final course = _courses[idx];
      if (!course.enrolledStudentIds.contains(studentId)) {
        final updatedStudents = List<String>.from(course.enrolledStudentIds)..add(studentId);

        if (!_students.any((s) => s.studentId == studentId)) {
          // Assign to the first available section of this course
          final courseSection = _sections.firstWhere(
            (s) => s.courseId == course.id,
            orElse: () => Section(id: '', name: '', courseId: course.id, inviteCode: ''),
          );
          final newStudent = Student(
            studentId: studentId,
            name: _currentStudent?.name ?? 'Joined Student $studentId',
            inviteCodeUsed: inviteCode,
            sectionId: courseSection.id,
            firstName: _currentStudent?.firstName ?? '',
            lastName: _currentStudent?.lastName ?? '',
          );
          _students.add(newStudent);
          SupabaseService.instance.upsertStudent(newStudent);
        }

        final updatedCourse = course.copyWith(enrolledStudentIds: updatedStudents);
        _courses[idx] = updatedCourse;
        SupabaseService.instance.upsertCourse(updatedCourse);

        addAuditItem(
          'STUDENT ENROLLED',
          'Student $studentId joined first available section of "${course.subject}" using overall code "$inviteCode".',
          'System Auto-Enroll',
        );

        notifyListeners();
        return true;
      }
    }
    return false;
  }

  void addAuditItem(
    String category,
    String description,
    String actor, {
    String previousValue = '',
    String newValue = '',
    String sourceId = '',
    String sourceLabel = '',
    String targetStudent = '',
  }) {
    final now = DateTime.now();
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final timeStr =
        '${now.month}/${now.day}/${now.year}, $hour12:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}';

    final entry = AuditLogEntry(
      timestamp: timeStr,
      category: category,
      description: description,
      actor: actor,
      status: 'SUCCESS',
      previousValue: previousValue,
      newValue: newValue,
      sourceId: sourceId,
      sourceLabel: sourceLabel,
      targetStudent: targetStudent,
    );
    _auditLog.insert(0, entry);
    SupabaseService.instance.addAuditLog(entry);
  }

  Future<void> addLesson(Lesson lesson) async {
    _lessons.add(lesson);
    await SupabaseService.instance.upsertLesson(lesson);
    
    addAuditItem(
      'LESSON CREATED',
      'Created lesson "${lesson.title}" for section ${lesson.sectionId}.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
  }

  Future<void> updateLesson(Lesson lesson) async {
    final idx = _lessons.indexWhere((l) => l.id == lesson.id);
    if (idx != -1) {
      _lessons[idx] = lesson;
      await SupabaseService.instance.upsertLesson(lesson);
      
      addAuditItem(
        'LESSON UPDATED',
        'Updated lesson "${lesson.title}" metadata.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
    }
  }

  Future<void> deleteLesson(String lessonId) async {
    final idx = _lessons.indexWhere((l) => l.id == lessonId);
    if (idx != -1) {
      final lesson = _lessons[idx];
      _lessons.removeAt(idx);
      await SupabaseService.instance.deleteLesson(lessonId);
      
      addAuditItem(
        'LESSON DELETED',
        'Deleted lesson "${lesson.title}" from course.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
    }
  }

  // --- ANNOUNCEMENT MUTATORS ---

  Future<void> addAnnouncement(Announcement announcement) async {
    _announcements.add(announcement);
    await SupabaseService.instance.upsertAnnouncement(announcement);
    addAuditItem(
      'ANNOUNCEMENT CREATED',
      'Created announcement "${announcement.title}" for section ${announcement.sectionId}.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
  }

  Future<void> deleteAnnouncement(String announcementId) async {
    final idx = _announcements.indexWhere((a) => a.id == announcementId);
    if (idx != -1) {
      final ann = _announcements[idx];
      _announcements.removeAt(idx);
      await SupabaseService.instance.deleteAnnouncement(announcementId);
      addAuditItem(
        'ANNOUNCEMENT DELETED',
        'Deleted announcement "${ann.title}".',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
    }
  }

  // --- DISCUSSION REPLY MUTATORS ---

  Future<void> addDiscussionReply(DiscussionReply reply) async {
    _discussionReplies.add(reply);
    await SupabaseService.instance.upsertDiscussionReply(reply);
    addAuditItem(
      'DISCUSSION REPLY POSTED',
      'Student "${reply.studentName}" replied to discussion prompt for lesson ${reply.lessonId}.',
      reply.studentName,
    );
    notifyListeners();
  }

  Future<void> deleteDiscussionReply(String replyId) async {
    final idx = _discussionReplies.indexWhere((r) => r.id == replyId);
    if (idx != -1) {
      final reply = _discussionReplies[idx];
      _discussionReplies.removeAt(idx);
      await SupabaseService.instance.deleteDiscussionReply(replyId);
      addAuditItem(
        'DISCUSSION REPLY DELETED',
        'Deleted discussion reply by ${reply.studentName}.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
      notifyListeners();
    }
  }
}
