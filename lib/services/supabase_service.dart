import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/gradebook_models.dart';
import '../models/syllabus_model.dart';

class SupabaseService {
  static final SupabaseService instance = SupabaseService._internal();

  SupabaseService._internal();

  bool _initialized = false;
  bool get isConfigured => _initialized;

  /// Initializes Supabase client from compile-time environment variables.
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      const url = String.fromEnvironment('SUPABASE_URL');
      const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

      if (url.isNotEmpty && anonKey.isNotEmpty) {
        await Supabase.initialize(
          url: url,
          anonKey: anonKey,
          authOptions: const FlutterAuthClientOptions(
            authFlowType: AuthFlowType.implicit,
          ),
        );
        _initialized = true;
        debugPrint('Supabase successfully initialized: $url (Implicit Flow)');
      } else {
        debugPrint('Supabase not configured. Running in local mock mode.');
      }
    } catch (e) {
      debugPrint('Error initializing Supabase: $e. Running in local mock fallback.');
      _initialized = false;
    }
  }

  SupabaseClient get _client {
    if (!_initialized) {
      throw StateError('Supabase is not initialized. Check configuration.');
    }
    return Supabase.instance.client;
  }

  User? get currentUser {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Session? get currentSession {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client.auth.currentSession;
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Error signing out of Supabase: $e');
    }
  }

  // --- READ METHODS ---

  Future<List<Teacher>> getTeachers() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('teachers').select();
      return (res as List).map((json) => Teacher.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Error fetching teachers: $e');
      return [];
    }
  }

  Future<List<Course>> getCourses() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('courses').select();
      return (res as List).map((json) {
        // Build with empty relational items for now, AppStateController will populate them
        return Course(
          id: json['id'] as String,
          subject: json['subject'] as String,
          section: json['section'] as String,
          semester: json['semester'] as String,
          schoolYear: json['school_year'] as String,
          schedule: json['schedule'] as String,
          meetingLink: (json['meeting_link'] ?? '') as String,
          inviteCode: json['invite_code'] as String,
          enrolledStudentIds: List<String>.from(json['enrolled_student_ids'] as List? ?? []),
          modules: [],
          lessons: [],
          attendanceSessions: [],
          activities: [],
          gradeTemplate: const GradeTemplate(id: 'default', name: 'Standard Weighting', categories: [], rules: []),
          isArchived: json['is_archived'] as bool? ?? false,
          showGradesToStudents: json['show_grades_to_students'] as bool? ?? true,
          versionLabel: (json['version_label'] ?? 'v1') as String,
          sourceCourseId: (json['source_course_id'] ?? '') as String,
        );
      }).toList();
    } catch (e) {
      debugPrint('Error fetching courses: $e');
      return [];
    }
  }

  Future<List<Section>> getSections() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('sections').select();
      return (res as List).map((json) => Section.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Error fetching sections: $e');
      return [];
    }
  }

  Future<List<({String studentId, String sectionId, bool hasLec, bool hasLab})>> getEnrollments({
    String? studentId,
    String? sectionId,
  }) async {
    if (!_initialized) return [];
    try {
      var query = _client.from('student_enrollments').select('student_id, section_id, has_lec, has_lab');
      if (studentId != null && studentId.isNotEmpty) {
        query = query.eq('student_id', studentId);
      } else if (sectionId != null && sectionId.isNotEmpty) {
        query = query.eq('section_id', sectionId);
      }
      final res = await query as List;
      return res
          .map((row) => (
                studentId: row['student_id'] as String,
                sectionId: row['section_id'] as String,
                hasLec: (row['has_lec'] as bool?) ?? true,
                hasLab: (row['has_lab'] as bool?) ?? true,
              ))
          .toList();
    } catch (e) {
      debugPrint('Error fetching student enrollments: $e');
      return [];
    }
  }

  Future<bool> upsertEnrollment(
    String studentId,
    String sectionId, {
    bool hasLec = true,
    bool hasLab = true,
  }) async {
    if (!_initialized || studentId.isEmpty || sectionId.isEmpty) return true;
    try {
      await _client.from('student_enrollments').upsert(
        {
          'student_id': studentId,
          'section_id': sectionId,
          'has_lec': hasLec,
          'has_lab': hasLab,
        },
        onConflict: 'student_id,section_id',
      );
      return true;
    } catch (e) {
      debugPrint('Error upserting student enrollment: $e');
      return false;
    }
  }

  Future<bool> deleteEnrollment(String studentId, String sectionId) async {
    if (!_initialized || studentId.isEmpty || sectionId.isEmpty) return true;
    try {
      await _client
          .from('student_enrollments')
          .delete()
          .eq('student_id', studentId)
          .eq('section_id', sectionId);
      return true;
    } catch (e) {
      debugPrint('Error deleting student enrollment: $e');
      return false;
    }
  }

  Future<List<Student>> getStudents({String? sectionId}) async {
    if (!_initialized) return [];
    try {
      List<dynamic> res;
      if (sectionId != null && sectionId.isNotEmpty) {
        // Include both primary-section students and multi-subject enrollments for this section.
        final enrollments = await getEnrollments(sectionId: sectionId);
        final enrolledIds = enrollments.map((e) => e.studentId).toSet().toList();
        final primaryRes = await _client.from('students').select().eq('section_id', sectionId) as List;
        final byId = <String, dynamic>{
          for (final row in primaryRes) row['student_id'] as String: row,
        };
        final missingIds = enrolledIds.where((id) => !byId.containsKey(id)).toList();
        if (missingIds.isNotEmpty) {
          final extraRes =
              await _client.from('students').select().inFilter('student_id', missingIds) as List;
          for (final row in extraRes) {
            byId[row['student_id'] as String] = row;
          }
        }
        res = byId.values.toList();
      } else {
        res = await _client.from('students').select() as List;
      }
      return res
          .map((json) => Student.fromJson(Map<String, dynamic>.from(json as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error fetching students: $e');
      return [];
    }
  }

  Future<Teacher?> getTeacherByEmail(String email) async {
    if (!_initialized) return null;
    try {
      final res = await _client
          .from('teachers')
          .select()
          .ilike('email', email.trim())
          .maybeSingle();
      if (res == null) return null;
      return Teacher.fromJson(res);
    } catch (e) {
      debugPrint('Error fetching teacher by email: $e');
      return null;
    }
  }

  Future<Student?> getStudentByEmail(String email) async {
    if (!_initialized) return null;
    try {
      final res = await _client
          .from('students')
          .select()
          .ilike('email', email.trim())
          .maybeSingle();
      if (res == null) return null;
      return Student.fromJson(Map<String, dynamic>.from(res));
    } catch (e) {
      debugPrint('Error fetching student by email: $e');
      return null;
    }
  }

  Future<List<GradingCategory>> getGradingCategories() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('grading_categories').select();
      return (res as List).map((json) => GradingCategory(
        name: json['name'] as String,
        weight: (json['weight'] as num).toDouble(),
        period: GradingPeriod.values.byName(json['period'] as String),
      )).toList();
    } catch (e) {
      debugPrint('Error fetching grading categories: $e');
      return [];
    }
  }

  Future<List<Activity>> getActivities({
    String? sectionId,
    bool forStudent = false,
  }) async {
    if (!_initialized) return [];
    try {
      if (forStudent) {
        try {
          final rpcRes = await _client.rpc('get_student_activities', params: {
            'p_section_id': sectionId ?? '',
          });
          return (rpcRes as List)
              .map((json) => _sanitizeActivityForStudent(
                  Activity.fromJson(Map<String, dynamic>.from(json as Map))))
              .toList();
        } catch (rpcErr) {
          debugPrint('get_student_activities RPC fallback: $rpcErr');
        }
      }
      final query = _client.from('activities').select();
      final res = (sectionId != null && sectionId.isNotEmpty)
          ? await query.eq('section_id', sectionId)
          : await query;
      final parsed = (res as List).map((json) => Activity.fromJson(json));
      return (forStudent
              ? parsed.where((a) => a.isLive).map(_sanitizeActivityForStudent)
              : parsed)
          .toList();
    } catch (e) {
      debugPrint('Error fetching activities: $e');
      return [];
    }
  }

  static Activity _sanitizeActivityForStudent(Activity act) {
    if (act.isPastUntil || act.questions.isEmpty) return act;
    return act.copyWith(
      questions: act.questions
          .map((q) => q.copyWith(correctAnswer: '', explanation: ''))
          .toList(),
    );
  }

  Future<List<GradeRecord>> getGradeRecords({
    String? studentId,
    List<String>? activityIds,
  }) async {
    if (!_initialized) return [];
    if (activityIds != null && activityIds.isEmpty) return [];
    try {
      // Paginate in 1,000-row pages so PostgREST's default cap never truncates grades.
      const pageSize = 1000;
      final List<dynamic> allRows = [];
      for (var offset = 0;; offset += pageSize) {
        var query = _client.from('grade_records').select();
        if (studentId != null && studentId.isNotEmpty) {
          query = query.eq('student_id', studentId);
        } else if (activityIds != null) {
          query = query.inFilter('activity_id', activityIds);
        }
        final page = await query.range(offset, offset + pageSize - 1) as List;
        allRows.addAll(page);
        if (page.length < pageSize) break;
      }
      return allRows.map((json) => GradeRecord(
        studentId: json['student_id'] as String,
        activityId: json['activity_id'] as String,
        rawScore: (json['raw_score'] as num).toDouble(),
        remarks: json['remarks'] as String? ?? '',
        answers: (json['answers'] as List? ?? [])
            .map((a) => QuizSubmissionAnswer.fromJson(a as Map<String, dynamic>))
            .toList(),
      )).toList();
    } catch (e) {
      debugPrint('Error fetching grade records: $e');
      return [];
    }
  }

  Future<List<AttendanceSession>> getAttendanceSessions({
    String? sectionId,
    String? studentId,
  }) async {
    if (!_initialized) return [];
    try {
      final sessionsQuery = _client.from('attendance_sessions').select();
      final sessionsRes = (sectionId != null && sectionId.isNotEmpty)
          ? await sessionsQuery.eq('section_id', sectionId) as List
          : await sessionsQuery as List;

      if (sessionsRes.isEmpty) return [];

      final sessionIds = sessionsRes.map((s) => s['id'] as String).toList();
      var recordsQuery = _client.from('attendance_records').select().inFilter('session_id', sessionIds);
      if (studentId != null && studentId.isNotEmpty) {
        recordsQuery = recordsQuery.eq('student_id', studentId);
      }
      final recordsRes = await recordsQuery as List;

      final Map<String, Map<String, AttendanceStatus>> recordsBySession = {};
      for (final rJson in recordsRes) {
        final sid = rJson['session_id'] as String;
        final studId = rJson['student_id'] as String;
        final statusStr = rJson['status'] as String;
        recordsBySession.putIfAbsent(sid, () => {})[studId] =
            AttendanceStatus.values.byName(statusStr);
      }

      return sessionsRes.map((sJson) {
        final sessionId = sJson['id'] as String;
        return AttendanceSession(
          id: sessionId,
          date: sJson['date'] as String,
          title: sJson['title'] as String,
          sectionId: sJson['section_id'] as String? ?? '',
          period: GradingPeriod.values.byName((sJson['period'] ?? 'midterm') as String),
          isLab: (sJson['is_lab'] as bool?) ?? false,
          records: recordsBySession[sessionId] ?? {},
        );
      }).toList();
    } catch (e) {
      debugPrint('Error fetching attendance sessions: $e');
      return [];
    }
  }

  Future<List<AuditLogEntry>> getAuditLogs({int limit = 200}) async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('audit_logs').select().order('id', ascending: false).limit(limit);
      return (res as List).map((json) => AuditLogEntry(
        timestamp: json['timestamp'] as String,
        category: json['category'] as String,
        description: json['description'] as String,
        actor: json['actor'] as String,
        status: json['status'] as String,
        previousValue: json['previous_value'] as String? ?? '',
        newValue: json['new_value'] as String? ?? '',
        sourceId: json['source_id'] as String? ?? '',
        sourceLabel: json['source_label'] as String? ?? '',
        targetStudent: json['target_student'] as String? ?? '',
      )).toList();
    } catch (e) {
      debugPrint('Error fetching audit logs: $e');
      return [];
    }
  }

  // --- WRITE METHODS ---

  Future<void> upsertTeacher(Teacher teacher) async {
    if (!_initialized) return;
    try {
      await _client.from('teachers').upsert({
        'id': teacher.id,
        'name': teacher.name,
        'email': teacher.email,
        'avatar_url': teacher.avatarUrl,
        'course_ids': teacher.courseIds,
        'role': teacher.role,
      });
    } catch (e) {
      debugPrint('Error upserting teacher: $e');
    }
  }

  Future<void> deleteTeacher(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('teachers').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting teacher: $e');
    }
  }

  Future<void> deleteStudent(String studentId) async {
    if (!_initialized) return;
    try {
      await _client.from('students').delete().eq('student_id', studentId);
    } catch (e) {
      debugPrint('Error deleting student: $e');
    }
  }

  Future<void> upsertCourse(Course course) async {
    if (!_initialized) return;
    try {
      await _client.from('courses').upsert({
        'id': course.id,
        'subject': course.subject,
        'section': course.section,
        'semester': course.semester,
        'school_year': course.schoolYear,
        'schedule': course.schedule,
        'meeting_link': course.meetingLink,
        'invite_code': course.inviteCode,
        'enrolled_student_ids': course.enrolledStudentIds,
        'is_archived': course.isArchived,
        'show_grades_to_students': course.showGradesToStudents,
        'version_label': course.versionLabel,
        'source_course_id': course.sourceCourseId,
      });
    } catch (e) {
      debugPrint('Error upserting course: $e');
    }
  }

  Future<void> deleteCourse(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('courses').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting course from Supabase: $e');
    }
  }

  Future<void> deleteActivity(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('grade_records').delete().eq('activity_id', id);
      await _client.from('activities').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting activity from Supabase: $e');
    }
  }

  Future<void> upsertSection(Section section) async {
    if (!_initialized) return;
    final payload = <String, dynamic>{
      'id': section.id,
      'name': section.name,
      'course_id': section.courseId,
      'invite_code': section.inviteCode,
      'lab_invite_code': section.labInviteCode,
      'join_locked': section.joinLocked,
    };
    try {
      await _client.from('sections').upsert(payload);
    } catch (e) {
      if (e.toString().contains('join_locked')) {
        payload.remove('join_locked');
        try {
          await _client.from('sections').upsert(payload);
          return;
        } catch (_) {}
      }
      debugPrint('Error upserting section: $e');
    }
  }

  Future<void> deleteSection(String sectionId) async {
    if (!_initialized || sectionId.isEmpty) return;
    try {
      await _client.from('sections').delete().eq('id', sectionId);
    } catch (e) {
      debugPrint('Error deleting section from Supabase: $e');
    }
  }

  Future<void> upsertStudent(Student student) async {
    if (!_initialized) throw StateError('Supabase is not initialized');
    final payload = <String, dynamic>{
      'student_id': student.studentId,
      'name': student.name,
      'email': student.email,
      'invite_code_used': student.inviteCodeUsed,
      'section_id': student.sectionId.isEmpty ? null : student.sectionId,
      'first_name': student.firstName,
      'last_name': student.lastName,
      'middle_initial': student.middleInitial,
    };
    try {
      await _client.from('students').upsert(payload);
    } catch (e) {
      // shortcut: rows save without middle_initial until migration 023 is applied; drop this fallback once it is.
      if (e.toString().contains('middle_initial')) {
        payload.remove('middle_initial');
        try {
          await _client.from('students').upsert(payload);
          return;
        } catch (retryErr) {
          debugPrint('Error upserting student fallback: $retryErr');
          rethrow;
        }
      }
      debugPrint('Error upserting student: $e');
      rethrow;
    }
  }

  /// Claims a pre-imported or brand-new Student ID for the signed-in Google email.
  /// Throws a human-readable error if another Google account already claimed [studentId].
  Future<Student> claimStudentProfile({
    required String studentId,
    required String firstName,
    required String lastName,
    required String formattedName,
    String sectionId = '',
  }) async {
    if (!_initialized) throw StateError('Supabase is not initialized');
    final res = await _client.rpc('claim_student_profile', params: {
      'p_student_id': studentId,
      'p_first_name': firstName,
      'p_last_name': lastName,
      'p_formatted_name': formattedName,
      'p_section_id': sectionId,
    });
    return Student.fromJson(Map<String, dynamic>.from(res as Map));
  }

  /// Server-side objective quiz grading RPC (prevents client-side score tampering).
  Future<GradeRecord?> submitStudentQuizRpc({
    required String activityId,
    required Map<String, String> responses,
  }) async {
    if (!_initialized) return null;
    final res = await _client.rpc('submit_student_quiz', params: {
      'p_activity_id': activityId,
      'p_responses': responses,
    });
    return GradeRecord.fromJson(Map<String, dynamic>.from(res as Map));
  }

  /// Server-validated student file/link turn-in or unsubmit RPC.
  Future<void> submitStudentWorkRpc({
    required String activityId,
    List<String> attachments = const [],
    bool unsubmit = false,
  }) async {
    if (!_initialized) return;
    await _client.rpc('submit_student_work', params: {
      'p_activity_id': activityId,
      'p_attachments': attachments,
      'p_unsubmit': unsubmit,
    });
  }

  /// Server-validated two-way private submission comment RPC.
  Future<void> appendSubmissionCommentRpc({
    required String studentId,
    required String activityId,
    required String body,
    required String authorRole,
    required String authorName,
  }) async {
    if (!_initialized) return;
    await _client.rpc('append_submission_comment', params: {
      'p_student_id': studentId,
      'p_activity_id': activityId,
      'p_body': body,
      'p_author_role': authorRole,
      'p_author_name': authorName,
    });
  }

  /// Atomically increments a student's cumulative login duration and optionally stamps `last_login_at`.
  Future<void> recordStudentSession(
    String studentId, {
    int deltaSeconds = 0,
    bool markLogin = false,
  }) async {
    if (!_initialized || studentId.isEmpty) return;
    try {
      await _client.rpc('record_student_session_seconds', params: {
        'p_student_id': studentId,
        'p_delta_seconds': deltaSeconds,
        'p_update_last_login': markLogin,
      });
    } catch (e) {
      debugPrint('Error recording student session: $e');
    }
  }

  Future<void> upsertActivity(Activity activity) async {
    if (!_initialized) return;
    final actJson = activity.toJson();
    final payload = <String, dynamic>{
      'id': activity.id,
      'title': activity.title,
      'category_name': activity.categoryName,
      'hps': activity.hps,
      'date': activity.date,
      'period': activity.period.name,
      'section_id': activity.sectionId,
      'is_linked_to_gradebook': activity.isLinkedToGradebook,
      'instructions': activity.instructions,
      'allow_online_submission': activity.allowOnlineSubmission,
      'link_only_submission': activity.linkOnlySubmission,
      'links_only_submission': activity.linksOnlySubmission,
      'is_published': activity.isPublished,
      'activity_type': activity.activityType,
      'questions': actJson['questions'],
    };
    try {
      await _client.from('activities').upsert(payload);
    } catch (e) {
      // shortcut: posts still save without the links-only flag until migration 015 is applied; remove once it is.
      if (e.toString().contains('links_only_submission')) {
        payload.remove('links_only_submission');
        try {
          await _client.from('activities').upsert(payload);
          return;
        } catch (retryErr) {
          debugPrint('Error upserting activity fallback: $retryErr');
          return;
        }
      }
      debugPrint('Error upserting activity: $e');
    }
  }

  Future<void> upsertGradeRecord(GradeRecord record) async {
    await upsertGradeRecords([record]);
  }

  Future<void> upsertGradeRecords(List<GradeRecord> records) async {
    if (!_initialized || records.isEmpty) return;
    try {
      final payload = records
          .map((record) => {
                'student_id': record.studentId,
                'activity_id': record.activityId,
                'raw_score': record.rawScore,
                'remarks': record.remarks,
                'answers': record.answers.map((a) => a.toJson()).toList(),
              })
          .toList();
      await _client.from('grade_records').upsert(payload);
    } catch (e) {
      debugPrint('Error upserting grade records: $e');
    }
  }

  Future<void> deleteGradeRecord(String studentId, String activityId) async {
    if (!_initialized) return;
    try {
      await _client.from('grade_records').delete().match({
        'student_id': studentId,
        'activity_id': activityId,
      });
    } catch (e) {
      debugPrint('Error deleting grade record: $e');
    }
  }

  Future<void> upsertAttendanceSession(AttendanceSession session) async {
    if (!_initialized) return;
    try {
      // 1. Upsert attendance session metadata
      final sessionPayload = <String, dynamic>{
        'id': session.id,
        'date': session.date,
        'title': session.title,
        'section_id': session.sectionId,
        'period': session.period.name,
        'is_lab': session.isLab,
      };
      try {
        await _client.from('attendance_sessions').upsert(sessionPayload);
      } catch (e) {
        if (e.toString().contains('is_lab')) {
          sessionPayload.remove('is_lab');
          await _client.from('attendance_sessions').upsert(sessionPayload);
        } else {
          rethrow;
        }
      }

      // 2. Upsert each attendance status record
      final List<Map<String, dynamic>> records = [];
      session.records.forEach((studentId, status) {
        records.add({
          'session_id': session.id,
          'student_id': studentId,
          'status': status.name,
        });
      });

      if (records.isNotEmpty) {
        await _client.from('attendance_records').upsert(records);
      }
    } catch (e) {
      debugPrint('Error upserting attendance session: $e');
    }
  }

  Future<void> deleteAttendanceSession(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('attendance_records').delete().eq('session_id', id);
      await _client.from('attendance_sessions').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting attendance session: $e');
    }
  }

  Future<void> upsertGradingCategory(GradingCategory category) async {
    if (!_initialized) return;
    try {
      // Since category doesn't have an ID, we update by unique name and period matching
      final existing = await _client
          .from('grading_categories')
          .select('id')
          .eq('name', category.name)
          .eq('period', category.period.name)
          .maybeSingle();

      final payload = {
        'name': category.name,
        'weight': category.weight,
        'period': category.period.name,
      };

      if (existing != null) {
        await _client.from('grading_categories').update(payload).eq('id', existing['id']);
      } else {
        await _client.from('grading_categories').insert(payload);
      }
    } catch (e) {
      debugPrint('Error upserting grading category: $e');
    }
  }

  Future<void> addAuditLog(AuditLogEntry entry) async {
    if (!_initialized) return;
    try {
      await _client.from('audit_logs').insert({
        'timestamp': entry.timestamp,
        'category': entry.category,
        'description': entry.description,
        'actor': entry.actor,
        'status': entry.status,
        'previous_value': entry.previousValue,
        'new_value': entry.newValue,
        'source_id': entry.sourceId,
        'source_label': entry.sourceLabel,
        'target_student': entry.targetStudent,
      });
    } catch (e) {
      debugPrint('Error adding audit log: $e');
    }
  }

  // --- GRADING CATEGORY / TRANSMUTATION TABLE METHODS ---

  Future<void> deleteGradingCategory(String name, GradingPeriod period) async {
    if (!_initialized) return;
    try {
      await _client
          .from('grading_categories')
          .delete()
          .eq('name', name)
          .eq('period', period.name);
    } catch (e) {
      debugPrint('Error deleting grading category: $e');
    }
  }

  /// Institution-wide computation settings (transmutation base, midterm share).
  Future<GradingSettings?> getGradingSettings() async {
    if (!_initialized) return null;
    try {
      final res = await _client.from('app_settings').select() as List;
      if (res.isEmpty) return null;
      final map = <String, String>{
        for (final row in res) row['key'] as String: (row['value'] ?? '').toString()
      };
      return GradingSettings(
        transmutationBase:
            double.tryParse(map['transmutation_base'] ?? '') ?? kDefaultGradingSettings.transmutationBase,
        midtermShare:
            double.tryParse(map['midterm_share'] ?? '') ?? kDefaultGradingSettings.midtermShare,
      );
    } catch (e) {
      debugPrint('Error fetching grading settings: $e');
      return null;
    }
  }

  Future<void> saveGradingSettings(GradingSettings s) async {
    if (!_initialized) return;
    try {
      await _client.from('app_settings').upsert([
        {'key': 'transmutation_base', 'value': s.transmutationBase.toString()},
        {'key': 'midterm_share', 'value': s.midtermShare.toString()},
      ]);
    } catch (e) {
      debugPrint('Error saving grading settings: $e');
    }
  }

  /// Separate LAB grade-sheet category weights stored as JSON in app_settings.
  Future<List<GradingCategory>> getLabGradingCategories() async {
    if (!_initialized) return [];
    try {
      final res = await _client
          .from('app_settings')
          .select('value')
          .eq('key', 'lab_grading_categories')
          .maybeSingle();
      if (res == null || (res['value'] ?? '').toString().isEmpty) return [];
      final decoded = jsonDecode(res['value'] as String) as List;
      return decoded
          .map((item) => GradingCategory(
                name: item['name'] as String,
                weight: (item['weight'] as num).toDouble(),
                period: GradingPeriod.values.byName(item['period'] as String),
              ))
          .toList();
    } catch (e) {
      debugPrint('Error fetching lab grading categories: $e');
      return [];
    }
  }

  Future<void> saveLabGradingCategories(List<GradingCategory> categories) async {
    if (!_initialized) return;
    try {
      final encoded = jsonEncode(categories
          .map((c) => {'name': c.name, 'weight': c.weight, 'period': c.period.name})
          .toList());
      await _client.from('app_settings').upsert({
        'key': 'lab_grading_categories',
        'value': encoded,
      });
    } catch (e) {
      debugPrint('Error saving lab grading categories: $e');
    }
  }

  /// Per-subject LEC/LAB template overrides stored as JSON in app_settings.
  Future<Map<String, List<GradingCategory>>> getCourseTemplates() async {
    if (!_initialized) return {};
    try {
      final res = await _client
          .from('app_settings')
          .select('value')
          .eq('key', 'course_templates')
          .maybeSingle();
      if (res == null || (res['value'] ?? '').toString().isEmpty) return {};
      final decoded = jsonDecode(res['value'] as String) as Map<String, dynamic>;
      return decoded.map((key, list) => MapEntry(
            key,
            (list as List)
                .map((item) => GradingCategory(
                      name: item['name'] as String,
                      weight: (item['weight'] as num).toDouble(),
                      period: GradingPeriod.values.byName(item['period'] as String),
                    ))
                .toList(),
          ));
    } catch (e) {
      debugPrint('Error fetching course templates: $e');
      return {};
    }
  }

  Future<void> saveCourseTemplates(Map<String, List<GradingCategory>> templates) async {
    if (!_initialized) return;
    try {
      final encoded = jsonEncode(templates.map((key, list) => MapEntry(
            key,
            list
                .map((c) => {'name': c.name, 'weight': c.weight, 'period': c.period.name})
                .toList(),
          )));
      await _client.from('app_settings').upsert({
        'key': 'course_templates',
        'value': encoded,
      });
    } catch (e) {
      debugPrint('Error saving course templates: $e');
    }
  }

  Future<({String semester, String schoolYear})> getSchoolTerm() async {
    if (!_initialized) return (semester: '1st Semester', schoolYear: '2026-2027');
    try {
      final res = await _client.from('app_settings').select() as List;
      final map = <String, String>{
        for (final row in res) row['key'] as String: (row['value'] ?? '').toString()
      };
      return (
        semester: map['current_semester'] ?? '1st Semester',
        schoolYear: map['current_school_year'] ?? '2026-2027',
      );
    } catch (e) {
      debugPrint('Error fetching school term: $e');
      return (semester: '1st Semester', schoolYear: '2026-2027');
    }
  }

  Future<void> saveSchoolTerm(String semester, String schoolYear) async {
    if (!_initialized) return;
    try {
      await _client.from('app_settings').upsert([
        {'key': 'current_semester', 'value': semester},
        {'key': 'current_school_year', 'value': schoolYear},
      ]);
    } catch (e) {
      debugPrint('Error saving school term: $e');
    }
  }

  Future<List<EquivalentGradeRule>> getEquivalentGradeRules() async {
    if (!_initialized) return [];
    try {
      final res = await _client
          .from('equivalent_grade_rules')
          .select()
          .order('min_percentage', ascending: false);
      return (res as List)
          .map((json) => EquivalentGradeRule(
                minPercentage: (json['min_percentage'] as num).toDouble(),
                maxPercentage: (json['max_percentage'] as num).toDouble(),
                numericGrade: (json['numeric_grade'] as num).toDouble(),
                remarks: json['remarks'] as String? ?? '',
              ))
          .toList();
    } catch (e) {
      debugPrint('Error fetching equivalent grade rules: $e');
      return [];
    }
  }

  /// The transmutation table is edited as a whole, so it is replaced atomically
  /// rather than upserted row by row.
  Future<void> replaceEquivalentGradeRules(List<EquivalentGradeRule> rules) async {
    if (!_initialized) return;
    try {
      await _client.from('equivalent_grade_rules').delete().neq('min_percentage', -1);
      if (rules.isEmpty) return;
      await _client.from('equivalent_grade_rules').insert(rules
          .map((r) => {
                'min_percentage': r.minPercentage,
                'max_percentage': r.maxPercentage,
                'numeric_grade': r.numericGrade,
                'remarks': r.remarks,
              })
          .toList());
    } catch (e) {
      debugPrint('Error saving equivalent grade rules: $e');
    }
  }

  Future<List<Lesson>> getLessons() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('lessons').select();
      return (res as List).map((json) {
        final rawPeriod = (json['period'] ?? 'prelim').toString();
        final period = GradingPeriod.values.firstWhere(
          (p) => p.name == rawPeriod,
          orElse: () => GradingPeriod.prelim,
        );
        return Lesson(
          id: json['id'] as String,
          title: json['title'] as String,
          description: json['description'] as String,
          duration: json['duration'] as String,
          resources: List<String>.from(json['resources'] as List? ?? []),
          isCompleted: json['is_completed'] as bool? ?? false,
          isPublished: json['is_published'] as bool? ?? true,
          period: period,
          sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
          learningObjectives: json['learning_objectives'] as String? ?? '',
          relatedActivityId: json['related_activity_id'] as String? ?? '',
          relatedActivityIds: (json['related_activity_ids'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          sectionId: json['section_id'] as String? ?? '',
          courseId: json['course_id'] as String? ?? '',
        );
      }).toList();
    } catch (e) {
      debugPrint('Error fetching lessons: $e');
      return [];
    }
  }

  Future<bool> upsertLesson(Lesson lesson) async {
    if (!_initialized) return true;
    final payload = <String, dynamic>{
      'id': lesson.id,
      'title': lesson.title,
      'description': lesson.description,
      'duration': lesson.duration,
      'resources': lesson.resources,
      'is_completed': lesson.isCompleted,
      'is_published': lesson.isPublished,
      'period': lesson.period.name,
      'sort_order': lesson.sortOrder,
      'learning_objectives': lesson.learningObjectives,
      'related_activity_id': lesson.linkedActivityIds.isEmpty ? null : lesson.linkedActivityIds.first,
      // shortcut: ids beyond the first live only in this array (no per-activity FK); move to a lesson_activities join table if referential integrity is needed.
      'related_activity_ids': lesson.relatedActivityIds,
      'section_id': lesson.sectionId,
      'course_id': lesson.courseId,
    };
    const optionalColumns = ['related_activity_ids', 'is_published', 'period', 'sort_order'];
    for (var attempt = 0; attempt <= optionalColumns.length; attempt++) {
      try {
        await _client.from('lessons').upsert(payload);
        return true;
      } catch (e) {
        final msg = e.toString();
        final missing = optionalColumns.where((c) => msg.contains(c)).toList();
        if (missing.isEmpty || attempt == optionalColumns.length) {
          debugPrint('Error upserting lesson: $e');
          return false;
        }
        payload.removeWhere((k, _) => missing.contains(k));
      }
    }
    return false;
  }

  Future<void> deleteLesson(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('lessons').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting lesson: $e');
    }
  }

  /// Upload ceiling for attachments, mirrored in the Storage bucket config.
  // shortcut: fixed 10 MB cap; raise here and in the bucket's file size limit together.
  static const int maxAttachmentBytes = 10 * 1024 * 1024;

  Future<String?> uploadLessonAttachment(String fileName, Uint8List fileBytes) async {
    if (!_initialized) return null;
    if (fileBytes.lengthInBytes > maxAttachmentBytes) return null;
    try {
      final path = '${DateTime.now().millisecondsSinceEpoch}_$fileName';
      await _client.storage.from('lesson_attachments').uploadBinary(
        path,
        fileBytes,
      );
      final publicUrl = _client.storage.from('lesson_attachments').getPublicUrl(path);
      return publicUrl;
    } catch (e) {
      debugPrint('Error uploading attachment: $e');
      return null;
    }
  }

  // --- ANNOUNCEMENTS METHODS ---

  Future<List<Announcement>> getAnnouncements() async {
    if (!_initialized) return [];
    try {
      final res = await _client.from('announcements').select();
      return (res as List).map((json) => Announcement.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Error fetching announcements: $e');
      return [];
    }
  }

  Future<void> upsertAnnouncement(Announcement announcement) async {
    if (!_initialized) return;
    try {
      await _client.from('announcements').upsert({
        'id': announcement.id,
        'title': announcement.title,
        'content': announcement.content,
        'created_at': announcement.createdAt,
        'category': announcement.category,
        'section_id': announcement.sectionId,
        'course_id': announcement.courseId,
      });
    } catch (e) {
      debugPrint('Error upserting announcement: $e');
    }
  }

  Future<void> deleteAnnouncement(String id) async {
    if (!_initialized) return;
    try {
      await _client.from('announcements').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting announcement: $e');
    }
  }

  // --- REALTIME LIVE SYNC (TEACHER / PROGRAM HEAD) ---

  RealtimeChannel? _liveChannel;

  bool get isLiveSubscribed => _liveChannel != null;

  void subscribeToLiveUpdates(VoidCallback onChange) {
    if (!_initialized || _liveChannel != null) return;
    final channel = _client.channel('ccs-lms-live');
    const tables = [
      'student_enrollments',
      'students',
      'grade_records',
      'activities',
      'lessons',
      'announcements',
      'attendance_sessions',
      'attendance_records',
      'courses',
      'sections',
      'audit_logs',
    ];
    for (final table in tables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(),
      );
    }
    _liveChannel = channel.subscribe();
  }

  Future<void> unsubscribeFromLiveUpdates() async {
    final ch = _liveChannel;
    _liveChannel = null;
    if (ch != null) {
      try {
        await _client.removeChannel(ch);
      } catch (_) {}
    }
  }

  // --- WEB PUSH ---

  /// Stores this browser's push subscription for the signed-in user.
  Future<bool> savePushSubscription({
    required String endpoint,
    required String p256dh,
    required String auth,
  }) async {
    if (!_initialized) return false;
    final user = currentUser;
    if (user == null) return false;
    try {
      await _client.from('push_subscriptions').upsert({
        'user_id': user.id,
        'email': (user.email ?? '').toLowerCase(),
        'endpoint': endpoint,
        'p256dh': p256dh,
        'auth': auth,
      }, onConflict: 'endpoint');
      return true;
    } catch (e) {
      debugPrint('Error saving push subscription: $e');
      return false;
    }
  }

  /// Fire-and-forget: posting must not block, and a missing Edge Function (or
  /// a student's offline phone) must never fail the insert that triggered it.
  void sendPush({
    required List<String> sectionIds,
    required String title,
    required String body,
  }) {
    if (!_initialized || sectionIds.isEmpty) return;
    _client.functions
        .invoke('send-push', body: {
          'sectionIds': sectionIds,
          'title': title,
          'body': body,
        })
        .then((_) {}, onError: (Object e) => debugPrint('Push send failed: $e'));
  }

  /// Per-section non-numeric GRC grade overrides (`INC`, `UD`, `OD`, `FDA`) stored in `app_settings`
  /// under `grade_overrides:<sectionId>` so different faculty never overwrite each other's sections.
  Future<Map<String, Map<String, String>>> getAllSectionGradeOverrides() async {
    if (!_initialized) return {};
    try {
      final res = await _client
          .from('app_settings')
          .select('key, value')
          .like('key', 'grade_overrides:%') as List;
      final out = <String, Map<String, String>>{};
      for (final row in res) {
        final key = (row['key'] ?? '').toString();
        final secId = key.substring('grade_overrides:'.length);
        final rawVal = (row['value'] ?? '').toString();
        if (secId.isEmpty || rawVal.isEmpty) continue;
        final decoded = jsonDecode(rawVal) as Map<String, dynamic>;
        out[secId] = decoded.map((k, v) => MapEntry(k, v.toString()));
      }
      return out;
    } catch (e) {
      debugPrint('Error fetching section grade overrides: $e');
      return {};
    }
  }

  Future<void> saveSectionGradeOverrides(
    String sectionId,
    Map<String, String> overrides,
  ) async {
    if (!_initialized || sectionId.isEmpty) return;
    try {
      await _client.from('app_settings').upsert({
        'key': 'grade_overrides:$sectionId',
        'value': jsonEncode(overrides),
      });
    } catch (e) {
      debugPrint('Error saving section grade overrides: $e');
    }
  }

  /// Per-section sheet submission & Program Head approval state stored in `app_settings`
  /// under `sheet_submissions:<sectionId>` (keyed internally by `<period>|<lec|lab>`).
  Future<Map<String, Map<String, GradeSheetApproval>>> getAllSectionSheetApprovals() async {
    if (!_initialized) return {};
    try {
      final res = await _client
          .from('app_settings')
          .select('key, value')
          .like('key', 'sheet_submissions:%') as List;
      final out = <String, Map<String, GradeSheetApproval>>{};
      for (final row in res) {
        final key = (row['key'] ?? '').toString();
        final secId = key.substring('sheet_submissions:'.length);
        final rawVal = (row['value'] ?? '').toString();
        if (secId.isEmpty || rawVal.isEmpty) continue;
        final decoded = jsonDecode(rawVal) as Map<String, dynamic>;
        out[secId] = decoded.map((k, v) => MapEntry(
              k,
              GradeSheetApproval.fromJson(Map<String, dynamic>.from(v as Map)),
            ));
      }
      return out;
    } catch (e) {
      debugPrint('Error fetching sheet approvals: $e');
      return {};
    }
  }

  Future<void> saveSectionSheetApprovals(
    String sectionId,
    Map<String, GradeSheetApproval> approvals,
  ) async {
    if (!_initialized || sectionId.isEmpty) return;
    try {
      await _client.from('app_settings').upsert({
        'key': 'sheet_submissions:$sectionId',
        'value': jsonEncode(approvals.map((k, v) => MapEntry(k, v.toJson()))),
      });
    } catch (e) {
      debugPrint('Error saving sheet approvals: $e');
    }
  }

  Future<List<SyllabusVersion>> getSyllabusVersions(String subjectCode) async {
    if (!_initialized || subjectCode.trim().isEmpty) return [];
    try {
      final res = await _client
          .from('course_syllabi')
          .select()
          .eq('subject_code', subjectCode.trim().toUpperCase())
          .order('version_number', ascending: false) as List;
      return res
          .map((row) => SyllabusVersion.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error fetching syllabus versions: $e');
      return [];
    }
  }

  Future<SyllabusVersion?> insertSyllabusVersion({
    required String subjectCode,
    String? courseId,
    required int versionNumber,
    required CourseSyllabus data,
    required String changeNote,
    required String updatedBy,
    required String updatedByRole,
  }) async {
    if (!_initialized) return null;
    try {
      final res = await _client
          .from('course_syllabi')
          .insert({
            'subject_code': subjectCode.trim().toUpperCase(),
            'course_id': (courseId == null || courseId.isEmpty) ? null : courseId,
            'version_number': versionNumber,
            'data': data.toJson(),
            'change_note': changeNote.trim(),
            'updated_by': updatedBy.trim(),
            'updated_by_role': updatedByRole,
          })
          .select()
          .single();
      return SyllabusVersion.fromJson(Map<String, dynamic>.from(res));
    } catch (e) {
      debugPrint('Error inserting syllabus version: $e');
      rethrow;
    }
  }
}
