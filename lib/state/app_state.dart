import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/gradebook_models.dart';
import '../models/syllabus_model.dart';
import '../services/export_service.dart';
import '../services/supabase_service.dart';
import '../services/grade_calculation_service.dart';
import '../services/load_assignment_parser.dart';
import '../utils/date_format.dart';

typedef HeaderNotification = ({
  String id,
  String kind,
  String title,
  String body,
  String time,
  String sectionId,
  String route,
});

const String kSuperAdminEmail = 'romarkcacho@grc.edu.ph';

class AppStateController extends ChangeNotifier {
  // Global View Navigation State
  String _currentRoute = 'dashboard';

  /// One-shot hint: Class Page rows set this so ActivitiesView opens that activity.
  String? pendingActivityId;
  String _currentRole = 'teacher';
  String _activePersona = 'teacher'; // 'super_admin' | 'program_head' | 'teacher' | 'student'
  String _authenticatedEmail = '';

  bool _isAuthenticated = false;
  bool _isRefreshing = false;
  Timer? _realtimeDebounce;
  Timer? _livePollTimer;
  Timer? _studentSessionTimer;
  DateTime? _lastSessionTick;
  String? _currentStudentId;
  Student? _currentStudent;
  String? _previewStudentId;

  String get currentRoute => _currentRoute;
  String get currentRole => _currentRole;
  String get activePersona => _activePersona;
  bool get isSuperAdmin =>
      _currentStudent == null &&
      (_authenticatedEmail.toLowerCase() == kSuperAdminEmail ||
          _currentTeacher.role == 'super_admin');
  bool get isProgramHead => _activePersona == 'program_head';
  bool get hasProgramHeadRole =>
      _currentStudent == null && _currentTeacher.role == 'program_head';
  bool get isReadOnlyMonitor => _activePersona == 'program_head';
  bool get isAuthenticated => _isAuthenticated;
  bool get isRefreshing => _isRefreshing;
  bool get isSignedInAsTeacher => _isAuthenticated && _currentStudent == null;
  String? get currentStudentId => _currentStudentId;
  Student? get currentStudent => _currentStudent;

  /// Resolves the student shown in Student View / Grade Summary: the signed-in
  /// student, or the teacher-selected preview student (defaulting to the first
  /// enrolled student in the active section, or first registered student).
  String get activeStudentId {
    if (_currentStudentId != null) return _currentStudentId!;
    if (_previewStudentId != null &&
        _students.any((s) => s.studentId == _previewStudentId)) {
      return _previewStudentId!;
    }
    final sectionStudents = students;
    if (sectionStudents.isNotEmpty) return sectionStudents.first.studentId;
    return _students.isNotEmpty ? _students.first.studentId : '';
  }

  Student? get activeStudent {
    if (_currentStudent != null) return _currentStudent;
    final id = activeStudentId;
    if (id.isEmpty) return null;
    for (final s in _students) {
      if (s.studentId == id) return s;
    }
    return null;
  }

  void setPreviewStudent(String studentId) {
    if (_previewStudentId == studentId) return;
    _previewStudentId = studentId;
    final enrolled = enrolledSectionIdsFor(studentId);
    if (enrolled.isNotEmpty && !enrolled.contains(_activeSectionId)) {
      setActiveSection(enrolled.first);
      return;
    }
    notifyListeners();
  }

  void navigateTo(String route) {
    _currentRoute = route;
    if (route == 'gradebook' && isProgramHead) {
      final assignedIds = _teachers.expand((t) => t.courseIds).toSet();
      if (!assignedIds.contains(_activeCourseId)) {
        final firstAssigned = _courses.where((c) => !c.isArchived && assignedIds.contains(c.id));
        if (firstAssigned.isNotEmpty) {
          setActiveCourse(firstAssigned.first.id);
          return;
        }
      }
    }
    notifyListeners();
  }

  void setRole(String role) {
    _currentRole = role;
    if (!isSuperAdmin) {
      _activePersona = role;
    }
    notifyListeners();
  }

  /// Role switcher: Super Admin can pick any of the 4 personas; a Program Head
  /// who also teaches can switch between 'program_head' and 'teacher'.
  void setPersona(String persona) {
    final allowed = isSuperAdmin ||
        (hasProgramHeadRole && (persona == 'program_head' || persona == 'teacher'));
    if (!allowed) return;
    _activePersona = persona;
    if (persona == 'student') {
      _currentRole = 'student';
      _currentRoute = 'student-view';
    } else if (persona == 'program_head') {
      _currentRole = 'teacher';
      _currentRoute = 'faculty-monitor';
    } else if (persona == 'super_admin') {
      _currentRole = 'teacher';
      _currentRoute = 'admin-accounts';
      refreshAllData();
    } else {
      _currentRole = 'teacher';
      if (_currentRoute == 'student-view' ||
          _currentRoute == 'student-grade-summary' ||
          _currentRoute == 'faculty-monitor' ||
          _currentRoute == 'admin-accounts') {
        _currentRoute = 'dashboard';
      }
      // Snap active course/section to one of this professor's assigned subjects.
      final visible = courses;
      if (visible.isNotEmpty && !visible.any((c) => c.id == _activeCourseId)) {
        _activeCourseId = visible.first.id;
        final secs = _sections.where((s) => s.courseId == _activeCourseId).toList();
        _activeSectionId = secs.isNotEmpty ? secs.first.id : '';
      } else if (visible.isEmpty) {
        _activeCourseId = '';
        _activeSectionId = '';
      }
      refreshAllData();
    }
    notifyListeners();
  }

  Future<bool> handleGoogleSignIn(String email) async {
    final db = SupabaseService.instance;
    final cleanEmail = email.trim().toLowerCase();
    // Load sections/courses/grades now that we have an authenticated session.
    await refreshAllData();

    // Check if this Google account was pre-registered as a Teacher / Program Head.
    final teacherRecord = await db.getTeacherByEmail(cleanEmail);
    if (teacherRecord != null) {
      await handleTeacherSignIn(
        userId: teacherRecord.id,
        email: cleanEmail,
        displayName: teacherRecord.name,
      );
      return true;
    }

    final studentRecord = await db.getStudentByEmail(cleanEmail);
    
    if (studentRecord != null) {
      _currentStudent = studentRecord;
      _currentStudentId = studentRecord.studentId;
      final enrolled = enrolledSectionIdsFor(studentRecord.studentId);
      _activeSectionId = studentRecord.sectionId.isNotEmpty
          ? studentRecord.sectionId
          : (enrolled.isNotEmpty ? enrolled.first : '');
      final matchedSec = _sections.where((s) => s.id == _activeSectionId);
      _activeCourseId = matchedSec.isNotEmpty ? matchedSec.first.courseId : '';
      _currentRole = 'student';
      _activePersona = 'student';
      _isAuthenticated = true;
      _currentRoute = 'student-view';
      await refreshAllData();
      _startStudentSessionTracking(studentRecord.studentId);
      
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

  Future<void> handleTeacherSignIn({
    required String userId,
    required String email,
    String? displayName,
  }) async {
    final db = SupabaseService.instance;
    var teacher = await db.getTeacherByEmail(email);
    if (teacher == null) {
      final fallbackName = (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : email.split('@').first;
      teacher = Teacher(
        id: userId,
        name: fallbackName,
        email: email,
        avatarUrl: '',
        courseIds: const [],
      );
      await db.upsertTeacher(teacher);
    }

    _authenticatedEmail = email;
    _currentTeacher = teacher;
    _currentRole = 'teacher';
    _activePersona = isSuperAdmin
        ? 'super_admin'
        : (teacher.role == 'program_head' ? 'program_head' : 'teacher');
    _currentStudent = null;
    _currentStudentId = null;
    _previewStudentId = null;
    _isAuthenticated = true;
    _currentRoute = _activePersona == 'super_admin'
        ? 'admin-accounts'
        : (_activePersona == 'program_head' ? 'faculty-monitor' : 'dashboard');

    await refreshAllData();
    _currentTeacher = teacher;

    addAuditItem(
      'TEACHER SIGN IN',
      'Teacher ${teacher.name} signed in.',
      teacher.name,
    );

    notifyListeners();
  }

  Future<void> registerStudentProfile({
    required String studentId,
    required String firstName,
    required String lastName,
    String middleInitial = '',
    required String sectionId,
    required String email,
    bool completeSignIn = true,
  }) async {
    final cleanId = studentId.trim();
    final cleanEmail = email.trim();
    final existingIdx =
        _students.indexWhere((s) => s.studentId.toLowerCase() == cleanId.toLowerCase());
    final existing = existingIdx != -1 ? _students[existingIdx] : null;
    if (existing != null &&
        existing.email.trim().isNotEmpty &&
        existing.email.trim().toLowerCase() != cleanEmail.toLowerCase()) {
      throw StateError(
        'Student ID $cleanId is already linked to another Google account. '
        'Ask your professor or Admin to reset it.',
      );
    }

    final parts = Student.normalizeNameParts(
      firstName: firstName.trim().isNotEmpty ? firstName : (existing?.firstName ?? ''),
      lastName: lastName.trim().isNotEmpty ? lastName : (existing?.lastName ?? ''),
      middleInitial: middleInitial.trim().isNotEmpty
          ? middleInitial
          : (existing?.middleInitial ?? ''),
      fallbackName: existing?.name ?? '',
    );
    final cleanFirst = parts.first;
    final cleanLast = parts.last;
    final cleanMiddle = parts.middle;
    final formattedName = Student.formatRosterName(
      firstName: cleanFirst,
      lastName: cleanLast,
      middleInitial: cleanMiddle,
    );
    final resolvedSectionId = sectionId.isNotEmpty ? sectionId : (existing?.sectionId ?? '');
    var newStudent = Student(
      studentId: existing?.studentId ?? cleanId,
      name: formattedName,
      firstName: cleanFirst,
      lastName: cleanLast,
      middleInitial: cleanMiddle,
      email: cleanEmail,
      sectionId: resolvedSectionId,
      inviteCodeUsed: existing?.inviteCodeUsed ?? '',
      lastLoginAt: existing?.lastLoginAt,
      totalLoginSeconds: existing?.totalLoginSeconds ?? 0,
    );

    final db = SupabaseService.instance;
    if (db.isConfigured) {
      try {
        newStudent = await db.claimStudentProfile(
          studentId: newStudent.studentId,
          firstName: cleanFirst,
          lastName: cleanLast,
          formattedName: formattedName,
          sectionId: resolvedSectionId,
        );
        final claimedMiddle =
            cleanMiddle.isNotEmpty ? cleanMiddle : newStudent.middleInitial;
        newStudent = newStudent.copyWith(middleInitial: claimedMiddle);
        if (claimedMiddle.isNotEmpty) {
          await db.upsertStudent(newStudent);
        }
      } catch (e) {
        final msg = e.toString();
        if (msg.contains('already linked to another Google account')) {
          rethrow;
        }
        await db.upsertStudent(newStudent);
      }
    }
    if (sectionId.isNotEmpty) {
      await db.upsertEnrollment(newStudent.studentId, sectionId);
      _studentSectionIds.putIfAbsent(newStudent.studentId, () => {}).add(sectionId);
    }

    // Sync state: Add to local array if not exists
    final idx = _students.indexWhere(
        (s) => s.studentId.toLowerCase() == newStudent.studentId.toLowerCase());
    if (idx != -1) {
      _students[idx] = newStudent;
    } else {
      _students.add(newStudent);
    }

    _currentStudent = newStudent;
    _currentStudentId = newStudent.studentId;
    final enrolledSecs = enrolledSectionIdsFor(newStudent.studentId);
    _activeSectionId = resolvedSectionId.isNotEmpty
        ? resolvedSectionId
        : (enrolledSecs.isNotEmpty ? enrolledSecs.first : '');
    final matchedSec = _sections.where((s) => s.id == _activeSectionId);
    _activeCourseId = matchedSec.isNotEmpty ? matchedSec.first.courseId : '';
    _currentRole = 'student';
    _activePersona = 'student';
    if (completeSignIn) {
      _isAuthenticated = true;
      _currentRoute = 'student-view';
    }
    _startStudentSessionTracking(newStudent.studentId);

    addAuditItem(
      'STUDENT REGISTERED',
      'New Student $formattedName (ID: ${newStudent.studentId}) registered and linked to Section $_activeSectionId.',
      formattedName,
    );

    if (completeSignIn) {
      notifyListeners();
    }
  }

  void completeStudentSignIn() {
    _isAuthenticated = true;
    _currentRoute = 'student-view';
    notifyListeners();
  }

  Future<void> logout() async {
    _stopStudentSessionTracking(flush: true);
    _isAuthenticated = false;
    _authenticatedEmail = '';
    _activePersona = 'teacher';
    _currentStudent = null;
    _currentStudentId = null;
    _previewStudentId = null;
    _currentRoute = 'dashboard';
    _currentRole = 'teacher';

    _stopRealtimeSync();

    // Also sign out globally from Supabase to prevent instant auto-relogin loops
    await SupabaseService.instance.signOut();
    
    notifyListeners();
  }

  void _ensureRealtimeSync() {
    final db = SupabaseService.instance;
    if (!_isAuthenticated || _currentRole == 'student') {
      _stopRealtimeSync();
      return;
    }
    if (!db.isLiveSubscribed) {
      db.subscribeToLiveUpdates(_scheduleRealtimeRefresh);
    }
    _livePollTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (_isAuthenticated && _currentRole != 'student' && !_isRefreshing) {
        refreshAllData(silent: true);
      }
    });
  }

  void _scheduleRealtimeRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 600), () {
      if (_isAuthenticated && _currentRole != 'student' && !_isRefreshing) {
        refreshAllData(silent: true);
      }
    });
  }

  void _stopRealtimeSync() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = null;
    _livePollTimer?.cancel();
    _livePollTimer = null;
    SupabaseService.instance.unsubscribeFromLiveUpdates();
  }

  void _startStudentSessionTracking(String studentId) {
    _stopStudentSessionTracking(flush: false);
    if (studentId.isEmpty) return;
    final now = DateTime.now();
    _lastSessionTick = now;
    _updateLocalStudentLogin(studentId, lastLoginAt: now);
    final db = SupabaseService.instance;
    if (!db.isConfigured) return;
    db.recordStudentSession(studentId, deltaSeconds: 0, markLogin: true);
    // shortcut: 60s heartbeat capped at 120s/tick; switch to visibility/beforeunload beacon if sub-minute precision is needed.
    _studentSessionTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_isAuthenticated || _currentRole != 'student' || _currentStudentId != studentId) {
        _stopStudentSessionTracking(flush: false);
        return;
      }
      _flushStudentSession(studentId);
    });
  }

  void _flushStudentSession(String studentId) {
    final last = _lastSessionTick;
    final now = DateTime.now();
    _lastSessionTick = now;
    if (last == null || studentId.isEmpty) return;
    final delta = now.difference(last).inSeconds.clamp(0, 120);
    if (delta <= 0) return;
    _updateLocalStudentLogin(studentId, addSeconds: delta);
    SupabaseService.instance.recordStudentSession(studentId, deltaSeconds: delta);
  }

  void _stopStudentSessionTracking({required bool flush}) {
    if (flush && _currentStudentId != null && _currentStudentId!.isNotEmpty) {
      _flushStudentSession(_currentStudentId!);
    }
    _studentSessionTimer?.cancel();
    _studentSessionTimer = null;
    _lastSessionTick = null;
  }

  void _updateLocalStudentLogin(String studentId, {DateTime? lastLoginAt, int addSeconds = 0}) {
    final idx = _students.indexWhere((s) => s.studentId == studentId);
    if (idx != -1) {
      final cur = _students[idx];
      _students[idx] = cur.copyWith(
        lastLoginAt: lastLoginAt ?? cur.lastLoginAt,
        totalLoginSeconds: cur.totalLoginSeconds + addSeconds,
      );
    }
    if (_currentStudent?.studentId == studentId) {
      _currentStudent = _currentStudent!.copyWith(
        lastLoginAt: lastLoginAt ?? _currentStudent!.lastLoginAt,
        totalLoginSeconds: _currentStudent!.totalLoginSeconds + addSeconds,
      );
    }
  }

  @override
  void dispose() {
    _stopRealtimeSync();
    _stopStudentSessionTracking(flush: false);
    super.dispose();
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
    if (!isProgramHead && !isSuperAdmin) return;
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

    // Link new course to the creating teacher (Program Head assigns courses manually).
    if (!isProgramHead && _currentTeacher.id.isNotEmpty && !_currentTeacher.courseIds.contains(id)) {
      _currentTeacher = _currentTeacher.copyWith(
        courseIds: [..._currentTeacher.courseIds, id],
      );
      final tIdx = _teachers.indexWhere((t) => t.id == _currentTeacher.id);
      if (tIdx != -1) _teachers[tIdx] = _currentTeacher;
      await SupabaseService.instance.upsertTeacher(_currentTeacher);
    }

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

  Future<void> updateCourseSchedule(String courseId, String newSchedule,
      {String? meetingLink}) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    final old = _courses[idx];
    final updated = old.copyWith(
      schedule: newSchedule.trim(),
      meetingLink: meetingLink?.trim(),
    );
    _courses[idx] = updated;
    await SupabaseService.instance.upsertCourse(updated);
    addAuditItem(
      'SCHEDULE UPDATED',
      'Updated schedule for "${updated.subject}" to "${updated.schedule}".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: old.schedule,
      newValue: updated.schedule,
    );
    notifyListeners();
  }

  /// Renames a subject ("CODE: Name"). The title is the identity the Program
  /// Head view groups by and a teacher card is its own cloned row, so every row
  /// that shares the old title or is a copy of this course is renamed too.
  Future<void> updateCourseSubject(String courseId, String subject) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    final title = subject.trim();
    if (title.isEmpty) return;
    final old = _courses[idx];
    if (old.subject == title) return;

    final oldKey = old.subject.trim().toLowerCase();
    for (var i = 0; i < _courses.length; i++) {
      final c = _courses[i];
      final sharesSubject = c.subject.trim().toLowerCase() == oldKey;
      if (c.id != courseId && c.sourceCourseId != courseId && !sharesSubject) continue;
      if (c.subject == title) continue;
      final renamed = c.copyWith(subject: title);
      _courses[i] = renamed;
      await SupabaseService.instance.upsertCourse(renamed);
    }

    addAuditItem(
      'SUBJECT RENAMED',
      'Renamed subject "${old.subject}" to "$title".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: old.subject,
      newValue: title,
    );
    notifyListeners();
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
    String labInviteCode = '',
  }) async {
    final newSection = Section(
      id: id,
      name: name,
      courseId: courseId,
      inviteCode: inviteCode,
      labInviteCode: labInviteCode,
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

  Future<void> deleteSection(String sectionId) async {
    final secIdx = _sections.indexWhere((s) => s.id == sectionId);
    if (secIdx == -1) return;
    final removed = _sections.removeAt(secIdx);

    await SupabaseService.instance.deleteSection(sectionId);

    // Clean up local records belonging to this section.
    final removedActIds = _activities
        .where((a) => a.sectionId == sectionId)
        .map((a) => a.id)
        .toSet();
    _activities.removeWhere((a) => a.sectionId == sectionId);
    _scores.removeWhere((s) => removedActIds.contains(s.activityId));
    _attendanceSessions.removeWhere((s) => s.sectionId == sectionId);
    _lessons.removeWhere((l) => l.sectionId == sectionId);
    _announcements.removeWhere((a) => a.sectionId == sectionId);
    for (final set in _studentSectionIds.values) {
      set.remove(sectionId);
    }
    _enrollmentFlags.removeWhere((k, _) => k.endsWith('|$sectionId'));

    // Update or remove the parent course if it was a single-section course clone.
    final cIdx = _courses.indexWhere((c) => c.id == removed.courseId);
    if (cIdx != -1) {
      final course = _courses[cIdx];
      final remainingInCourse = _sections.where((s) => s.courseId == course.id).toList();
      final hasSiblingCourse = _courses.any((c) =>
          c.id != course.id &&
          !c.isArchived &&
          c.subject.trim().toLowerCase() == course.subject.trim().toLowerCase());
      if (remainingInCourse.isEmpty && hasSiblingCourse) {
        _courses.removeAt(cIdx);
        await SupabaseService.instance.deleteCourse(course.id);
        if (_currentTeacher.courseIds.contains(course.id)) {
          _currentTeacher = _currentTeacher.copyWith(
            courseIds: _currentTeacher.courseIds.where((id) => id != course.id).toList(),
          );
          final tIdx = _teachers.indexWhere((t) => t.id == _currentTeacher.id);
          if (tIdx != -1) _teachers[tIdx] = _currentTeacher;
          await SupabaseService.instance.upsertTeacher(_currentTeacher);
        }
      } else {
        final updatedCourse = course.copyWith(
          section: remainingInCourse.map((s) => s.name).join(', '),
        );
        _courses[cIdx] = updatedCourse;
        await SupabaseService.instance.upsertCourse(updatedCourse);
      }
    }

    if (_activeSectionId == sectionId) {
      final visibleCourses = courses;
      if (_sections.isNotEmpty) {
        final fallback = _sections.firstWhere(
          (s) => visibleCourses.any((c) => c.id == s.courseId),
          orElse: () => _sections.first,
        );
        _activeSectionId = fallback.id;
        _activeCourseId = fallback.courseId;
      } else {
        _activeSectionId = '';
      }
    }

    addAuditItem(
      'SECTION DELETED',
      'Deleted section ${removed.name} (${removed.inviteCode}).',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
  }

  /// Imports sections from a parsed Excel load assignment, matching existing
  /// teacher subjects by code or creating new subject courses as needed.
  /// Returns counts of created and updated sections.
  Future<({int created, int updated})> importLoadAssignmentSections(
    List<ParsedLoadSection> entries,
  ) async {
    int created = 0;
    int updated = 0;
    final teacherCourseIds = _currentTeacher.courseIds.toSet();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    var seq = 0;

    Course? findSubjectCourse(ParsedLoadSection e) {
      final codeUpper = e.subjectCode.toUpperCase();
      final displayUpper = e.displaySubject.toUpperCase();
      for (final c in _courses) {
        if (c.isArchived) continue;
        if (teacherCourseIds.isNotEmpty && !teacherCourseIds.contains(c.id)) continue;
        final subUpper = c.subject.trim().toUpperCase();
        if (subUpper == displayUpper ||
            subUpper == codeUpper ||
            subUpper.startsWith('$codeUpper:') ||
            subUpper.startsWith('$codeUpper ')) {
          return c;
        }
      }
      return null;
    }

    for (final entry in entries) {
      final lecCode = entry.primarySchedId;
      final labCode = entry.lecSchedId.isNotEmpty ? entry.labSchedId : '';
      final schedule = entry.combinedSchedule;

      final existingBase = findSubjectCourse(entry);
      final subjectName = existingBase?.subject ?? entry.displaySubject;
      final semester = existingBase?.semester ?? '2nd Semester';
      final schoolYear = existingBase?.schoolYear ?? '2026-2027';

      // Check if this teacher already has this section under the same subject.
      final sameSubjectCourses = _courses
          .where((c) =>
              !c.isArchived &&
              c.subject.trim().toLowerCase() == subjectName.trim().toLowerCase() &&
              (teacherCourseIds.isEmpty || teacherCourseIds.contains(c.id)))
          .map((c) => c.id)
          .toSet();

      final existingSecIdx = _sections.indexWhere((s) =>
          sameSubjectCourses.contains(s.courseId) &&
          s.name.trim().toLowerCase() == entry.sectionName.trim().toLowerCase());

      if (existingSecIdx != -1) {
        final oldSec = _sections[existingSecIdx];
        final updatedSec = Section(
          id: oldSec.id,
          name: oldSec.name,
          courseId: oldSec.courseId,
          inviteCode: lecCode.isNotEmpty ? lecCode : oldSec.inviteCode,
          labInviteCode: labCode.isNotEmpty ? labCode : oldSec.labInviteCode,
        );
        _sections[existingSecIdx] = updatedSec;
        await SupabaseService.instance.upsertSection(updatedSec);

        if (schedule.isNotEmpty) {
          final cIdx = _courses.indexWhere((c) => c.id == oldSec.courseId);
          if (cIdx != -1) {
            final updatedCourse = _courses[cIdx].copyWith(schedule: schedule);
            _courses[cIdx] = updatedCourse;
            await SupabaseService.instance.upsertCourse(updatedCourse);
          }
        }
        updated++;
        continue;
      }

      // Create a per-section course so each section keeps its own LEC/LAB schedule cleanly.
      final slug = entry.subjectCode.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final secSlug = entry.sectionName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final newCourseId = '${slug}_${secSlug}_${nowMs}_${seq++}';
      final newSectionId = 'sec_${newCourseId}';

      final newCourse = Course(
        id: newCourseId,
        subject: subjectName,
        section: entry.sectionName,
        semester: semester,
        schoolYear: schoolYear,
        schedule: schedule,
        inviteCode: lecCode.isNotEmpty ? lecCode : '${entry.subjectCode}-${entry.sectionName}',
        enrolledStudentIds: [],
        modules: existingBase?.modules ?? const [],
        lessons: existingBase?.lessons ?? const [],
        attendanceSessions: const [],
        activities: const [],
        gradeTemplate: existingBase?.gradeTemplate ??
            const GradeTemplate(id: 'default', name: 'Standard Weights', categories: [], rules: []),
      );

      _courses.add(newCourse);
      await SupabaseService.instance.upsertCourse(newCourse);

      if (_currentTeacher.id.isNotEmpty && !_currentTeacher.courseIds.contains(newCourseId)) {
        _currentTeacher = _currentTeacher.copyWith(
          courseIds: [..._currentTeacher.courseIds, newCourseId],
        );
        teacherCourseIds.add(newCourseId);
        final tIdx = _teachers.indexWhere((t) => t.id == _currentTeacher.id);
        if (tIdx != -1) _teachers[tIdx] = _currentTeacher;
        await SupabaseService.instance.upsertTeacher(_currentTeacher);
      }

      final newSection = Section(
        id: newSectionId,
        name: entry.sectionName,
        courseId: newCourseId,
        inviteCode: lecCode.isNotEmpty ? lecCode : '${entry.subjectCode}-${entry.sectionName}',
        labInviteCode: labCode,
      );
      _sections.add(newSection);
      await SupabaseService.instance.upsertSection(newSection);
      created++;
    }

    if (created > 0 || updated > 0) {
      addAuditItem(
        'LOAD IMPORTED',
        'Imported $created new and $updated updated section(s) from Excel load assignment.',
        _currentTeacher.name,
      );
      notifyListeners();
    }
    return (created: created, updated: updated);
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
  List<Student> _sortedStudents(Iterable<Student> items) {
    final list = items.toList()..sort(Student.compareAlphabetical);
    return List.unmodifiable(list);
  }

  List<Section> get sections => List.unmodifiable(_sections);
  List<Student> get allStudents => _sortedStudents(_students);

  /// Resolves the active Course object from _activeCourseId (scoped to visible courses).
  Course get activeCourse {
    final visible = courses;
    return visible.firstWhere(
      (c) => c.id == _activeCourseId,
      orElse: () => visible.isNotEmpty ? visible.first : const Course(
        id: '',
        subject: 'No Course Assigned',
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

  /// Resolves the active Section object from _activeSectionId (scoped to active course).
  Section get activeSection {
    final courseSecs = activeCourseSections;
    return courseSecs.firstWhere(
      (s) => s.id == _activeSectionId,
      orElse: () => courseSecs.isNotEmpty ? courseSecs.first : const Section(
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

  // Multi-subject student enrollments: studentId -> set of enrolled sectionIds.
  final Map<String, Set<String>> _studentSectionIds = {};

  /// Per-(student, section) LEC/LAB enrollment flags. Missing entries default to both true.
  final Map<String, ({bool hasLec, bool hasLab})> _enrollmentFlags = {};

  static String _enrollKey(String studentId, String sectionId) => '$studentId|$sectionId';

  ({bool hasLec, bool hasLab}) enrollmentMode(String studentId, String sectionId) =>
      _enrollmentFlags[_enrollKey(studentId, sectionId)] ?? (hasLec: true, hasLab: true);

  bool isStudentEnrolledInSheet(String studentId, String sectionId, {required bool isLab}) {
    if (!isStudentInSection(studentId, sectionId)) return false;
    final mode = enrollmentMode(studentId, sectionId);
    return isLab ? mode.hasLab : mode.hasLec;
  }

  List<Student> studentsForSheet({required bool isLab}) => _sortedStudents(
        _students.where((s) => isStudentEnrolledInSheet(s.studentId, _activeSectionId, isLab: isLab)),
      );

  bool isStudentInSection(String studentId, String sectionId) {
    if (sectionId.isEmpty) return false;
    if (_studentSectionIds[studentId]?.contains(sectionId) == true) return true;
    return _students.any((s) => s.studentId == studentId && s.sectionId == sectionId);
  }

  /// Distinct students enrolled in [sectionId] (primary section or join-code enrollment).
  int studentCountForSection(String sectionId) => studentCountForSections([sectionId]);

  /// All students enrolled in [sectionId] (primary section or join-code enrollment).
  List<Student> studentsInSection(String sectionId) =>
      _sortedStudents(_students.where((s) => isStudentInSection(s.studentId, sectionId)));

  /// Removes a student from [sectionId] without deleting their account or other subjects.
  Future<bool> unenrollStudentFromSection(String studentId, String sectionId) async {
    if (_currentRole == 'student' || studentId.isEmpty || sectionId.isEmpty) return false;
    final ok = await SupabaseService.instance.deleteEnrollment(studentId, sectionId);
    if (!ok) return false;

    _studentSectionIds[studentId]?.remove(sectionId);
    _enrollmentFlags.remove(_enrollKey(studentId, sectionId));

    final sIdx = _students.indexWhere((s) => s.studentId == studentId);
    String studentName = studentId;
    if (sIdx != -1) {
      final s = _students[sIdx];
      studentName = s.name;
      if (s.sectionId == sectionId) {
        final updated = Student(
          studentId: s.studentId,
          name: s.name,
          email: s.email,
          inviteCodeUsed: '',
          sectionId: '',
          firstName: s.firstName,
          lastName: s.lastName,
          middleInitial: s.middleInitial,
        );
        _students[sIdx] = updated;
        await SupabaseService.instance.upsertStudent(updated);
      }
    }

    final secMatch = _sections.where((s) => s.id == sectionId);
    final secName = secMatch.isNotEmpty ? secMatch.first.name : sectionId;
    addAuditItem(
      'STUDENT UNENROLLED',
      'Removed $studentName ($studentId) from Section $secName.',
      _currentTeacher.name,
      targetStudent: studentName,
    );
    notifyListeners();
    return true;
  }

  /// Distinct students enrolled in any of [sectionIds].
  int studentCountForSections(Iterable<String> sectionIds) {
    final target = sectionIds.where((id) => id.isNotEmpty).toSet();
    if (target.isEmpty) return 0;
    final ids = <String>{};
    for (final s in _students) {
      if (target.contains(s.sectionId)) ids.add(s.studentId);
    }
    for (final entry in _studentSectionIds.entries) {
      if (entry.value.any(target.contains)) ids.add(entry.key);
    }
    return ids.length;
  }

  /// Distinct students enrolled across all of the current user's visible courses.
  int get totalEnrolledStudents {
    final visibleCourseIds = courses.map((c) => c.id).toSet();
    final visibleSectionIds =
        _sections.where((s) => visibleCourseIds.contains(s.courseId)).map((s) => s.id);
    return studentCountForSections(visibleSectionIds);
  }

  /// All section IDs the given student is enrolled in (primary + join-code sections).
  Set<String> enrolledSectionIdsFor(String studentId) {
    final result = <String>{...(_studentSectionIds[studentId] ?? const {})};
    for (final s in _students) {
      if (s.studentId == studentId && s.sectionId.isNotEmpty) {
        result.add(s.sectionId);
      }
    }
    if (_currentStudent != null &&
        _currentStudent!.studentId == studentId &&
        _currentStudent!.sectionId.isNotEmpty) {
      result.add(_currentStudent!.sectionId);
    }
    return result;
  }

  /// Resolves [rawCode] to an active [Section], preferring active teacher-assigned
  /// courses over archived, template, or stale duplicate copies.
  ({Section? section, String? error}) resolveJoinSectionCode(String rawCode) {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return (section: null, error: 'Please enter a Subject Sched ID.');
    final matches = _sections
        .where(
          (s) =>
              s.inviteCode.trim().toUpperCase() == code ||
              (s.labInviteCode.trim().isNotEmpty && s.labInviteCode.trim().toUpperCase() == code) ||
              s.id.trim().toUpperCase() == code,
        )
        .toList();
    if (matches.isEmpty) {
      return (
        section: null,
        error: 'Subject Sched ID "$rawCode" not found. Check the code from your professor.',
      );
    }
    bool isArchivedSection(Section s) {
      final idx = _courses.indexWhere((c) => c.id == s.courseId);
      return idx != -1 && _courses[idx].isArchived;
    }

    final activeMatches = matches.where((s) => !isArchivedSection(s)).toList();
    if (activeMatches.isEmpty) {
      return (
        section: null,
        error: 'That subject is archived and no longer accepting enrollments.',
      );
    }

    final assignedCourseIds = _teachers.expand((t) => t.courseIds).toSet();
    final assignedNonTemplate = activeMatches.where((s) {
      final idx = _courses.indexWhere((c) => c.id == s.courseId);
      final isTemplate = idx != -1 && _courses[idx].section.trim().toLowerCase() == 'template';
      return !isTemplate && assignedCourseIds.contains(s.courseId);
    }).toList();
    if (assignedNonTemplate.isNotEmpty) {
      final chosen = assignedNonTemplate.last;
      if (chosen.joinLocked) {
        return (
          section: null,
          error: 'Enrollment for Section ${chosen.name} is currently locked by the instructor.',
        );
      }
      return (section: chosen, error: null);
    }
    final nonTemplate = activeMatches.where((s) {
      final idx = _courses.indexWhere((c) => c.id == s.courseId);
      return idx == -1 || _courses[idx].section.trim().toLowerCase() != 'template';
    }).toList();
    final chosen = nonTemplate.isNotEmpty ? nonTemplate.last : activeMatches.last;
    if (chosen.joinLocked) {
      return (
        section: null,
        error: 'Enrollment for Section ${chosen.name} is currently locked by the instructor.',
      );
    }
    return (
      section: chosen,
      error: null,
    );
  }

  /// Allows a signed-in student (or previewed student) to join an additional
  /// subject/section using its section invite code. Returns null on success or
  /// an error message on failure.
  Future<String?> joinSectionByCode(String rawCode, {String? studentIdOverride}) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return 'Please enter a Subject Sched ID.';
    if (_sections.isEmpty && SupabaseService.instance.isConfigured) {
      await refreshAllData(silent: true);
    }
    final studentId = studentIdOverride ?? activeStudentId;
    if (studentId.isEmpty) return 'No active student account found.';

    final resolved = resolveJoinSectionCode(rawCode);
    if (resolved.error != null) return resolved.error;
    final section = resolved.section!;

    final hasSeparateLabCode = section.labInviteCode.trim().isNotEmpty;
    final matchedLab = hasSeparateLabCode && section.labInviteCode.trim().toUpperCase() == code;
    final matchedLec = !matchedLab;

    final alreadyEnrolled = isStudentInSection(studentId, section.id);
    final prev = alreadyEnrolled
        ? enrollmentMode(studentId, section.id)
        : (hasLec: false, hasLab: false);
    final bool newHasLec = hasSeparateLabCode ? (prev.hasLec || matchedLec) : true;
    final bool newHasLab = hasSeparateLabCode ? (prev.hasLab || matchedLab) : true;

    if (_currentStudentId == null) {
      _previewStudentId = studentId;
    }

    if (alreadyEnrolled && prev.hasLec == newHasLec && prev.hasLab == newHasLab) {
      _activeCourseId = section.courseId;
      _activeSectionId = section.id;
      await refreshAllData();
      return null;
    }

    final saved = await SupabaseService.instance.upsertEnrollment(
      studentId,
      section.id,
      hasLec: newHasLec,
      hasLab: newHasLab,
    );
    if (!saved) {
      return 'Could not save enrollment to the server. Please try again.';
    }
    _studentSectionIds.putIfAbsent(studentId, () => {}).add(section.id);
    _enrollmentFlags[_enrollKey(studentId, section.id)] = (hasLec: newHasLec, hasLab: newHasLab);

    final sIdx = _students.indexWhere((s) => s.studentId == studentId);
    final targetStudent = _currentStudent?.studentId == studentId
        ? _currentStudent
        : (sIdx != -1 ? _students[sIdx] : null);
    if (targetStudent != null && targetStudent.sectionId.isEmpty) {
      final updated = Student(
        studentId: targetStudent.studentId,
        name: targetStudent.name,
        firstName: targetStudent.firstName,
        lastName: targetStudent.lastName,
        middleInitial: targetStudent.middleInitial,
        email: targetStudent.email,
        inviteCodeUsed: code,
        sectionId: section.id,
      );
      if (_currentStudent?.studentId == studentId) {
        _currentStudent = updated;
      }
      if (sIdx != -1) {
        _students[sIdx] = updated;
      }
      if (SupabaseService.instance.isConfigured) {
        await SupabaseService.instance.upsertStudent(updated);
      }
    }
    _activeCourseId = section.courseId;
    _activeSectionId = section.id;

    addAuditItem(
      'STUDENT ENROLLED',
      'Student $studentId joined section "${section.name}" using code "$code".',
      activeStudent?.name ?? studentId,
      targetStudent: activeStudent?.name ?? studentId,
    );
    await refreshAllData();
    return null;
  }

  // Dynamic getters filtered by the active section context
  List<Student> get students =>
      _sortedStudents(_students.where((s) => isStudentInSection(s.studentId, _activeSectionId)));
  List<GradingCategory> get categories => List.unmodifiable(_categories);
  List<Activity> get activities => List.unmodifiable(_activities.where((a) => a.sectionId == _activeSectionId));
  List<Activity> get allActivities => List.unmodifiable(_activities);
  List<GradeRecord> get scores => List.unmodifiable(_scores);
  List<AuditLogEntry> get auditLog => List.unmodifiable(_auditLog);
  final List<Teacher> _teachers = [];
  String _currentSemester = '1st Semester';
  String _currentSchoolYear = '2026-2027';

  String get currentSemester => _currentSemester;
  String get currentSchoolYear => _currentSchoolYear;
  String get currentTermLabel => '$_currentSemester $_currentSchoolYear';

  List<Teacher> get teachers => List.unmodifiable(_teachers);
  List<Course> get allCourses => List.unmodifiable(_courses);

  /// Recent teacher edits to lessons, quizzes, and activities — shown as
  /// notifications to Program Head and Super Admin.
  List<AuditLogEntry> get courseChangeNotifications {
    const changeCats = {
      'LESSON CREATED',
      'LESSON UPDATED',
      'LESSON DELETED',
      'ACTIVITY CREATED',
      'ACTIVITY SCHEDULED',
      'ACTIVITY DRAFTED',
      'ACTIVITY UPDATED',
      'ACTIVITY DELETED',
      'GRADE SHEET SUBMITTED',
      'GRADE SHEET REOPEN REQUEST',
    };
    return _auditLog.where((e) => changeCats.contains(e.category)).take(10).toList();
  }

  static const String _kReadNotifsStorageKey = 'ccs_read_notifs';
  final Set<String> _readNotificationIds = {};
  bool _readNotifsHydrated = false;

  void _ensureReadNotifsLoaded() {
    if (_readNotifsHydrated) return;
    _readNotifsHydrated = true;
    final raw = ExportService.readLocalValue(_kReadNotifsStorageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List;
      _readNotificationIds.addAll(list.map((e) => e.toString()));
    } catch (_) {}
  }

  void _persistReadNotifs() {
    // Cap stored IDs to most recent 300 so localStorage stays tiny.
    final list = _readNotificationIds.toList();
    final trimmed = list.length > 300 ? list.sublist(list.length - 300) : list;
    ExportService.writeLocalValue(_kReadNotifsStorageKey, jsonEncode(trimmed));
  }

  bool isNotificationRead(String id) {
    _ensureReadNotifsLoaded();
    return _readNotificationIds.contains(id);
  }

  void markNotificationRead(String id) {
    _ensureReadNotifsLoaded();
    if (_readNotificationIds.add(id)) {
      _persistReadNotifs();
      notifyListeners();
    }
  }

  void markAllNotificationsRead() {
    _ensureReadNotifsLoaded();
    final ids = headerNotifications.map((n) => n.id);
    final before = _readNotificationIds.length;
    _readNotificationIds.addAll(ids);
    if (_readNotificationIds.length != before) {
      _persistReadNotifs();
      notifyListeners();
    }
  }

  int get unreadNotificationCount {
    _ensureReadNotifsLoaded();
    return headerNotifications.where((n) => !_readNotificationIds.contains(n.id)).length;
  }

  String _subjectTagForSection(String sectionId) {
    final sec = _sections.where((s) => s.id == sectionId);
    if (sec.isEmpty) return '';
    final course = _courses.where((c) => c.id == sec.first.courseId);
    if (course.isEmpty) return sec.first.name;
    final sub = course.first.subject;
    return sub.contains(':') ? sub.split(':').first.trim() : sub;
  }

  /// Real notifications shown in the top header bell for the active role.
  List<HeaderNotification> get headerNotifications {
    if (_activePersona == 'student' || _currentRole == 'student') {
      final out = <HeaderNotification>[];
      final enrolled = enrolledSectionIdsFor(activeStudentId);
      if (enrolled.isEmpty && _activeSectionId.isNotEmpty) {
        enrolled.add(_activeSectionId);
      }

      // 1. Announcements posted across enrolled sections
      final anns = _announcements.where((a) => enrolled.contains(a.sectionId)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final a in anns.take(6)) {
        final tag = _subjectTagForSection(a.sectionId);
        out.add((
          id: 'ann:${a.id}',
          kind: 'announcement',
          title: a.title.isNotEmpty ? a.title : 'Announcement',
          body: tag.isNotEmpty ? '[$tag] ${a.content}' : a.content,
          time: a.createdAt,
          sectionId: a.sectionId,
          route: 'student-view',
        ));
      }

      // 2. Published quizzes & activities across enrolled sections. Visibility
      // follows enrollment; LEC/LAB only splits the grade sheets.
      final pubActs = _activities
          .where((a) =>
              a.isLive && !a.id.startsWith('att_') && enrolled.contains(a.sectionId))
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      for (final a in pubActs.take(8)) {
        final isQuiz = a.questions.isNotEmpty || a.activityType.toLowerCase().contains('quiz');
        final graded = _scores.any((s) => s.studentId == activeStudentId && s.activityId == a.id);
        final tag = _subjectTagForSection(a.sectionId);
        final dueInfo = a.until != null && a.until!.isNotEmpty
            ? 'Due ${formatRawDateTime(a.until!)}'
            : 'Posted ${formatRawDateTime(a.date)}';
        out.add((
          id: 'act:${a.id}',
          kind: isQuiz ? 'quiz' : 'activity',
          title: '${isQuiz ? 'Quiz' : 'Activity'}: ${a.title}',
          body: '${tag.isNotEmpty ? '[$tag] ' : ''}${a.categoryName} · ${graded ? 'Submitted' : dueInfo}',
          time: a.date,
          sectionId: a.sectionId,
          route: 'student-view',
        ));
      }

      // 3. Lessons posted across enrolled sections
      final secLessons = _lessons.where((l) => enrolled.contains(l.sectionId)).toList().reversed;
      for (final l in secLessons.take(6)) {
        final tag = _subjectTagForSection(l.sectionId);
        final desc = l.description.isNotEmpty ? l.description : 'New lesson available';
        out.add((
          id: 'les:${l.id}',
          kind: 'lesson',
          title: 'Lesson: ${l.title}',
          body: tag.isNotEmpty ? '[$tag] $desc' : desc,
          time: l.duration,
          sectionId: l.sectionId,
          route: 'lessons',
        ));
      }

      // 4. Posted grades (only when grade visibility is enabled for that course)
      for (final score in _scores.where((s) => s.studentId == activeStudentId).toList().reversed.take(4)) {
        final actMatch = _activities.where((a) => a.id == score.activityId && !a.id.startsWith('att_'));
        if (actMatch.isEmpty) continue;
        final act = actMatch.first;
        final secMatch = _sections.where((s) => s.id == act.sectionId);
        if (secMatch.isEmpty || !gradesVisibleFor(secMatch.first.courseId)) continue;
        final tag = _subjectTagForSection(act.sectionId);
        final pts = score.rawScore == score.rawScore.roundToDouble()
            ? score.rawScore.toInt().toString()
            : score.rawScore.toStringAsFixed(1);
        final hps = act.hps == act.hps.roundToDouble() ? act.hps.toInt().toString() : act.hps.toStringAsFixed(1);
        out.add((
          id: 'grd:${score.activityId}:$pts',
          kind: 'grade',
          title: 'Grade posted: ${act.title}',
          body: '${tag.isNotEmpty ? '[$tag] ' : ''}Score $pts / $hps',
          time: act.date,
          sectionId: act.sectionId,
          route: 'student-grades',
        ));
      }

      // 5. Teacher comments on this student's submissions, newest first.
      for (final score in _scores.where((s) => s.studentId == activeStudentId)) {
        final actMatch = _activities.where((a) => a.id == score.activityId && !a.id.startsWith('att_'));
        if (actMatch.isEmpty) continue;
        final comments = score.answers.where(
            (a) => a.questionId == kCommentQuestionId && (a.authorRole ?? 'teacher') != 'student');
        for (final c in comments) {
          out.add((
            id: 'cmt:${score.activityId}:${c.submittedAt ?? c.answerText}',
            kind: 'comment',
            title: 'Comment on ${actMatch.first.title}',
            body: c.answerText,
            time: c.submittedAt != null ? formatRawDateTime(c.submittedAt!) : '',
            sectionId: actMatch.first.sectionId,
            route: 'student-view',
          ));
        }
      }

      return out;
    }

    const ignored = {'TEACHER SIGN IN', 'STUDENT SIGN IN', 'COURSE SWAPPED', 'SECTION SWAPPED'};
    final entries = (isProgramHead || isSuperAdmin)
        ? courseChangeNotifications
        : _auditLog.where((e) => !ignored.contains(e.category)).take(10).toList();
    return entries
        .map((e) => (
              id: 'aud:${e.timestamp}:${e.category}:${e.description.hashCode}',
              kind: 'system',
              title: e.category,
              body: e.description,
              time: e.timestamp,
              sectionId: '',
              route: '',
            ))
        .toList();
  }

  /// Super Admin: switch the active school term and archive all active courses
  /// while keeping their lessons, quizzes, activities, and historical grades intact.
  Future<int> changeSchoolTerm(String semester, String schoolYear) async {
    if (!isSuperAdmin) return 0;
    final db = SupabaseService.instance;
    _currentSemester = semester.trim();
    _currentSchoolYear = schoolYear.trim();
    await db.saveSchoolTerm(_currentSemester, _currentSchoolYear);

    var archivedCount = 0;
    for (var i = 0; i < _courses.length; i++) {
      if (!_courses[i].isArchived) {
        final archived = _courses[i].copyWith(isArchived: true);
        _courses[i] = archived;
        await db.upsertCourse(archived);
        archivedCount++;
      }
    }

    addAuditItem(
      'SCHOOL TERM CHANGED',
      'Switched active school term to "$currentTermLabel" and archived $archivedCount active course(s).',
      _currentTeacher.name,
      newValue: currentTermLabel,
    );
    notifyListeners();
    return archivedCount;
  }

  /// Bumps a course's minor version (v1 -> v1.1 -> v1.2) when a teacher modifies
  /// its lessons, activities, or quizzes so Program Head can track revisions.
  void _bumpCourseMinorVersion(String courseId) {
    if (courseId.isEmpty) return;
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    final current = _courses[idx];
    final label = current.versionLabel.trim();
    String nextLabel;
    final match = RegExp(r'^v(\d+)(?:\.(\d+))?$').firstMatch(label);
    if (match != null) {
      final major = int.parse(match.group(1)!);
      final minor = int.tryParse(match.group(2) ?? '0') ?? 0;
      nextLabel = 'v$major.${minor + 1}';
    } else {
      nextLabel = '${label.isEmpty ? 'v1' : label}.1';
    }
    final updated = current.copyWith(versionLabel: nextLabel);
    _courses[idx] = updated;
    SupabaseService.instance.upsertCourse(updated);
  }

  /// Names of professor(s) who own/authored [courseId], for version selection.
  String courseAuthorLabel(String courseId) {
    final owners = _teachers.where((t) => t.courseIds.contains(courseId)).map((t) => t.name).toList();
    return owners.isEmpty ? 'Unassigned' : owners.join(', ');
  }

  /// A Sched ID is exactly 5 digits and must be unused by every other section.
  String? validateSchedId(String raw, {String? exceptSectionId}) {
    final id = raw.trim();
    if (!RegExp(r'^\d{5}$').hasMatch(id)) return 'Sched ID must be exactly 5 numbers.';
    final taken = _sections.any((s) =>
        s.id != exceptSectionId &&
        (s.inviteCode.trim().toUpperCase() == id || s.labInviteCode.trim().toUpperCase() == id));
    return taken ? 'Sched ID $id is already used by another section.' : null;
  }

  /// Program Head / Super Admin: change the 5-digit LEC (and optional LAB) Sched IDs.
  Future<String?> updateSectionSchedId(
    String sectionId,
    String raw, {
    String? labRaw,
  }) async {
    if (!isSuperAdmin && !isProgramHead) return 'Not authorized.';
    final idx = _sections.indexWhere((s) => s.id == sectionId);
    if (idx == -1) return 'Section not found.';
    final err = validateSchedId(raw, exceptSectionId: sectionId);
    if (err != null) return err;
    final labTrim = labRaw?.trim();
    if (labTrim != null && labTrim.isNotEmpty) {
      if (labTrim == raw.trim()) return 'LEC and LAB Sched IDs must be different.';
      final labErr = validateSchedId(labTrim, exceptSectionId: sectionId);
      if (labErr != null) return labErr;
    }
    final old = _sections[idx];
    final updated = Section(
      id: old.id,
      name: old.name,
      courseId: old.courseId,
      inviteCode: raw.trim(),
      labInviteCode: labTrim ?? old.labInviteCode,
    );
    await SupabaseService.instance.upsertSection(updated);
    _sections[idx] = updated;
    addAuditItem(
      'SCHED ID SET',
      'Section ${old.name} (${old.courseId}) Sched ID set to ${raw.trim()}'
          '${updated.labInviteCode.isNotEmpty ? ' (LAB: ${updated.labInviteCode})' : ''}.',
      _currentTeacher.name,
      previousValue: old.inviteCode,
      newValue: raw.trim(),
    );
    notifyListeners();
    return null;
  }

  /// Program Head / Super Admin: post a chosen course version for the current
  /// school term (cloning its lessons, activities, and quizzes into a fresh active
  /// course without copying old students' grades) and assign it to the professor.
  Future<({Course? course, String? error})> postCourseVersionForTeacher({
    required String teacherId,
    required String sourceCourseId,
    String? scheduleOverride,
    String? sectionNameOverride,
    String? schedIdOverride,
    bool forceClone = false,
    bool allowSameSchedule = false,
  }) async {
    if (!isSuperAdmin && !isProgramHead) return (course: null, error: 'Not authorized.');
    final db = SupabaseService.instance;
    final srcIdx = _courses.indexWhere((c) => c.id == sourceCourseId);
    final tIdx = _teachers.indexWhere((t) => t.id == teacherId);
    if (srcIdx == -1 || tIdx == -1) return (course: null, error: 'Course or teacher not found.');

    final source = _courses[srcIdx];
    final teacher = _teachers[tIdx];
    final targetSchedule = (scheduleOverride != null && scheduleOverride.trim().isNotEmpty)
        ? scheduleOverride.trim()
        : source.schedule;

    // Prevent two professors from being assigned the same subject + class time in the same term
    // unless deploying separate section copies from a shared template.
    if (!allowSameSchedule) {
      final checkCandidate = source.copyWith(
        id: (forceClone || (scheduleOverride != null && scheduleOverride.trim().isNotEmpty))
            ? ''
            : source.id,
        schedule: targetSchedule,
        semester: _currentSemester,
        schoolYear: _currentSchoolYear,
        isArchived: false,
      );
      final conflict = findAssignmentConflict(teacherId, checkCandidate);
      if (conflict != null) {
        return (
          course: null,
          error: 'Conflict: ${source.subject} ($targetSchedule) is already assigned to ${conflict.name}.',
        );
      }
    }

    // If the chosen course is already active for the current term with no new schedule, assign directly.
    if (!forceClone &&
        !source.isArchived &&
        source.semester == _currentSemester &&
        source.schoolYear == _currentSchoolYear &&
        targetSchedule == source.schedule) {
      if (!teacher.courseIds.contains(source.id)) {
        final err = await setTeacherCourses(teacherId, [...teacher.courseIds, source.id]);
        if (err != null) return (course: null, error: err);
      }
      return (course: source, error: null);
    }

    // Compute next major version for this subject (v2, v3, ...).
    final sameSubject = _courses
        .where((c) => c.subject.toLowerCase() == source.subject.toLowerCase())
        .toList();
    var maxMajor = 1;
    for (final c in sameSubject) {
      final m = RegExp(r'^v(\d+)').firstMatch(c.versionLabel);
      if (m != null) {
        final v = int.parse(m.group(1)!);
        if (v > maxMajor) maxMajor = v;
      }
    }
    final nextVersion = 'v${maxMajor + 1}';
    final ts = DateTime.now().millisecondsSinceEpoch % 100000;
    final baseId = source.id.split('_v').first;
    final newCourseId = '${baseId}_${nextVersion}_$ts';

    final customSection = sectionNameOverride?.trim() ?? '';
    final clonedCourse = source.copyWith(
      id: newCourseId,
      section: customSection.isNotEmpty ? customSection : source.section,
      semester: _currentSemester,
      schoolYear: _currentSchoolYear,
      schedule: targetSchedule,
      inviteCode: '${baseId.toUpperCase()}-${nextVersion.toUpperCase()}-$ts',
      enrolledStudentIds: const [],
      isArchived: false,
      versionLabel: nextVersion,
      sourceCourseId: source.id,
    );
    await db.upsertCourse(clonedCourse);
    _courses.add(clonedCourse);

    // Clone sections (or use custom section name when deploying a template to a teacher).
    final sourceSections = _sections.where((s) => s.courseId == source.id).toList();
    final Map<String, String> sectionIdMap = {};
    if (customSection.isNotEmpty || sourceSections.isEmpty) {
      final secName = customSection.isNotEmpty ? customSection : 'Section 1';
      final cleanSec = secName.replaceAll(' ', '');
      final newSec = Section(
        id: '$newCourseId-$cleanSec',
        name: secName,
        courseId: newCourseId,
        inviteCode: (schedIdOverride?.trim().isNotEmpty ?? false)
            ? schedIdOverride!.trim()
            : '${baseId.toUpperCase()}-$cleanSec-$ts',
      );
      await db.upsertSection(newSec);
      _sections.add(newSec);
      for (final oldSec in sourceSections) {
        sectionIdMap[oldSec.id] = newSec.id;
      }
    } else {
      for (final oldSec in sourceSections) {
        final newSecId = '$newCourseId-${oldSec.name.replaceAll(' ', '')}';
        final newSec = Section(
          id: newSecId,
          name: oldSec.name,
          courseId: newCourseId,
          inviteCode: '${baseId.toUpperCase()}-${oldSec.name}-$ts',
        );
        await db.upsertSection(newSec);
        _sections.add(newSec);
        sectionIdMap[oldSec.id] = newSecId;
      }
    }
    final fallbackNewSecId = _sections.firstWhere((s) => s.courseId == newCourseId).id;

    // Clone activities & quizzes from source sections (without student grades).
    final Map<String, String> activityIdMap = {};
    for (final oldSec in sourceSections) {
      final oldActivities = await db.getActivities(sectionId: oldSec.id);
      final targetSecId = sectionIdMap[oldSec.id] ?? fallbackNewSecId;
      for (var i = 0; i < oldActivities.length; i++) {
        final act = oldActivities[i];
        // Skip auto-generated attendance summary activities from the previous term.
        if (act.id.startsWith('att_')) continue;
        final newActId = '${act.id}_${nextVersion}_$ts';
        final clonedAct = act.copyWith(id: newActId, sectionId: targetSecId);
        await db.upsertActivity(clonedAct);
        activityIdMap[act.id] = newActId;
      }
    }

    // Clone lessons from the source course.
    final sourceLessons = _lessons.where((l) => l.courseId == source.id).toList();
    for (final lesson in sourceLessons) {
      final newLesson = lesson.copyWith(
        id: '${lesson.id}_${nextVersion}_$ts',
        resources: List<String>.from(lesson.resources),
        isCompleted: false,
        relatedActivityIds: lesson.linkedActivityIds
            .map((id) => activityIdMap[id] ?? id)
            .toList(),
        sectionId: sectionIdMap[lesson.sectionId] ?? fallbackNewSecId,
        courseId: newCourseId,
      );
      await db.upsertLesson(newLesson);
    }

    // Assign the newly posted version to the professor.
    await setTeacherCourses(
      teacherId,
      [...teacher.courseIds, newCourseId],
      allowSameSchedule: allowSameSchedule,
    );
    addAuditItem(
      'COURSE VERSION POSTED',
      'Posted "${source.subject}" ($nextVersion from ${source.versionLabel} · ${source.semester} ${source.schoolYear}) for $currentTermLabel and assigned to ${teacher.name}.',
      _currentTeacher.name,
      previousValue: '${source.versionLabel} (${source.semester} ${source.schoolYear})',
      newValue: '$nextVersion ($currentTermLabel)',
    );
    await refreshAllData();
    return (course: clonedCourse, error: null);
  }

  /// Program Head / Super Admin: deploy a course template (lessons, activities,
  /// quizzes) to 1 or more teachers at once, creating a separate copy per teacher.
  Future<({int deployed, List<String> errors})> deployCourseTemplateToTeachers({
    required String sourceCourseId,
    required List<({String teacherId, String sectionName, String schedule, String schedId})> assignments,
  }) async {
    var deployed = 0;
    final errors = <String>[];
    for (final a in assignments) {
      final res = await postCourseVersionForTeacher(
        teacherId: a.teacherId,
        sourceCourseId: sourceCourseId,
        scheduleOverride: a.schedule,
        sectionNameOverride: a.sectionName,
        schedIdOverride: a.schedId,
        forceClone: true,
        allowSameSchedule: true,
      );
      if (res.error != null) {
        errors.add(res.error!);
      } else {
        deployed++;
      }
    }
    return (deployed: deployed, errors: errors);
  }
  List<Course> get courses {
    if (_activePersona == 'teacher' && _currentTeacher.id.isNotEmpty) {
      return List.unmodifiable(
        _courses.where((c) => _currentTeacher.courseIds.contains(c.id)),
      );
    }
    if (_currentRole == 'student' && activeStudentId.isNotEmpty) {
      final secIds = enrolledSectionIdsFor(activeStudentId);
      final courseIds = _sections
          .where((s) => secIds.contains(s.id))
          .map((s) => s.courseId)
          .toSet();
      return List.unmodifiable(_courses.where((c) => courseIds.contains(c.id)));
    }
    return List.unmodifiable(_courses);
  }

  /// Program Head / Super Admin: pre-register a professor by their Google / GRC email
  /// so they automatically land in Teacher (or Program Head) view on Google Sign-In.
  Future<String?> addTeacherAccount({
    required String name,
    required String email,
    String role = 'teacher',
  }) async {
    if (!isSuperAdmin && !isProgramHead) return 'Not authorized.';
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter a valid full name and email address.';
    }
    if (_teachers.any((t) => t.email.toLowerCase() == cleanEmail)) {
      return 'A teacher with $cleanEmail already exists.';
    }
    final safeRole = (role == 'program_head' && isSuperAdmin) ? 'program_head' : 'teacher';
    final teacher = Teacher(
      id: 't_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      email: cleanEmail,
      avatarUrl: '',
      courseIds: const [],
      role: safeRole,
    );
    await SupabaseService.instance.upsertTeacher(teacher);
    _teachers.add(teacher);
    addAuditItem(
      'TEACHER ADDED',
      'Added professor account "$cleanName" ($cleanEmail) with role $safeRole.',
      _currentTeacher.name,
      newValue: '$cleanEmail ($safeRole)',
    );
    notifyListeners();
    return null;
  }

  Future<void> updateTeacherRole(String teacherId, String newRole) async {
    if (!isSuperAdmin) return;
    final idx = _teachers.indexWhere((t) => t.id == teacherId);
    if (idx == -1) return;
    final updated = _teachers[idx].copyWith(role: newRole);
    _teachers[idx] = updated;
    if (_currentTeacher.id == teacherId) {
      _currentTeacher = updated;
    }
    await SupabaseService.instance.upsertTeacher(updated);
    addAuditItem(
      'ROLE UPDATED',
      'Changed ${updated.name} role to "$newRole".',
      _currentTeacher.name,
      newValue: newRole,
    );
    notifyListeners();
  }

  Future<void> deleteTeacherAccount(String teacherId) async {
    if (!isSuperAdmin) return;
    final idx = _teachers.indexWhere((t) => t.id == teacherId);
    if (idx == -1) return;
    final target = _teachers[idx];
    if (target.email.toLowerCase() == kSuperAdminEmail) return;
    _teachers.removeAt(idx);
    await SupabaseService.instance.deleteTeacher(teacherId);
    addAuditItem(
      'FACULTY REMOVED',
      'Removed faculty account ${target.name} (${target.email}).',
      _currentTeacher.name,
    );
    notifyListeners();
  }

  Future<void> deleteStudentAccount(String studentId) async {
    if (!isSuperAdmin) return;
    final idx = _students.indexWhere((s) => s.studentId == studentId);
    if (idx == -1) return;
    final target = _students[idx];
    _students.removeAt(idx);
    _scores.removeWhere((sc) => sc.studentId == studentId);
    await SupabaseService.instance.deleteStudent(studentId);
    addAuditItem(
      'STUDENT REMOVED',
      'Removed student account ${target.name} (${target.studentId}).',
      _currentTeacher.name,
    );
    notifyListeners();
  }

  /// Enrolls [studentId] into [newSectionId] via `student_enrollments` without
  /// dropping any previously enrolled sections.
  Future<bool> moveStudentToSection(String studentId, String newSectionId) async {
    if (!isSuperAdmin || newSectionId.isEmpty) return false;
    final idx = _students.indexWhere((s) => s.studentId == studentId);
    if (idx == -1) return false;
    final old = _students[idx];
    if (isStudentInSection(studentId, newSectionId)) return true;

    final db = SupabaseService.instance;
    // Preserve prior primary section in student_enrollments so existing class membership isn't lost.
    if (old.sectionId.isNotEmpty &&
        _studentSectionIds[studentId]?.contains(old.sectionId) != true) {
      await db.upsertEnrollment(studentId, old.sectionId);
      _studentSectionIds.putIfAbsent(studentId, () => {}).add(old.sectionId);
    }

    final saved = await db.upsertEnrollment(studentId, newSectionId);
    if (!saved) return false;
    _studentSectionIds.putIfAbsent(studentId, () => {}).add(newSectionId);
    _enrollmentFlags[_enrollKey(studentId, newSectionId)] = (hasLec: true, hasLab: true);

    if (old.sectionId.isEmpty) {
      final updated = Student(
        studentId: old.studentId,
        name: old.name,
        email: old.email,
        inviteCodeUsed: old.inviteCodeUsed,
        sectionId: newSectionId,
        firstName: old.firstName,
        lastName: old.lastName,
        middleInitial: old.middleInitial,
      );
      _students[idx] = updated;
      if (db.isConfigured) {
        await db.upsertStudent(updated);
      }
    }

    addAuditItem(
      'STUDENT ENROLLED',
      'Admin enrolled ${old.name} (${old.studentId}) into section $newSectionId.',
      _currentTeacher.name,
      previousValue: old.sectionId,
      newValue: newSectionId,
    );
    notifyListeners();
    return true;
  }

  static String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Pure conflict check: true when [a] and [b] are the same active course or
  /// share the same subject, class schedule, and term.
  static bool coursesConflict(Course a, Course b) {
    if (a.isArchived || b.isArchived) return false;
    if (a.id == b.id) return true;
    return _norm(a.subject) == _norm(b.subject) &&
        _norm(a.schedule) == _norm(b.schedule) &&
        _norm(a.semester) == _norm(b.semester) &&
        _norm(a.schoolYear) == _norm(b.schoolYear);
  }

  /// Returns the other professor who already holds [candidate] (or an active
  /// course with the same subject and class time in the same term), or null.
  Teacher? findAssignmentConflict(String teacherId, Course candidate) {
    final effectiveCandidate = candidate.isArchived
        ? candidate.copyWith(
            id: '',
            isArchived: false,
            semester: _currentSemester,
            schoolYear: _currentSchoolYear,
          )
        : candidate;

    for (final other in _teachers) {
      if (other.id == teacherId) continue;
      for (final cid in other.courseIds) {
        final idx = _courses.indexWhere((c) => c.id == cid);
        if (idx == -1) continue;
        if (coursesConflict(effectiveCandidate, _courses[idx])) {
          return other;
        }
      }
    }
    return null;
  }

  /// Returns an error message if any requested course conflicts with another
  /// professor's active subject/schedule, or null when saved cleanly.
  Future<String?> setTeacherCourses(
    String teacherId,
    List<String> courseIds, {
    bool allowSameSchedule = false,
  }) async {
    if (!isSuperAdmin && !isProgramHead) return 'Not authorized.';
    final idx = _teachers.indexWhere((t) => t.id == teacherId);
    if (idx == -1) return 'Teacher not found.';
    final uniqueIds = courseIds.toSet().toList();

    if (!allowSameSchedule) {
      for (final cid in uniqueIds) {
        final cIdx = _courses.indexWhere((c) => c.id == cid);
        if (cIdx == -1) continue;
        final course = _courses[cIdx];
        final conflict = findAssignmentConflict(teacherId, course);
        if (conflict != null) {
          return 'Conflict: ${course.subject} (${course.schedule}) is already assigned to ${conflict.name}.';
        }
      }
    }

    final updated = _teachers[idx].copyWith(courseIds: uniqueIds);
    _teachers[idx] = updated;
    if (_currentTeacher.id == teacherId) {
      _currentTeacher = updated;
    }
    await SupabaseService.instance.upsertTeacher(updated);
    addAuditItem(
      'SUBJECTS ASSIGNED',
      'Updated assigned subjects for ${updated.name} (${uniqueIds.length} subject(s)).',
      _currentTeacher.name,
      newValue: uniqueIds.join(', '),
    );
    notifyListeners();
    return null;
  }
  List<AttendanceSession> get attendanceSessions => List.unmodifiable(_attendanceSessions.where((s) => s.sectionId == _activeSectionId));
  List<Lesson> get lessons => List.unmodifiable(_lessons.where(
      (l) => l.sectionId == _activeSectionId && (_currentRole != 'student' || l.isPublished)));
  List<Lesson> get allLessons => List.unmodifiable(_lessons);
  List<Announcement> get announcements => List.unmodifiable(_announcements.where((a) => a.sectionId == _activeSectionId));

  /// Returns all sections belonging to the active course.
  List<Section> get activeCourseSections {
    return _sections.where((sec) => sec.courseId == _activeCourseId).toList();
  }

  /// All sections for the active subject across visible non-archived courses
  /// (covers both multi-section courses and per-section courses from load import).
  List<Section> get activeSubjectSections {
    final activeSub = activeCourse.subject.trim().toLowerCase();
    if (activeSub.isEmpty) return activeCourseSections;
    final matchingCourseIds = courses
        .where((c) => !c.isArchived && c.subject.trim().toLowerCase() == activeSub)
        .map((c) => c.id)
        .toSet();
    if (matchingCourseIds.isEmpty) return activeCourseSections;
    return _sections.where((s) => matchingCourseIds.contains(s.courseId)).toList();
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
      if (act == null || !act.isLive) continue;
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
      // Authenticated-only RLS blocks anon queries; load once a session exists.
      if (db.currentUser != null) {
        try {
          await refreshAllData();
        } catch (e) {
          debugPrint('Error syncing with Supabase: $e');
        }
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

  Future<void> refreshAllData({bool silent = false}) async {
    final db = SupabaseService.instance;
    if (!db.isConfigured) return;
    _isRefreshing = true;
    if (!silent) notifyListeners();
    try {
      // Pass 1: resolve auth role + small shared metadata in parallel.
      final sUser = db.currentUser;
      final userEmail = sUser?.email;

      final metaFuture = Future.wait([
        db.getTeachers(),
        db.getCourses(),
        db.getSections(),
        db.getGradingCategories(),
        db.getEquivalentGradeRules(),
        db.getGradingSettings(),
        db.getSchoolTerm(),
        db.getLabGradingCategories(),
        db.getCourseTemplates(),
        if (userEmail != null) db.getTeacherByEmail(userEmail) else Future.value(null),
        if (userEmail != null) db.getStudentByEmail(userEmail) else Future.value(null),
        db.getAllSectionGradeOverrides(),
        db.getAllSectionSheetApprovals(),
      ]);
      final meta = await metaFuture;

      final dbTeachers = meta[0] as List<Teacher>;
      final dbCourses = meta[1] as List<Course>;
      final dbSections = meta[2] as List<Section>;
      final dbCategories = meta[3] as List<GradingCategory>;
      final dbRules = meta[4] as List<EquivalentGradeRule>;
      final dbSettings = meta[5] as GradingSettings?;
      final dbTerm = meta[6] as ({String semester, String schoolYear});
      final dbLabCategories = meta[7] as List<GradingCategory>;
      final dbCourseTemplates = meta[8] as Map<String, List<GradingCategory>>;
      final authTeacher = meta[9] as Teacher?;
      final authStudent = meta[10] as Student?;
      final dbOverrides = meta[11] as Map<String, Map<String, String>>;
      final dbApprovals = meta[12] as Map<String, Map<String, GradeSheetApproval>>;
      _sectionGradeOverrides
        ..clear()
        ..addAll(dbOverrides);
      _sectionSheetApprovals
        ..clear()
        ..addAll(dbApprovals);
      if (dbLabCategories.isNotEmpty) {
        _labCategories
          ..clear()
          ..addAll(dbLabCategories);
      }
      _courseTemplates
        ..clear()
        ..addAll(dbCourseTemplates);

      _currentSemester = dbTerm.semester;
      _currentSchoolYear = dbTerm.schoolYear;

      _teachers
        ..clear()
        ..addAll(dbTeachers);
      if (authTeacher != null) {
        _currentTeacher = authTeacher;
      } else if (authStudent != null || _currentStudent != null) {
        _currentTeacher = const Teacher(
          id: '',
          name: '',
          email: '',
          avatarUrl: '',
          courseIds: [],
        );
      }
      _courses
        ..clear()
        ..addAll(dbCourses);
      _sections
        ..clear()
        ..addAll(dbSections);
      _categories
        ..clear()
        ..addAll(dbCategories);
      _equivalentRules
        ..clear()
        ..addAll(dbRules);

      if (dbSettings != null) {
        _gradingSettings = dbSettings;
        GradeCalculationService.settings = dbSettings;
      }

      // Restore persistent session before scoping Pass 2 queries.
      if (userEmail != null) {
        _authenticatedEmail = userEmail;
      }
      final isSuperAdminUser =
          userEmail != null && userEmail.toLowerCase() == kSuperAdminEmail;

      if (authTeacher != null || isSuperAdminUser) {
        if (authTeacher != null) {
          _currentTeacher = authTeacher;
        }
        _currentStudent = null;
        _currentStudentId = null;
        final wasAuth = _isAuthenticated;
        _isAuthenticated = true;
        if (!wasAuth) {
          _activePersona = isSuperAdminUser
              ? 'super_admin'
              : (authTeacher?.role == 'program_head' ? 'program_head' : 'teacher');
          _currentRole = 'teacher';
          if (_activePersona == 'super_admin') {
            _currentRoute = 'admin-accounts';
          } else if (_activePersona == 'program_head') {
            _currentRoute = 'faculty-monitor';
          }
        }
      } else if (authStudent != null) {
        _currentStudent = authStudent;
        _currentStudentId = authStudent.studentId;
        if (_activeSectionId.isEmpty) {
          _activeSectionId = authStudent.sectionId;
        }
        _currentRole = 'student';
        _activePersona = 'student';
        _isAuthenticated = true;
        if (_currentRoute == 'dashboard') {
          _currentRoute = 'student-view';
        }
      }

      if (_categories.isEmpty && isSignedInAsTeacher) {
        await _seedDefaultCategories();
      }

      // Resolve active course and section to valid values within this user's visible courses.
      final visibleCourses = courses;
      if (_sections.isNotEmpty && _activeSectionId.isNotEmpty) {
        final match = _sections.where((s) => s.id == _activeSectionId);
        if (match.isNotEmpty && visibleCourses.any((c) => c.id == match.first.courseId)) {
          _activeCourseId = match.first.courseId;
        }
      }
      if (visibleCourses.isNotEmpty) {
        if (!visibleCourses.any((c) => c.id == _activeCourseId)) {
          _activeCourseId = visibleCourses.first.id;
        }
      } else {
        _activeCourseId = '';
        _activeSectionId = '';
      }
      if (_sections.isNotEmpty && _activeCourseId.isNotEmpty) {
        final courseSections = _sections.where((s) => s.courseId == _activeCourseId).toList();
        if (!courseSections.any((s) => s.id == _activeSectionId)) {
          _activeSectionId = courseSections.isNotEmpty ? courseSections.first.id : '';
        }
      } else {
        _activeSectionId = '';
      }

      // Pass 2: fetch section/student-scoped records in parallel (avoids 1,000-row cap).
      // Staff load all students & enrollments so dashboard/course counts stay accurate across every section.
      final isStaffSession = authTeacher != null || isSuperAdminUser;
      final scopedStudentId = isStaffSession ? null : authStudent?.studentId;
      final scopedSectionId = _activeSectionId.isNotEmpty ? _activeSectionId : null;
      final studentFilterSection = (isStaffSession || authStudent == null) ? null : scopedSectionId;

      final scoped = await Future.wait([
        db.getStudents(sectionId: studentFilterSection),
        db.getActivities(
          sectionId: isStaffSession ? scopedSectionId : null,
          forStudent: !isStaffSession,
        ),
        db.getAttendanceSessions(sectionId: scopedSectionId, studentId: scopedStudentId),
        db.getLessons(),
        db.getAnnouncements(),
        if (isStaffSession || authStudent == null)
          db.getAuditLogs(limit: 200)
        else
          Future.value(<AuditLogEntry>[]),
        db.getEnrollments(
          studentId: scopedStudentId,
          sectionId: null,
        ),
      ]);

      final dbStudents = scoped[0] as List<Student>;
      final dbActivities = scoped[1] as List<Activity>;
      final dbAttendance = scoped[2] as List<AttendanceSession>;
      final dbLessons = scoped[3] as List<Lesson>;
      final dbAnnouncements = scoped[4] as List<Announcement>;
      final dbAudit = scoped[5] as List<AuditLogEntry>;
      final dbEnrollments =
          scoped[6] as List<({String studentId, String sectionId, bool hasLec, bool hasLab})>;

      _studentSectionIds.clear();
      _enrollmentFlags.clear();
      for (final e in dbEnrollments) {
        _studentSectionIds.putIfAbsent(e.studentId, () => {}).add(e.sectionId);
        _enrollmentFlags[_enrollKey(e.studentId, e.sectionId)] =
            (hasLec: e.hasLec, hasLab: e.hasLab);
      }
      if (authStudent != null && _activeSectionId.isEmpty) {
        final enrolled = enrolledSectionIdsFor(authStudent.studentId);
        if (enrolled.isNotEmpty) {
          _activeSectionId = enrolled.first;
          final match = _sections.where((s) => s.id == _activeSectionId);
          if (match.isNotEmpty) _activeCourseId = match.first.courseId;
        }
      }

      // Pass 3: fetch only grade_records for this student or the active section's activities.
      final dbScores = await db.getGradeRecords(
        studentId: scopedStudentId,
        activityIds: scopedStudentId == null ? dbActivities.map((a) => a.id).toList() : null,
      );

      _students
        ..clear()
        ..addAll(dbStudents);
      _activities
        ..clear()
        ..addAll(dbActivities);
      _scores
        ..clear()
        ..addAll(dbScores);
      _attendanceSessions
        ..clear()
        ..addAll(dbAttendance);
      _lessons
        ..clear()
        ..addAll(dbLessons);
      _announcements
        ..clear()
        ..addAll(dbAnnouncements);
      _auditLog
        ..clear()
        ..addAll(dbAudit);

      notifyListeners();
      debugPrint('Successfully refreshed GradeCraft datasets from Supabase!');
    } catch (e) {
      debugPrint('Error refreshing database data: $e');
    } finally {
      _isRefreshing = false;
      _ensureRealtimeSync();
      notifyListeners();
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

      // Auto-select the student's enrolled section in the new course (or first section for staff).
      final courseSections = _sections.where((s) => s.courseId == courseId).toList();
      if (courseSections.isNotEmpty) {
        if (_currentRole == 'student' && activeStudentId.isNotEmpty) {
          final enrolled = enrolledSectionIdsFor(activeStudentId);
          final match = courseSections.where((s) => enrolled.contains(s.id));
          _activeSectionId = match.isNotEmpty ? match.first.id : courseSections.first.id;
        } else {
          _activeSectionId = courseSections.first.id;
        }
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

  Future<void> addActivity(Activity activity, {String? targetSectionId}) async {
    final finalSectionId = targetSectionId ?? activity.sectionId;
    // copyWith keeps every field (instructions, availability window, online
    // submission, gradebook linkage, draft state) — rebuilding the object by
    // hand silently dropped them before.
    final sectionedActivity = activity.copyWith(sectionId: finalSectionId);
    _activities.add(sectionedActivity);

    // Batch-insert 0.0 defaults for all students in the target section (1 HTTP call).
    final targetStudents = _students.where((s) => s.sectionId == finalSectionId).toList();
    final defaultRecords = targetStudents
        .map((stud) => GradeRecord(
              studentId: stud.studentId,
              activityId: sectionedActivity.id,
              rawScore: 0.0,
            ))
        .toList();
    _scores.addAll(defaultRecords);
    notifyListeners();

    await SupabaseService.instance.upsertActivity(sectionedActivity);
    SupabaseService.instance.upsertGradeRecords(defaultRecords);

    // Drafts and future-scheduled posts stay out of the students' feed, so they must not buzz phones either.
    if (sectionedActivity.isLive) {
      _notifyStudents('New activity', sectionedActivity.title, [finalSectionId]);
    }

    final auditCat = sectionedActivity.isScheduled
        ? 'ACTIVITY SCHEDULED'
        : (sectionedActivity.isPublished ? 'ACTIVITY CREATED' : 'ACTIVITY DRAFTED');
    final stateLabel = sectionedActivity.isScheduled
        ? 'scheduled'
        : (sectionedActivity.isPublished ? 'published' : 'draft');

    addAuditItem(
      auditCat,
      'Created $stateLabel activity "${activity.title}" '
          '(HPS: ${activity.hps.toInt()}) in category ${activity.categoryName} assigned to Section $finalSectionId.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      newValue: 'HPS ${activity.hps.toInt()} · ${activity.categoryName}',
      sourceId: sectionedActivity.id,
      sourceLabel: activity.title,
    );
    _bumpCourseMinorVersion(_activeCourseId);
  }

  Future<void> deleteActivity(String activityId) async {
    final removed = _activities.where((a) => a.id == activityId).toList();
    _activities.removeWhere((a) => a.id == activityId);
    _scores.removeWhere((sc) => sc.activityId == activityId);
    await SupabaseService.instance.deleteActivity(activityId);
    if (removed.isNotEmpty) {
      addAuditItem(
        'ACTIVITY DELETED',
        'Deleted activity "${removed.first.title}" from ${activeCourse.subject}.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
        sourceLabel: removed.first.title,
      );
      _bumpCourseMinorVersion(_activeCourseId);
    }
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
    addAuditItem(
      'ACTIVITY UPDATED',
      'Updated activity "${activity.title}" in ${activeCourse.subject}.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      sourceId: activity.id,
      sourceLabel: activity.title,
    );
    _bumpCourseMinorVersion(_activeCourseId);
    notifyListeners();
  }

  void saveStudentScore(String studentId, String activityId, double rawScore, {List<QuizSubmissionAnswer> answers = const [], String remarks = ''}) {
    final act = _activities.firstWhere((a) => a.id == activityId, orElse: () => Activity(id: activityId, title: 'Activity', categoryName: 'General', hps: 100, date: '', period: GradingPeriod.midterm, sectionId: ''));
    // Submitted/approved sheets are locked: edits wait for a Program Head reopen.
    if (isSheetLocked(act.sectionId, act.period, isLab: act.isLabActivity)) return;
    final stud = _students.firstWhere((s) => s.studentId == studentId, orElse: () => Student(studentId: studentId, name: studentId));

    // Capture the prior value before it is replaced, so the audit trail can show
    // what the gradebook cell actually changed from.
    final existingIdx = _scores.indexWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final String previous = existingIdx == -1
        ? '—'
        : '${_trim(_scores[existingIdx].rawScore)}/${_trim(act.hps)}';
    final existingAnswers =
        existingIdx == -1 ? const <QuizSubmissionAnswer>[] : _scores[existingIdx].answers;

    _scores.removeWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final gr = GradeRecord(
      studentId: studentId,
      activityId: activityId,
      rawScore: rawScore,
      remarks: remarks,
      // Score-only saves (gradebook cells, rubric sliders) must not wipe submitted answers/attachments.
      answers: answers.isNotEmpty ? answers : existingAnswers,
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

  /// Submits a student's quiz attempt via the server-side grading RPC when connected
  /// as a student (preventing client-side score tampering), falling back to local
  /// `QuizQuestion.gradeAnswer` in offline tests or teacher/admin preview.
  Future<GradeRecord> submitStudentQuiz(
    String studentId,
    String activityId,
    Map<String, String> responses,
  ) async {
    final act = _activities.firstWhere(
      (a) => a.id == activityId,
      orElse: () => Activity(
        id: activityId,
        title: 'Quiz',
        categoryName: 'Quizzes',
        hps: 100,
        date: '',
        period: GradingPeriod.midterm,
        sectionId: '',
      ),
    );

    final db = SupabaseService.instance;
    if (_currentRole == 'student' && db.isConfigured && studentId.isNotEmpty) {
      final serverRecord = await db.submitStudentQuizRpc(
        activityId: activityId,
        responses: responses,
      );
      if (serverRecord != null) {
        _scores.removeWhere((s) => s.studentId == studentId && s.activityId == activityId);
        _scores.add(serverRecord);
        notifyListeners();
        return serverRecord;
      }
    }

    double calculatedScore = 0.0;
    final submittedAt = DateTime.now().toIso8601String();
    final existingIdx =
        _scores.indexWhere((s) => s.studentId == studentId && s.activityId == activityId);
    final existingComments = existingIdx == -1
        ? const <QuizSubmissionAnswer>[]
        : _scores[existingIdx]
            .answers
            .where((a) => a.questionId == kCommentQuestionId)
            .toList();

    final answers = <QuizSubmissionAnswer>[];
    for (final q in act.questions) {
      final studentAns = responses[q.id]?.trim() ?? '';
      final graded = q.gradeAnswer(studentAns);
      calculatedScore += graded.score;
      answers.add(QuizSubmissionAnswer(
        questionId: q.id,
        answerText: studentAns,
        score: graded.score,
        isGraded: graded.isGraded,
        submittedAt: submittedAt,
      ));
    }
    answers.addAll(existingComments);

    final record = GradeRecord(
      studentId: studentId,
      activityId: activityId,
      rawScore: calculatedScore,
      remarks: 'Submitted online',
      answers: answers,
    );
    if (studentId.isNotEmpty) {
      saveStudentScore(
        studentId,
        activityId,
        calculatedScore,
        answers: answers,
        remarks: 'Submitted online',
      );
    }
    return record;
  }

  /// Turns in a student's file/link attachments for a non-quiz activity, preserving
  /// any grade and private comments already posted.
  void submitWork(String studentId, String activityId, List<String> attachments) {
    final act = _activities.firstWhere((a) => a.id == activityId,
        orElse: () => Activity(id: activityId, title: 'Activity', categoryName: 'General', hps: 100, date: '', period: GradingPeriod.midterm, sectionId: ''));
    final idx = _scores.indexWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final existing = idx == -1 ? null : _scores[idx];
    final existingComments = existing?.answers
            .where((a) => a.questionId == kCommentQuestionId)
            .toList() ??
        const <QuizSubmissionAnswer>[];
    final values = attachments.where((a) => a.trim().isNotEmpty).map((a) => a.trim()).toList();
    final submittedAt = DateTime.now().toIso8601String();
    final record = GradeRecord(
      studentId: studentId,
      activityId: activityId,
      rawScore: existing?.rawScore ?? 0,
      remarks: existing?.remarks ?? '',
      answers: [
        for (final v in values)
          QuizSubmissionAnswer(
              questionId: kAttachmentQuestionId, answerText: v, submittedAt: submittedAt),
        // Link-only turn-ins have no payload; the marker records that work was handed in.
        if (values.isEmpty)
          QuizSubmissionAnswer(
              questionId: kTurnInMarkerId, answerText: '', submittedAt: submittedAt),
        ...existingComments,
      ],
    );
    if (idx == -1) {
      _scores.add(record);
    } else {
      _scores[idx] = record;
    }
    final db = SupabaseService.instance;
    if (_currentRole == 'student' && db.isConfigured) {
      db.submitStudentWorkRpc(activityId: activityId, attachments: values);
    } else {
      db.upsertGradeRecord(record);
    }
    addAuditItem(
      'WORK TURNED IN',
      'Turned in ${values.length} attachment(s) for "${act.title}".',
      _currentRole == 'teacher' ? _currentTeacher.name : (activeStudent?.name ?? 'Student'),
      sourceId: act.id,
      sourceLabel: act.title,
      targetStudent: studentId,
    );
    notifyListeners();
  }

  /// Two-way private feedback on a submission (teacher or student reply).
  void addSubmissionComment(
    String studentId,
    String activityId,
    String body, {
    String? authorRoleOverride,
  }) {
    final text = body.trim();
    if (text.isEmpty) return;
    final act = _activities.firstWhere((a) => a.id == activityId,
        orElse: () => Activity(id: activityId, title: 'Activity', categoryName: 'General', hps: 100, date: '', period: GradingPeriod.midterm, sectionId: ''));
    final stud = _students.firstWhere((s) => s.studentId == studentId,
        orElse: () => Student(studentId: studentId, name: studentId));

    final isStudentAuthor =
        (authorRoleOverride ?? (_currentRole == 'student' ? 'student' : 'teacher')) == 'student';
    final role = isStudentAuthor ? 'student' : 'teacher';
    final authorName = isStudentAuthor ? stud.name : _currentTeacher.name;

    final idx = _scores.indexWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    final existing = idx == -1 ? null : _scores[idx];
    final record = GradeRecord(
      studentId: studentId,
      activityId: activityId,
      rawScore: existing?.rawScore ?? 0,
      remarks: existing?.remarks ?? '',
      answers: [
        ...?existing?.answers,
        QuizSubmissionAnswer(
          questionId: kCommentQuestionId,
          answerText: text,
          submittedAt: DateTime.now().toIso8601String(),
          authorRole: role,
          authorName: authorName,
        ),
      ],
    );
    if (idx == -1) {
      _scores.add(record);
    } else {
      _scores[idx] = record;
    }
    final db = SupabaseService.instance;
    if (_currentRole == 'student' && db.isConfigured) {
      db.appendSubmissionCommentRpc(
        studentId: studentId,
        activityId: activityId,
        body: text,
        authorRole: role,
        authorName: authorName,
      );
    } else {
      db.upsertGradeRecord(record);
    }

    addAuditItem(
      'SUBMISSION COMMENT',
      '${isStudentAuthor ? stud.name : _currentTeacher.name} commented on ${stud.name}\'s submission for "${act.title}".',
      authorName.isNotEmpty ? authorName : 'System',
      newValue: text,
      sourceId: act.id,
      sourceLabel: act.title,
      targetStudent: studentId,
    );
    notifyListeners();
  }

  /// Withdraws turned-in attachments; a teacher-posted grade or private comment thread stays intact.
  void unsubmitWork(String studentId, String activityId) {
    final idx = _scores.indexWhere((sc) => sc.studentId == studentId && sc.activityId == activityId);
    if (idx == -1) return;
    final existing = _scores[idx];
    final keptComments =
        existing.answers.where((a) => a.questionId == kCommentQuestionId).toList();
    final db = SupabaseService.instance;
    if (existing.rawScore == 0 && existing.remarks.isEmpty && keptComments.isEmpty) {
      _scores.removeAt(idx);
      if (_currentRole == 'student' && db.isConfigured) {
        db.submitStudentWorkRpc(activityId: activityId, unsubmit: true);
      } else {
        db.deleteGradeRecord(studentId, activityId);
      }
    } else {
      final record = GradeRecord(
        studentId: studentId,
        activityId: activityId,
        rawScore: existing.rawScore,
        remarks: existing.remarks,
        // Withdrawing files must not delete teacher/student feedback.
        answers: keptComments,
      );
      _scores[idx] = record;
      if (_currentRole == 'student' && db.isConfigured) {
        db.submitStudentWorkRpc(activityId: activityId, unsubmit: true);
      } else {
        db.upsertGradeRecord(record);
      }
    }
    final act = _activities.firstWhere((a) => a.id == activityId,
        orElse: () => Activity(id: activityId, title: 'Activity', categoryName: 'General', hps: 100, date: '', period: GradingPeriod.midterm, sectionId: ''));
    addAuditItem(
      'WORK UNSUBMITTED',
      'Unsubmitted work for "${act.title}".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      sourceId: act.id,
      sourceLabel: act.title,
      targetStudent: studentId,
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

  /// Publishes a draft/scheduled activity immediately, or returns one to draft.
  void setActivityPublished(String activityId, bool published) {
    final idx = _activities.indexWhere((a) => a.id == activityId);
    if (idx == -1) return;
    final oldAct = _activities[idx];
    if (oldAct.isLive == published && !oldAct.isScheduled) return;
    final updated = oldAct.copyWith(isPublished: published, clearPublishAt: true);
    _activities[idx] = updated;
    SupabaseService.instance.upsertActivity(updated);

    addAuditItem(
      published ? 'GRADES PUBLISHED' : 'RETURNED TO DRAFT',
      published
          ? 'Published "${oldAct.title}" — its scores now count toward computed grades and are visible to students.'
          : 'Returned "${oldAct.title}" to draft — its scores are withheld from students and excluded from computation.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      previousValue: oldAct.isScheduled
          ? 'Scheduled'
          : (oldAct.isPublished ? 'Published' : 'Draft'),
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

  /// Attendance sessions for the active section, optionally scoped to LEC (`isLab: false`) or LAB (`isLab: true`).
  List<AttendanceSession> attendanceSessionsForSheet({bool? isLab}) =>
      List.unmodifiable(_attendanceSessions.where((s) =>
          s.sectionId == _activeSectionId && (isLab == null || s.isLab == isLab)));

  /// Number of attendance sessions held for the active section in a period —
  /// this is the HPS of that period's AT column.
  int attendanceSessionCountFor(GradingPeriod period, {bool? isLab}) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return _attendanceSessions
        .where((s) =>
            s.sectionId == _activeSectionId &&
            (isLab == null || s.isLab == isLab) &&
            (s.period == GradingPeriod.prelim ? GradingPeriod.midterm : s.period) == target)
        .length;
  }

  /// Rebuilds the independent LEC and LAB AT columns of each grading period from the attendance register.
  void syncAttendanceToGradebook({
    double lateWeight = -1,
    double excusedWeight = -1,
    bool silent = false,
  }) {
    final late = lateWeight >= 0 ? lateWeight : _attendanceLateWeight;
    final excused = excusedWeight >= 0 ? excusedWeight : _attendanceExcusedWeight;

    final activeSessions =
        _attendanceSessions.where((s) => s.sectionId == _activeSectionId).toList();
    final hasLabCourse = activeCourse.schedule.contains('LAB:');

    // Group the register by (period, isLab) so LEC and LAB Sched IDs get independent 5% Attendance columns.
    final byGroup = <(GradingPeriod, bool), List<AttendanceSession>>{};
    for (final s in activeSessions) {
      final p = s.period == GradingPeriod.prelim ? GradingPeriod.midterm : s.period;
      final lab = hasLabCourse && s.isLab;
      byGroup.putIfAbsent((p, lab), () => []).add(s);
    }

    // Clean up orphaned attendance activities when all sessions for a (period, isLab) bucket were deleted.
    for (final p in const [GradingPeriod.midterm, GradingPeriod.finalPeriod]) {
      for (final lab in const [false, true]) {
        if (byGroup.containsKey((p, lab))) continue;
        final orphanId = lab
            ? 'att_lab_${_activeSectionId}_${p.name}'
            : 'att_${_activeSectionId}_${p.name}';
        final idx = _activities.indexWhere((a) => a.id == orphanId);
        if (idx != -1) {
          _activities.removeAt(idx);
          _scores.removeWhere((sc) => sc.activityId == orphanId);
          SupabaseService.instance.deleteActivity(orphanId);
        }
      }
    }

    if (byGroup.isEmpty) return;

    for (final entry in byGroup.entries) {
      final period = entry.key.$1;
      final isLab = entry.key.$2;
      final sessions = entry.value;
      final sheetStudents = hasLabCourse ? studentsForSheet(isLab: isLab) : students;

      // HPS == number of class meetings held this term on this sheet.
      final double hps = sessions.length.toDouble();
      final attActivityId = isLab
          ? 'att_lab_${_activeSectionId}_${period.name}'
          : 'att_${_activeSectionId}_${period.name}';
      final existingIdx = _activities.indexWhere((a) => a.id == attActivityId);

      final latestDate = sessions.map((s) => s.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
      final actTitle = isLab
          ? 'LAB Attendance (${sessions.length} sessions)'
          : 'Attendance (${sessions.length} sessions)';
      final actType = isLab ? 'LAB: Attendance-based activity' : 'Attendance-based activity';

      final attActivity = existingIdx == -1
          ? Activity(
              id: attActivityId,
              title: actTitle,
              categoryName: 'Attendance',
              hps: hps,
              date: latestDate,
              period: period,
              sectionId: _activeSectionId,
              activityType: actType,
            )
          : _activities[existingIdx].copyWith(
              hps: hps,
              date: latestDate,
              title: actTitle,
              sectionId: _activeSectionId,
              activityType: actType,
            );

      if (existingIdx == -1) {
        _activities.add(attActivity);
      } else {
        _activities[existingIdx] = attActivity;
      }
      SupabaseService.instance.upsertActivity(attActivity);

      for (final stud in sheetStudents) {
        double earned = 0.0;
        var absences = 0;

        for (final session in sessions) {
          final status = session.records[stud.studentId];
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

    final summary = byGroup.entries
        .map((e) => '${e.key.$2 ? 'LAB ' : ''}${_periodLabel(e.key.$1)} ${e.value.length} sessions')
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

  /// Renames a grading category and migrates matching activities so existing scores stay linked.
  void renameGradingCategory(
    String oldName,
    String newName,
    GradingPeriod period, {
    String? subject,
    bool isLab = false,
  }) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || oldName.toLowerCase() == trimmed.toLowerCase()) return;

    if (subject == null && !isLab) {
      final idx = _categories.indexWhere(
          (c) => c.name.toLowerCase() == oldName.toLowerCase() && c.period == period);
      if (idx != -1) {
        final removed = _categories.removeAt(idx);
        SupabaseService.instance.deleteGradingCategory(removed.name, period);
      }
    }

    final targetPeriod = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    final subjectCourseIds = subject == null
        ? null
        : _courses
            .where((c) => c.subject.toLowerCase() == subject.toLowerCase())
            .map((c) => c.id)
            .toSet();

    for (var i = 0; i < _activities.length; i++) {
      final act = _activities[i];
      final actPeriod = act.period == GradingPeriod.prelim ? GradingPeriod.midterm : act.period;
      if (actPeriod != targetPeriod) continue;
      if (act.categoryName.toLowerCase() != oldName.toLowerCase()) continue;
      if (subjectCourseIds != null && !subjectCourseIds.contains(act.sectionId)) continue;

      final updated = act.copyWith(categoryName: trimmed);
      _activities[i] = updated;
      SupabaseService.instance.upsertActivity(updated);
    }
  }

  /// All category names known for a period, in template order.
  List<GradingCategory> categoriesForPeriod(GradingPeriod period) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return _categories
        .where((c) => (c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period) == target)
        .toList();
  }

  // --- SEPARATE LAB GRADE SHEET TEMPLATE ---

  final List<GradingCategory> _labCategories = List<GradingCategory>.from(kDefaultLabGradingCategories);

  List<GradingCategory> get labCategories => List.unmodifiable(_labCategories);

  List<GradingCategory> labCategoriesForPeriod(GradingPeriod period) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return _labCategories
        .where((c) => (c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period) == target)
        .toList();
  }

  void saveLabGradingTemplate(List<GradingCategory> updated) {
    _labCategories
      ..clear()
      ..addAll(updated);
    SupabaseService.instance.saveLabGradingCategories(updated);
    addAuditItem(
      'LAB TEMPLATE UPDATED',
      'Updated LAB grading weights across Midterm and Final periods.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
  }

  // --- PER-SUBJECT LEC/LAB GRADING OVERRIDES ---

  final Map<String, List<GradingCategory>> _courseTemplates = {};

  static String _subjectTemplateKey(String subject, {required bool isLab}) =>
      '${subject.trim().toLowerCase()}|${isLab ? 'lab' : 'lec'}';

  List<GradingCategory> templateForSubject(String subject, {required bool isLab}) {
    final custom = _courseTemplates[_subjectTemplateKey(subject, isLab: isLab)];
    if (custom != null && custom.isNotEmpty) return List.unmodifiable(custom);
    return isLab ? labCategories : categories;
  }

  List<GradingCategory> categoriesForCourse(
    String subject,
    GradingPeriod period, {
    bool isLab = false,
  }) {
    final target = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    final list = templateForSubject(subject, isLab: isLab);
    return list
        .where((c) => (c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period) == target)
        .toList();
  }

  void saveSubjectGradingTemplate(
    String subject,
    List<GradingCategory> updated, {
    required bool isLab,
  }) {
    _courseTemplates[_subjectTemplateKey(subject, isLab: isLab)] =
        List<GradingCategory>.from(updated);
    SupabaseService.instance.saveCourseTemplates(_courseTemplates);
    addAuditItem(
      isLab ? 'SUBJECT LAB TEMPLATE UPDATED' : 'SUBJECT LEC TEMPLATE UPDATED',
      'Updated ${isLab ? 'LAB' : 'LEC'} grading weights for "$subject".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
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

    // Check if inviteCode matches any Section LEC or LAB invite code first!
    final secIdx = _sections.indexWhere(
      (s) =>
          s.inviteCode.toUpperCase() == sanitizedCode ||
          (s.labInviteCode.isNotEmpty && s.labInviteCode.toUpperCase() == sanitizedCode),
    );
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
            middleInitial: _currentStudent?.middleInitial ?? '',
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
            middleInitial: _currentStudent?.middleInitial ?? '',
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

  /// Best-effort Web Push to the students of [sectionIds]. Silent when the Edge
  /// Function is not deployed — the in-app bell stays the fallback.
  void _notifyStudents(String heading, String title, Iterable<String> sectionIds) {
    final ids = sectionIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return;
    SupabaseService.instance.sendPush(
      sectionIds: ids,
      title: '$heading in ${activeCourse.subject}',
      body: title,
    );
  }

  /// Posts to [sectionIds] when given (one lesson per section), otherwise to
  /// the lesson's own section. [allSections] selects every subject section.
  Future<bool> addLesson(Lesson lesson, {bool allSections = false, Set<String>? sectionIds}) async {
    final subjectSections = activeSubjectSections;
    final selected = allSections
        ? subjectSections.map((s) => s.id).toSet()
        : {...?sectionIds};
    if (selected.isEmpty) selected.add(lesson.sectionId);
    final targets = (selected.length == 1 && selected.contains(lesson.sectionId))
        ? [lesson]
        : subjectSections
            .where((sec) => selected.contains(sec.id))
            .map((sec) {
              final relIds = lesson.linkedActivityIds.map((relId) {
                if (relId.isNotEmpty &&
                    lesson.sectionId.isNotEmpty &&
                    relId.endsWith('_${lesson.sectionId}')) {
                  final candidate =
                      '${relId.substring(0, relId.length - lesson.sectionId.length - 1)}_${sec.id}';
                  if (_activities.isEmpty || _activities.any((a) => a.id == candidate)) {
                    return candidate;
                  }
                }
                return relId;
              }).toList();
              return lesson.copyWith(
                id: '${lesson.id}_${sec.id}',
                relatedActivityIds: relIds,
                sectionId: sec.id,
                courseId: sec.courseId,
              );
            })
            .toList();

    final saved = <Lesson>[];
    for (final item in targets) {
      if (!await SupabaseService.instance.upsertLesson(item)) continue;
      _lessons.add(item);
      saved.add(item);
      addAuditItem(
        'LESSON CREATED',
        'Created lesson "${item.title}" for section ${item.sectionId}.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
    }
    if (saved.isEmpty) return false;
    _notifyStudents('New lesson', lesson.title, saved.map((t) => t.sectionId));
    _bumpCourseMinorVersion(lesson.courseId.isNotEmpty ? lesson.courseId : _activeCourseId);
    notifyListeners();
    return true;
  }

  Future<bool> updateLesson(Lesson lesson) async {
    final idx = _lessons.indexWhere((l) => l.id == lesson.id);
    if (idx == -1) return false;
    if (!await SupabaseService.instance.upsertLesson(lesson)) return false;
    _lessons[idx] = lesson;
    addAuditItem(
      'LESSON UPDATED',
      'Updated lesson "${lesson.title}" metadata.',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    _bumpCourseMinorVersion(lesson.courseId.isNotEmpty ? lesson.courseId : _activeCourseId);
    notifyListeners();
    return true;
  }

  /// Persists a new ordering and grading period assignment for week groups in
  /// the active section, and syncs any linked quiz/activity's grading period.
  Future<void> reorderLessonWeeks(
    List<({String groupName, GradingPeriod period, int sortOrder})> orderedWeeks,
  ) async {
    final byGroup = {for (final w in orderedWeeks) w.groupName: w};
    final toPersist = <Lesson>[];
    final remappedActivities = <(String, GradingPeriod)>[];

    for (var i = 0; i < _lessons.length; i++) {
      final l = _lessons[i];
      if (l.sectionId != _activeSectionId) continue;
      final key = l.duration.isNotEmpty ? l.duration : 'General Modules';
      final target = byGroup[key];
      if (target == null) continue;
      final periodChanged = l.period != target.period;
      if (!periodChanged && l.sortOrder == target.sortOrder) continue;
      final updated = l.copyWith(period: target.period, sortOrder: target.sortOrder);
      _lessons[i] = updated;
      toPersist.add(updated);
      for (final actId in l.linkedActivityIds) {
        final actIdx = _activities.indexWhere((a) => a.id == actId);
        if (actIdx != -1 && _activities[actIdx].period != target.period) {
          remappedActivities.add((actId, target.period));
        }
      }
    }

    for (final (actId, newPeriod) in remappedActivities) {
      remapActivity(actId, period: newPeriod);
    }
    notifyListeners();
    for (final l in toPersist) {
      await SupabaseService.instance.upsertLesson(l);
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
      _bumpCourseMinorVersion(lesson.courseId.isNotEmpty ? lesson.courseId : _activeCourseId);
      notifyListeners();
    }
  }

  // --- ANNOUNCEMENT MUTATORS ---

  /// Posts to [sectionIds] when given (one announcement per section), otherwise
  /// to the announcement's own section. [allSections] selects every subject section.
  Future<void> addAnnouncement(Announcement announcement,
      {bool allSections = false, Set<String>? sectionIds}) async {
    final subjectSections = activeSubjectSections;
    final selected = allSections
        ? subjectSections.map((s) => s.id).toSet()
        : {...?sectionIds};
    if (selected.isEmpty) selected.add(announcement.sectionId);
    final targets = (selected.length == 1 && selected.contains(announcement.sectionId))
        ? [announcement]
        : subjectSections
            .where((sec) => selected.contains(sec.id))
            .map((sec) => Announcement(
                  id: '${announcement.id}_${sec.id}',
                  title: announcement.title,
                  content: announcement.content,
                  createdAt: announcement.createdAt,
                  category: announcement.category,
                  sectionId: sec.id,
                  courseId: sec.courseId,
                ))
            .toList();

    for (final item in targets) {
      _announcements.add(item);
      await SupabaseService.instance.upsertAnnouncement(item);
      addAuditItem(
        'ANNOUNCEMENT CREATED',
        'Created announcement "${item.title}" for section ${item.sectionId}.',
        _currentRole == 'teacher' ? _currentTeacher.name : 'System',
      );
    }
    _notifyStudents(
        'New announcement', announcement.title, targets.map((a) => a.sectionId));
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

  Future<void> updateAnnouncement(Announcement announcement) async {
    final idx = _announcements.indexWhere((a) => a.id == announcement.id);
    if (idx == -1) return;
    _announcements[idx] = announcement;
    await SupabaseService.instance.upsertAnnouncement(announcement);
    addAuditItem(
      'ANNOUNCEMENT UPDATED',
      'Updated announcement "${announcement.title}".',
      _currentRole == 'teacher' ? _currentTeacher.name : 'System',
    );
    notifyListeners();
  }

  // --------------------------------------------------- VERSIONED SYLLABUS ---

  final Map<String, List<SyllabusVersion>> _syllabusVersionsByCode = {};

  List<SyllabusVersion> syllabusVersionsFor(String subjectCode) {
    final key = subjectCode.trim().toUpperCase();
    return List.unmodifiable(_syllabusVersionsByCode[key] ?? const []);
  }

  SyllabusVersion? latestSyllabusFor(String subjectCode) {
    final list = syllabusVersionsFor(subjectCode);
    return list.isEmpty ? null : list.first;
  }

  Future<List<SyllabusVersion>> loadSyllabusVersions(String subjectCode) async {
    final key = subjectCode.trim().toUpperCase();
    if (key.isEmpty) return const [];
    final db = SupabaseService.instance;
    if (db.isConfigured) {
      final fetched = await db.getSyllabusVersions(key);
      _syllabusVersionsByCode[key] = fetched;
      notifyListeners();
    }
    return syllabusVersionsFor(key);
  }

  Future<SyllabusVersion> saveSyllabusVersion({
    required String subjectCode,
    String? courseId,
    required CourseSyllabus data,
    required String changeNote,
  }) async {
    final key = subjectCode.trim().toUpperCase();
    final existing = List<SyllabusVersion>.from(_syllabusVersionsByCode[key] ?? const []);
    final nextVersion = existing.isEmpty
        ? 1
        : existing.map((v) => v.versionNumber).reduce((a, b) => a > b ? a : b) + 1;
    final actor = _currentTeacher.name.trim().isNotEmpty ? _currentTeacher.name.trim() : 'Faculty';
    final role = _activePersona == 'super_admin'
        ? 'super_admin'
        : (isProgramHead ? 'program_head' : 'teacher');

    SyllabusVersion saved;
    final db = SupabaseService.instance;
    if (db.isConfigured) {
      final inserted = await db.insertSyllabusVersion(
        subjectCode: key,
        courseId: courseId,
        versionNumber: nextVersion,
        data: data,
        changeNote: changeNote,
        updatedBy: actor,
        updatedByRole: role,
      );
      saved = inserted ??
          SyllabusVersion(
            id: 'local-$key-v$nextVersion',
            subjectCode: key,
            courseId: courseId ?? '',
            versionNumber: nextVersion,
            data: data,
            changeNote: changeNote.trim(),
            updatedBy: actor,
            updatedByRole: role,
            createdAt: DateTime.now(),
          );
    } else {
      saved = SyllabusVersion(
        id: 'local-$key-v$nextVersion',
        subjectCode: key,
        courseId: courseId ?? '',
        versionNumber: nextVersion,
        data: data,
        changeNote: changeNote.trim(),
        updatedBy: actor,
        updatedByRole: role,
        createdAt: DateTime.now(),
      );
    }

    _syllabusVersionsByCode[key] = [saved, ...existing];
    addAuditItem(
      'SYLLABUS UPDATED',
      'Saved $key syllabus ${saved.versionLabel}${changeNote.trim().isEmpty ? '' : ': ${changeNote.trim()}'}.',
      actor,
      newValue: saved.versionLabel,
      sourceLabel: 'Course Syllabus',
    );
    notifyListeners();
    return saved;
  }

  // ---------------------------------------------------------------------------
  // P0.4 / P1 / P2 / P3: GRC GRADE OVERRIDES, PROGRAM HEAD APPROVAL, ROSTER & TODO
  // ---------------------------------------------------------------------------

  /// sectionId -> ("<lec|lab>|<studentId>" -> "INC"|"UD"|"OD"|"FDA")
  final Map<String, Map<String, String>> _sectionGradeOverrides = {};

  /// sectionId -> ("<midterm|finalPeriod>|<lec|lab>" -> GradeSheetApproval)
  final Map<String, Map<String, GradeSheetApproval>> _sectionSheetApprovals = {};

  static String _overrideKey(String studentId, {required bool isLab}) =>
      '${isLab ? 'lab' : 'lec'}|$studentId';

  static String _approvalKey(GradingPeriod period, {required bool isLab}) {
    final p = period == GradingPeriod.prelim ? GradingPeriod.midterm : period;
    return '${p.name}|${isLab ? 'lab' : 'lec'}';
  }

  /// Non-numeric GRC grade status override (`INC`, `UD`, `OD`, `FDA`) or null when numeric.
  String? studentGradeOverride(String sectionId, String studentId, {required bool isLab}) {
    final code = _sectionGradeOverrides[sectionId]?[_overrideKey(studentId, isLab: isLab)];
    return (code == null || code.isEmpty) ? null : code;
  }

  void setStudentGradeOverride(
    String sectionId,
    String studentId,
    String? code, {
    required bool isLab,
  }) {
    if (sectionId.isEmpty || studentId.isEmpty || _currentRole == 'student') return;
    final map = Map<String, String>.from(_sectionGradeOverrides[sectionId] ?? const {});
    final key = _overrideKey(studentId, isLab: isLab);
    final prev = map[key] ?? 'NUMERIC';
    final clean = (code ?? '').trim().toUpperCase();
    if (clean.isEmpty || !kSpecialGradeStatuses.contains(clean)) {
      map.remove(key);
    } else {
      map[key] = clean;
    }
    _sectionGradeOverrides[sectionId] = map;
    SupabaseService.instance.saveSectionGradeOverrides(sectionId, map);

    final stud = _students.firstWhere(
      (s) => s.studentId == studentId,
      orElse: () => Student(studentId: studentId, name: studentId),
    );
    addAuditItem(
      'GRADE STATUS OVERRIDE',
      'Set ${isLab ? 'LAB' : 'LEC'} grade status for ${stud.name} to ${clean.isEmpty ? 'Computed Numeric' : clean}.',
      _currentTeacher.name,
      previousValue: prev,
      newValue: clean.isEmpty ? 'NUMERIC' : clean,
      targetStudent: stud.name,
      sourceLabel: '${isLab ? 'LAB' : 'LEC'} Grade Sheet',
    );
    notifyListeners();
  }

  /// Counts unexcused absences for [studentId] on the active section's LEC or LAB register.
  int studentAbsenceCount(String studentId, {String? sectionId, bool isLab = false}) {
    final secId = sectionId ?? _activeSectionId;
    final hasLab = activeCourse.schedule.contains('LAB:');
    final sessions = _attendanceSessions
        .where((s) => s.sectionId == secId && (!hasLab || s.isLab == isLab))
        .toList();
    var absences = 0;
    for (final session in sessions) {
      final status = session.records[studentId];
      if (status == AttendanceStatus.absent) absences++;
    }
    return absences;
  }

  /// GRC absence-threshold alert: triggers once a student reaches 3+ unexcused absences
  /// (or >20% of held sessions when at least 3 meetings have been logged).
  bool hasAbsenceWarning(String studentId, {String? sectionId, bool isLab = false}) {
    final secId = sectionId ?? _activeSectionId;
    final hasLab = activeCourse.schedule.contains('LAB:');
    final sessions = _attendanceSessions
        .where((s) => s.sectionId == secId && (!hasLab || s.isLab == isLab))
        .toList();
    if (sessions.isEmpty) return false;
    final absences = studentAbsenceCount(studentId, sectionId: secId, isLab: isLab);
    return absences >= 3 || (sessions.length >= 3 && (absences / sessions.length) > 0.20);
  }

  GradeSheetApproval sheetApprovalFor(
    String sectionId,
    GradingPeriod period, {
    required bool isLab,
  }) {
    return _sectionSheetApprovals[sectionId]?[_approvalKey(period, isLab: isLab)] ??
        const GradeSheetApproval();
  }

  /// True when the active grade sheet is submitted/approved and cannot be edited by faculty.
  bool isSheetLocked(String sectionId, GradingPeriod period, {required bool isLab}) =>
      sheetApprovalFor(sectionId, period, isLab: isLab).isLocked;

  /// Resolves the Program Head's full name for official Report of Grades signatures.
  String departmentHeadNameFor({String? sectionId, bool isLab = false}) {
    if (sectionId != null && sectionId.isNotEmpty) {
      final fin = sheetApprovalFor(sectionId, GradingPeriod.finalPeriod, isLab: isLab);
      if (fin.approvedBy.trim().isNotEmpty) return fin.approvedBy.trim();
      final mid = sheetApprovalFor(sectionId, GradingPeriod.midterm, isLab: isLab);
      if (mid.approvedBy.trim().isNotEmpty) return mid.approvedBy.trim();
    }
    final ph = _teachers.where((t) => t.role == 'program_head' && t.name.trim().isNotEmpty);
    if (ph.isNotEmpty) return ph.first.name.trim();
    final sa = _teachers.where((t) => t.role == 'super_admin' && t.name.trim().isNotEmpty);
    if (sa.isNotEmpty) return sa.first.name.trim();
    return '';
  }

  void _saveApproval(
    String sectionId,
    GradingPeriod period,
    bool isLab,
    GradeSheetApproval next,
  ) {
    final map = Map<String, GradeSheetApproval>.from(
        _sectionSheetApprovals[sectionId] ?? const {});
    map[_approvalKey(period, isLab: isLab)] = next;
    _sectionSheetApprovals[sectionId] = map;
    SupabaseService.instance.saveSectionSheetApprovals(sectionId, map);
  }

  void submitGradeSheet(String sectionId, GradingPeriod period, {required bool isLab}) {
    if (sectionId.isEmpty || _currentRole == 'student') return;
    final current = sheetApprovalFor(sectionId, period, isLab: isLab);
    final next = GradeSheetApproval(
      status: 'submitted',
      submittedBy: _currentTeacher.name,
      submittedAt: DateTime.now().toIso8601String(),
      approvedBy: current.approvedBy,
      approvedAt: current.approvedAt,
    );
    _saveApproval(sectionId, period, isLab, next);
    addAuditItem(
      'GRADE SHEET SUBMITTED',
      'Submitted ${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} grade sheet for Program Head review.',
      _currentTeacher.name,
      previousValue: current.status,
      newValue: 'submitted',
      sourceId: sectionId,
      sourceLabel: '${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} Sheet',
    );
    notifyListeners();
  }

  void requestReopenGradeSheet(
    String sectionId,
    GradingPeriod period, {
    required bool isLab,
    String note = '',
  }) {
    if (sectionId.isEmpty || _currentRole == 'student') return;
    final current = sheetApprovalFor(sectionId, period, isLab: isLab);
    final next = GradeSheetApproval(
      status: 'reopen_requested',
      submittedBy: current.submittedBy.isNotEmpty ? current.submittedBy : _currentTeacher.name,
      submittedAt: current.submittedAt,
      approvedBy: current.approvedBy,
      approvedAt: current.approvedAt,
      note: note.trim(),
    );
    _saveApproval(sectionId, period, isLab, next);
    addAuditItem(
      'GRADE SHEET REOPEN REQUEST',
      'Requested reopen of ${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} sheet${note.trim().isEmpty ? '' : ': ${note.trim()}'}.',
      _currentTeacher.name,
      previousValue: current.status,
      newValue: 'reopen_requested',
      sourceId: sectionId,
      sourceLabel: '${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} Sheet',
    );
    notifyListeners();
  }

  void approveGradeSheet(String sectionId, GradingPeriod period, {required bool isLab}) {
    if (!isProgramHead && !isSuperAdmin) return;
    final current = sheetApprovalFor(sectionId, period, isLab: isLab);
    final next = GradeSheetApproval(
      status: 'approved',
      submittedBy: current.submittedBy.isNotEmpty ? current.submittedBy : _currentTeacher.name,
      submittedAt: current.submittedAt.isNotEmpty
          ? current.submittedAt
          : DateTime.now().toIso8601String(),
      approvedBy: _currentTeacher.name,
      approvedAt: DateTime.now().toIso8601String(),
    );
    _saveApproval(sectionId, period, isLab, next);
    addAuditItem(
      'GRADE SHEET APPROVED',
      'Approved and locked ${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} grade sheet.',
      _currentTeacher.name,
      previousValue: current.status,
      newValue: 'approved',
      sourceId: sectionId,
      sourceLabel: '${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} Sheet',
    );
    notifyListeners();
  }

  void reopenGradeSheet(
    String sectionId,
    GradingPeriod period, {
    required bool isLab,
    String note = '',
  }) {
    if (!isProgramHead && !isSuperAdmin) return;
    final current = sheetApprovalFor(sectionId, period, isLab: isLab);
    final next = GradeSheetApproval(
      status: 'draft',
      submittedBy: current.submittedBy,
      submittedAt: current.submittedAt,
      note: note.trim(),
    );
    _saveApproval(sectionId, period, isLab, next);
    addAuditItem(
      'GRADE SHEET REOPENED',
      'Reopened ${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} grade sheet for editing.',
      _currentTeacher.name,
      previousValue: current.status,
      newValue: 'draft',
      sourceId: sectionId,
      sourceLabel: '${isLab ? 'LAB' : 'LEC'} ${_periodLabel(period)} Sheet',
    );
    notifyListeners();
  }

  /// True when an attachment or link-only turn-in timestamp was recorded after `activity.date`.
  bool isWorkTurnedInLate(GradeRecord? record, Activity activity) {
    if (record == null || activity.date.trim().isEmpty) return false;
    final dueDt = DateTime.tryParse(
        activity.date.contains('T') ? activity.date : '${activity.date}T23:59:59');
    if (dueDt == null) return false;
    for (final a in record.answers) {
      if (a.questionId != kAttachmentQuestionId && a.questionId != kTurnInMarkerId) continue;
      final subDt = a.submittedAt != null ? DateTime.tryParse(a.submittedAt!) : null;
      if (subDt != null && subDt.toLocal().isAfter(dueDt.toLocal())) return true;
    }
    return false;
  }

  /// Locks or unlocks self-enrollment by Sched ID for [sectionId].
  Future<void> setSectionJoinLocked(String sectionId, bool locked) async {
    if (_currentRole == 'student' || sectionId.isEmpty) return;
    final idx = _sections.indexWhere((s) => s.id == sectionId);
    if (idx == -1) return;
    final updated = _sections[idx].copyWith(joinLocked: locked);
    _sections[idx] = updated;
    await SupabaseService.instance.upsertSection(updated);
    addAuditItem(
      locked ? 'SECTION JOIN LOCKED' : 'SECTION JOIN UNLOCKED',
      '${locked ? 'Locked' : 'Unlocked'} Sched ID self-enrollment for Section ${updated.name}.',
      _currentTeacher.name,
      sourceId: sectionId,
      sourceLabel: updated.name,
    );
    notifyListeners();
  }

  /// Bulk-imports an official GRC class roster from CSV/TSV lines (`Student ID, Last Name, First Name`
  /// or `Student ID <tab> LAST NAME, FIRST NAME`) into [sectionId] before students sign in.
  Future<({int added, int updated, int skipped})> importOfficialRosterText({
    required String sectionId,
    required String rawText,
    bool hasLec = true,
    bool hasLab = true,
  }) async {
    if (_currentRole == 'student' || sectionId.isEmpty) {
      return (added: 0, updated: 0, skipped: 0);
    }
    int added = 0;
    int updated = 0;
    int skipped = 0;

    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    for (final line in lines) {
      final cols = line.contains('\t')
          ? line.split('\t').map((c) => c.trim()).toList()
          : _splitCsvLine(line);
      if (cols.length < 2) {
        skipped++;
        continue;
      }
      // Excel rosters often carry a leading row-number column: `1, 2024-0001, DELA CRUZ, JUAN`
      if (RegExp(r'^\d+$').hasMatch(cols[0].trim()) &&
          cols.length >= 3 &&
          cols[1].contains('-')) {
        cols.removeAt(0);
      }
      final rawId = cols[0].trim();
      final lowerHeader = rawId.toLowerCase();
      if (rawId.isEmpty ||
          lowerHeader == 'no' ||
          lowerHeader == 'no.' ||
          lowerHeader.contains('student id') ||
          lowerHeader == 'id') {
        skipped++;
        continue;
      }

      final studentId = cols[0].trim();
      if (studentId.isEmpty) {
        skipped++;
        continue;
      }

      String lastName = '';
      String firstName = '';
      String middleInitial = '';
      final looksLikeInitial = RegExp(r'^[A-Za-z]\.?$');
      if (cols.length >= 3) {
        lastName = cols[1].trim();
        firstName = cols[2].trim();
        if (cols.length >= 4 && looksLikeInitial.hasMatch(cols[3].trim())) {
          middleInitial = cols[3].trim();
        }
      } else if (cols[1].contains(',')) {
        final parts = cols[1].split(',');
        lastName = parts.first.trim();
        if (parts.length >= 3 && looksLikeInitial.hasMatch(parts[2].trim())) {
          firstName = parts[1].trim();
          middleInitial = parts[2].trim();
        } else {
          firstName = parts.sublist(1).join(',').trim();
        }
      } else {
        final words = cols[1].split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        if (words.length >= 2) {
          lastName = words.last;
          firstName = words.sublist(0, words.length - 1).join(' ');
        } else {
          lastName = cols[1].trim();
        }
      }

      middleInitial = Student.normalizeInitial(middleInitial);
      final formatted = Student.formatRosterName(
        firstName: firstName,
        lastName: lastName,
        middleInitial: middleInitial,
        fallbackName: cols[1],
      );
      if (formatted.isEmpty) {
        skipped++;
        continue;
      }

      final existingIdx =
          _students.indexWhere((s) => s.studentId.toLowerCase() == studentId.toLowerCase());
      if (existingIdx == -1) {
        final stud = Student(
          studentId: studentId,
          name: formatted,
          firstName: firstName,
          lastName: lastName,
          middleInitial: middleInitial,
          email: '',
          sectionId: sectionId,
        );
        _students.add(stud);
        if (SupabaseService.instance.isConfigured) {
          await SupabaseService.instance.upsertStudent(stud);
        }
        added++;
      } else {
        final cur = _students[existingIdx];
        final merged = cur.copyWith(
          name: formatted,
          firstName: firstName.isNotEmpty ? firstName : cur.firstName,
          lastName: lastName.isNotEmpty ? lastName : cur.lastName,
          middleInitial: middleInitial.isNotEmpty ? middleInitial : cur.middleInitial,
          sectionId: cur.sectionId.isNotEmpty ? cur.sectionId : sectionId,
        );
        _students[existingIdx] = merged;
        if (SupabaseService.instance.isConfigured) {
          await SupabaseService.instance.upsertStudent(merged);
        }
        updated++;
      }

      _studentSectionIds.putIfAbsent(studentId, () => {}).add(sectionId);
      final prevMode = _enrollmentFlags[_enrollKey(studentId, sectionId)];
      final nextLec = prevMode != null ? (prevMode.hasLec || hasLec) : hasLec;
      final nextLab = prevMode != null ? (prevMode.hasLab || hasLab) : hasLab;
      _enrollmentFlags[_enrollKey(studentId, sectionId)] = (hasLec: nextLec, hasLab: nextLab);
      await SupabaseService.instance.upsertEnrollment(
        studentId,
        sectionId,
        hasLec: nextLec,
        hasLab: nextLab,
      );
    }

    if (added > 0 || updated > 0) {
      addAuditItem(
        'ROSTER IMPORTED',
        'Imported official roster into section ($added new, $updated updated, $skipped skipped).',
        _currentTeacher.name,
        sourceId: sectionId,
      );
      notifyListeners();
    }
    return (added: added, updated: updated, skipped: skipped);
  }

  static List<String> _splitCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString().trim());
    return out;
  }

  /// Clears a mistakenly claimed Google email on [studentId] so the rightful owner can sign in and claim it.
  Future<void> resetStudentEmailBinding(String studentId) async {
    if (_currentRole == 'student' || studentId.isEmpty) return;
    final idx = _students.indexWhere((s) => s.studentId == studentId);
    if (idx == -1) return;
    final prev = _students[idx];
    final cleared = prev.copyWith(email: '');
    _students[idx] = cleared;
    if (SupabaseService.instance.isConfigured) {
      await SupabaseService.instance.upsertStudent(cleared);
    }
    addAuditItem(
      'STUDENT EMAIL RESET',
      'Unlinked Google email "${prev.email}" from Student ID $studentId (${prev.name}).',
      _currentTeacher.name,
      previousValue: prev.email,
      newValue: 'unlinked',
      targetStudent: prev.name,
    );
    notifyListeners();
  }

  /// Cross-subject "To-Do & Missing Work" list across every section [studentId] is enrolled in.
  List<({Activity activity, String subjectTag, String sectionId, bool isMissing})>
      studentTodoItems(String studentId) {
    if (studentId.isEmpty) return const [];
    final enrolled = enrolledSectionIdsFor(studentId);
    if (enrolled.isEmpty && _activeSectionId.isNotEmpty) {
      enrolled.add(_activeSectionId);
    }
    final now = DateTime.now();
    final items = <({Activity activity, String subjectTag, String sectionId, bool isMissing})>[];

    for (final act in _activities) {
      if (!act.isLive || act.id.startsWith('att_') || !enrolled.contains(act.sectionId)) continue;
      final mode = enrollmentMode(studentId, act.sectionId);
      final secMatch = _sections.where((s) => s.id == act.sectionId);
      final courseMatch = secMatch.isEmpty
          ? const <Course>[]
          : _courses.where((c) => c.id == secMatch.first.courseId);
      final hasLab = courseMatch.isNotEmpty && courseMatch.first.schedule.contains('LAB:');
      if (hasLab && act.isLabActivity && !mode.hasLab) continue;
      if (hasLab && !act.isLabActivity && !mode.hasLec) continue;

      final isQuiz = act.questions.isNotEmpty;
      if (!isQuiz && !act.allowOnlineSubmission) continue;

      final recIdx =
          _scores.indexWhere((s) => s.studentId == studentId && s.activityId == act.id);
      final rec = recIdx == -1 ? null : _scores[recIdx];
      final hasDone = rec != null &&
          (rec.rawScore > 0 ||
              rec.answers.any((a) =>
                  a.questionId == kAttachmentQuestionId ||
                  a.questionId == kTurnInMarkerId ||
                  (a.questionId != kCommentQuestionId && a.answerText.isNotEmpty)));
      if (hasDone) continue;

      final untilDt = act.until != null ? DateTime.tryParse(act.until!) : null;
      if (untilDt != null && now.isAfter(untilDt)) continue; // Hard-closed already

      final dueDt = act.date.isNotEmpty
          ? DateTime.tryParse(act.date.contains('T') ? act.date : '${act.date}T23:59:59')
          : null;
      final isMissing = dueDt != null && now.isAfter(dueDt);

      items.add((
        activity: act,
        subjectTag: _subjectTagForSection(act.sectionId),
        sectionId: act.sectionId,
        isMissing: isMissing,
      ));
    }

    items.sort((a, b) {
      if (a.isMissing != b.isMissing) return a.isMissing ? -1 : 1;
      return a.activity.date.compareTo(b.activity.date);
    });
    return items;
  }
}
