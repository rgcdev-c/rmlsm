enum GradingPeriod { prelim, midterm, finalPeriod }

enum AttendanceStatus { present, absent, late, excused }

class Student {
  final String studentId;
  final String name;
  final String email;
  final String inviteCodeUsed;
  final String sectionId;
  final String firstName;
  final String lastName;
  final String middleInitial;
  final DateTime? lastLoginAt;
  final int totalLoginSeconds;

  const Student({
    required this.studentId,
    required this.name,
    this.email = '',
    this.inviteCodeUsed = '',
    this.sectionId = '',
    this.firstName = '',
    this.lastName = '',
    this.middleInitial = '',
    this.lastLoginAt,
    this.totalLoginSeconds = 0,
  });

  Student copyWith({
    String? name,
    String? email,
    String? inviteCodeUsed,
    String? sectionId,
    String? firstName,
    String? lastName,
    String? middleInitial,
    DateTime? lastLoginAt,
    int? totalLoginSeconds,
  }) =>
      Student(
        studentId: studentId,
        name: name ?? this.name,
        email: email ?? this.email,
        inviteCodeUsed: inviteCodeUsed ?? this.inviteCodeUsed,
        sectionId: sectionId ?? this.sectionId,
        firstName: firstName ?? this.firstName,
        lastName: lastName ?? this.lastName,
        middleInitial: middleInitial ?? this.middleInitial,
        lastLoginAt: lastLoginAt ?? this.lastLoginAt,
        totalLoginSeconds: totalLoginSeconds ?? this.totalLoginSeconds,
      );

  Map<String, dynamic> toJson() => {
        'studentId': studentId,
        'name': name,
        'email': email,
        'inviteCodeUsed': inviteCodeUsed,
        'sectionId': sectionId,
        'firstName': firstName,
        'lastName': lastName,
        'middleInitial': middleInitial,
        if (lastLoginAt != null) 'lastLoginAt': lastLoginAt!.toIso8601String(),
        'totalLoginSeconds': totalLoginSeconds,
      };

  /// First letter of a middle name/initial in uppercase (no period), or ''.
  static String normalizeInitial(String raw) {
    final m = RegExp(r'[A-Za-z]').firstMatch(raw.trim());
    return m == null ? '' : m.group(0)!.toUpperCase();
  }

  static bool _looksLikeInitial(String s) =>
      RegExp(r'^[A-Za-z]\.?$').hasMatch(s.trim());

  /// Repairs legacy Google/roster names that landed swapped or out of order,
  /// e.g. first `AGUNDIS, RONELLE JANE` + last `A.`, or first `ANZURES,` + last `ACE JAN`.
  static ({String first, String last, String middle}) normalizeNameParts({
    String firstName = '',
    String lastName = '',
    String middleInitial = '',
    String fallbackName = '',
  }) {
    var first = firstName.trim();
    var last = lastName.trim();
    var middle = normalizeInitial(middleInitial);

    if (first.contains(',')) {
      final parts = first.split(',');
      final head = parts.first.trim();
      final tail = parts.sublist(1).join(',').trim();
      if (last.isNotEmpty && _looksLikeInitial(last)) {
        // "LAST, FIRST" in first with the initial parked in last.
        if (head.isNotEmpty && tail.isNotEmpty) {
          middle = normalizeInitial(last);
          last = head;
          first = tail;
        }
      } else if (last.isNotEmpty) {
        // first holds "LAST," while last holds the given name.
        if (head.isNotEmpty) {
          if (middle.isEmpty && tail.isNotEmpty) middle = normalizeInitial(tail);
          final given = last;
          last = head;
          first = given;
        }
      } else {
        last = head;
        first = tail;
      }
    } else if (last.contains(',') && _looksLikeInitial(first)) {
      final parts = last.split(',');
      final head = parts.first.trim();
      final tail = parts.sublist(1).join(',').trim();
      if (head.isNotEmpty && tail.isNotEmpty) {
        middle = normalizeInitial(first);
        last = head;
        first = tail;
      }
    }

    if (first.isEmpty && last.isEmpty) {
      final raw = fallbackName.trim();
      if (raw.toLowerCase().startsWith('joined student ')) {
        first = raw;
      } else if (raw.contains(',')) {
        final parts = raw.split(',').map((p) => p.trim()).toList();
        if (parts.length >= 3 && _looksLikeInitial(parts.first) && parts[1].isNotEmpty) {
          // "A., AGUNDIS, RONELLE JANE"
          if (middle.isEmpty) middle = normalizeInitial(parts.first);
          last = parts[1];
          first = parts.sublist(2).join(', ').trim();
        } else if (parts.length >= 3 && parts.last.isEmpty && parts[1].isNotEmpty) {
          // "ACE JAN, ANZURES,"
          last = parts[1];
          first = parts.first;
        } else if (parts.length >= 2 && parts.first.isNotEmpty) {
          last = parts.first;
          if (parts.length >= 3 && _looksLikeInitial(parts[2]) && middle.isEmpty) {
            // "AGUNDIS, RONELLE JANE, A."
            first = parts[1];
            middle = normalizeInitial(parts[2]);
          } else {
            first = parts.sublist(1).join(',').trim();
          }
        } else {
          first = raw;
        }
      } else {
        final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        if (words.length >= 2) {
          last = words.last;
          first = words.sublist(0, words.length - 1).join(' ');
        } else {
          first = raw;
        }
      }
    }

    // Pull a trailing middle initial out of the first name: "ADRIAN A." -> "ADRIAN" + A.
    if (middle.isEmpty && first.isNotEmpty) {
      final words = first.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.length >= 2 && _looksLikeInitial(words.last)) {
        middle = normalizeInitial(words.removeLast());
        first = words.join(' ');
      }
    }

    return (first: first, last: last, middle: middle);
  }

  static String _formatParts({required String first, required String last, required String middle}) {
    final f = first.trim().toUpperCase();
    final l = last.trim().toUpperCase();
    final mi = normalizeInitial(middle);
    final suffix = mi.isEmpty ? '' : ', $mi.';
    if (l.isNotEmpty && f.isNotEmpty) return '$l, $f$suffix';
    if (l.isNotEmpty) return '$l$suffix';
    if (f.isNotEmpty) return '$f$suffix';
    return mi.isEmpty ? '' : '$mi.';
  }

  /// Formats a student's display/roster name as `LAST NAME, FIRST NAME, M.`
  /// (matching the institutional GRC grade sheet), handling legacy messy rows too.
  static String formatRosterName({
    String firstName = '',
    String lastName = '',
    String middleInitial = '',
    String fallbackName = '',
  }) {
    final p = normalizeNameParts(
      firstName: firstName,
      lastName: lastName,
      middleInitial: middleInitial,
      fallbackName: fallbackName,
    );
    return _formatParts(first: p.first, last: p.last, middle: p.middle);
  }

  /// Alphabetical comparator on `LAST NAME, FIRST NAME`, tie-breaking by `studentId`.
  static int compareAlphabetical(Student a, Student b) {
    final cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (cmp != 0) return cmp;
    return a.studentId.toLowerCase().compareTo(b.studentId.toLowerCase());
  }

  factory Student.fromJson(Map<String, dynamic> json) {
    final rawLastLogin = json['last_login_at'] ?? json['lastLoginAt'];
    final parsedLogin = rawLastLogin is String && rawLastLogin.isNotEmpty
        ? DateTime.tryParse(rawLastLogin)
        : null;
    final rawSeconds = json['total_login_seconds'] ?? json['totalLoginSeconds'];
    final firstName = (json['first_name'] ?? json['firstName'] ?? '') as String;
    final lastName = (json['last_name'] ?? json['lastName'] ?? '') as String;
    final rawMiddle = (json['middle_initial'] ?? json['middleInitial'] ?? '') as String;
    final rawName = (json['name'] ?? '') as String;
    final parts = normalizeNameParts(
      firstName: firstName,
      lastName: lastName,
      middleInitial: rawMiddle,
      fallbackName: rawName,
    );
    return Student(
      studentId: (json['student_id'] ?? json['studentId'] ?? '') as String,
      name: _formatParts(first: parts.first, last: parts.last, middle: parts.middle),
      email: (json['email'] ?? '') as String,
      inviteCodeUsed: (json['invite_code_used'] ?? json['inviteCodeUsed'] ?? '') as String,
      sectionId: (json['section_id'] ?? json['sectionId'] ?? '') as String,
      firstName: parts.first,
      lastName: parts.last,
      middleInitial: parts.middle,
      lastLoginAt: parsedLogin,
      totalLoginSeconds: rawSeconds is num ? rawSeconds.toInt() : 0,
    );
  }
}

class Teacher {
  final String id;
  final String name;
  final String email;
  final String avatarUrl;
  final List<String> courseIds;
  final String role; // 'teacher' | 'program_head' | 'super_admin'

  const Teacher({
    required this.id,
    required this.name,
    required this.email,
    required this.avatarUrl,
    required this.courseIds,
    this.role = 'teacher',
  });

  Teacher copyWith({
    String? name,
    String? email,
    String? avatarUrl,
    List<String>? courseIds,
    String? role,
  }) =>
      Teacher(
        id: id,
        name: name ?? this.name,
        email: email ?? this.email,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        courseIds: courseIds ?? this.courseIds,
        role: role ?? this.role,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'avatarUrl': avatarUrl,
        'courseIds': courseIds,
        'role': role,
      };

  factory Teacher.fromJson(Map<String, dynamic> json) => Teacher(
        id: json['id'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        avatarUrl: (json['avatar_url'] ?? json['avatarUrl'] ?? '') as String,
        courseIds: List<String>.from(json['course_ids'] ?? json['courseIds'] ?? []),
        role: (json['role'] ?? 'teacher') as String,
      );
}

class Section {
  final String id;
  final String name;
  final String courseId;
  final String inviteCode;
  final String labInviteCode;
  final bool joinLocked;

  const Section({
    required this.id,
    required this.name,
    required this.courseId,
    this.inviteCode = '',
    this.labInviteCode = '',
    this.joinLocked = false,
  });

  Section copyWith({
    String? id,
    String? name,
    String? courseId,
    String? inviteCode,
    String? labInviteCode,
    bool? joinLocked,
  }) =>
      Section(
        id: id ?? this.id,
        name: name ?? this.name,
        courseId: courseId ?? this.courseId,
        inviteCode: inviteCode ?? this.inviteCode,
        labInviteCode: labInviteCode ?? this.labInviteCode,
        joinLocked: joinLocked ?? this.joinLocked,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'courseId': courseId,
        'inviteCode': inviteCode,
        'labInviteCode': labInviteCode,
        'joinLocked': joinLocked,
      };

  factory Section.fromJson(Map<String, dynamic> json) => Section(
        id: json['id'] as String,
        name: json['name'] as String,
        courseId: (json['course_id'] ?? json['courseId'] ?? '') as String,
        inviteCode: (json['invite_code'] ?? json['inviteCode'] ?? '') as String,
        labInviteCode: (json['lab_invite_code'] ?? json['labInviteCode'] ?? '') as String,
        joinLocked: (json['join_locked'] ?? json['joinLocked']) as bool? ?? false,
      );
}

class Lesson {
  final String id;
  final String title;
  final String description;
  final String duration;
  final List<String> resources;
  final bool isCompleted;
  final bool isPublished;
  final GradingPeriod period;
  final int sortOrder;
  final String learningObjectives;
  final String relatedActivityId;
  final List<String> relatedActivityIds;
  final String sectionId;
  final String courseId;

  const Lesson({
    required this.id,
    required this.title,
    required this.description,
    required this.duration,
    required this.resources,
    this.isCompleted = false,
    this.isPublished = true,
    this.period = GradingPeriod.prelim,
    this.sortOrder = 0,
    this.learningObjectives = '',
    this.relatedActivityId = '',
    this.relatedActivityIds = const [],
    this.sectionId = '',
    this.courseId = '',
  });

  /// All activities linked to this lesson; falls back to the legacy single slot.
  List<String> get linkedActivityIds {
    final ids = relatedActivityIds.where((id) => id.isNotEmpty).toList();
    if (ids.isNotEmpty) return ids;
    return relatedActivityId.isEmpty ? const [] : [relatedActivityId];
  }

  Lesson copyWith({
    String? id,
    String? title,
    String? description,
    String? duration,
    List<String>? resources,
    bool? isCompleted,
    bool? isPublished,
    GradingPeriod? period,
    int? sortOrder,
    String? learningObjectives,
    String? relatedActivityId,
    List<String>? relatedActivityIds,
    String? sectionId,
    String? courseId,
  }) {
    final ids = relatedActivityIds ??
        (relatedActivityId != null
            ? (relatedActivityId.isEmpty ? const <String>[] : [relatedActivityId])
            : this.relatedActivityIds);
    final legacy = relatedActivityId ??
        (relatedActivityIds != null
            ? (relatedActivityIds.isNotEmpty ? relatedActivityIds.first : '')
            : this.relatedActivityId);
    return Lesson(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      duration: duration ?? this.duration,
      resources: resources ?? this.resources,
      isCompleted: isCompleted ?? this.isCompleted,
      isPublished: isPublished ?? this.isPublished,
      period: period ?? this.period,
      sortOrder: sortOrder ?? this.sortOrder,
      learningObjectives: learningObjectives ?? this.learningObjectives,
      relatedActivityId: legacy,
      relatedActivityIds: ids,
      sectionId: sectionId ?? this.sectionId,
      courseId: courseId ?? this.courseId,
    );
  }

  static GradingPeriod _parsePeriod(Object? raw) {
    final name = (raw ?? 'prelim').toString();
    for (final p in GradingPeriod.values) {
      if (p.name == name) return p;
    }
    return GradingPeriod.prelim;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'duration': duration,
        'resources': resources,
        'isCompleted': isCompleted,
        'isPublished': isPublished,
        'period': period.name,
        'sortOrder': sortOrder,
        'learningObjectives': learningObjectives,
        'relatedActivityId': relatedActivityId,
        'relatedActivityIds': relatedActivityIds,
        'sectionId': sectionId,
        'courseId': courseId,
      };

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String,
        duration: json['duration'] as String,
        resources: List<String>.from(json['resources'] as List? ?? []),
        isCompleted: json['isCompleted'] as bool? ?? false,
        isPublished: (json['isPublished'] ?? json['is_published']) as bool? ?? true,
        period: _parsePeriod(json['period']),
        sortOrder: (json['sortOrder'] ?? json['sort_order'] ?? 0) as int,
        learningObjectives: json['learningObjectives'] as String? ?? '',
        relatedActivityId:
            (json['relatedActivityId'] ?? json['related_activity_id']) as String? ?? '',
        relatedActivityIds: ((json['relatedActivityIds'] ?? json['related_activity_ids']) as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        sectionId: json['sectionId'] as String? ?? '',
        courseId: json['courseId'] as String? ?? '',
      );
}

class Module {
  final String id;
  final String title;
  final String description;
  final List<Lesson> lessons;

  const Module({
    required this.id,
    required this.title,
    required this.description,
    required this.lessons,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'lessons': lessons.map((e) => e.toJson()).toList(),
      };

  factory Module.fromJson(Map<String, dynamic> json) => Module(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String,
        lessons: (json['lessons'] as List).map((e) => Lesson.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class AttendanceSession {
  final String id;
  final String date;
  final String title;
  final Map<String, AttendanceStatus> records;
  final String sectionId;

  /// Which class-record sheet this session's attendance counts toward.
  /// The template keeps separate AT columns per term (11 midterm sessions and
  /// 5 final-term sessions in the sample), so sessions are tagged by period.
  final GradingPeriod period;

  /// True when this session belongs to the independent LAB Sched ID sheet.
  final bool isLab;

  const AttendanceSession({
    required this.id,
    required this.date,
    required this.title,
    required this.records,
    this.sectionId = '',
    this.period = GradingPeriod.midterm,
    this.isLab = false,
  });

  AttendanceSession copyWith({
    String? id,
    String? date,
    String? title,
    Map<String, AttendanceStatus>? records,
    String? sectionId,
    GradingPeriod? period,
    bool? isLab,
  }) =>
      AttendanceSession(
        id: id ?? this.id,
        date: date ?? this.date,
        title: title ?? this.title,
        records: records ?? this.records,
        sectionId: sectionId ?? this.sectionId,
        period: period ?? this.period,
        isLab: isLab ?? this.isLab,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'title': title,
        'records': records.map((key, value) => MapEntry(key, value.name)),
        'sectionId': sectionId,
        'period': period.name,
        'isLab': isLab,
      };

  factory AttendanceSession.fromJson(Map<String, dynamic> json) => AttendanceSession(
        id: json['id'] as String,
        date: json['date'] as String,
        title: json['title'] as String,
        records: (json['records'] as Map<String, dynamic>).map((key, value) => MapEntry(key, AttendanceStatus.values.byName(value as String))),
        sectionId: json['sectionId'] != null ? json['sectionId'] as String : (json['section_id'] as String? ?? ''),
        period: GradingPeriod.values.byName(
            (json['period'] ?? 'midterm') as String),
        isLab: (json['isLab'] ?? json['is_lab']) as bool? ?? false,
      );
}
class QuizQuestion {
  final String id;
  /// Supported types:
  /// 'multiple_choice', 'multiple_select', 'true_false', 'identification',
  /// 'fill_blank', 'matching', 'enumeration', 'essay', 'file_upload'
  final String type;
  final String questionText;
  final double points;
  /// - multiple_choice / multiple_select: choice labels
  /// - matching: pairs formatted as "Left Prompt => Right Match"
  /// - enumeration: list of expected answers (any order)
  final List<String> options;
  /// - multiple_choice / true_false / identification: single key
  /// - multiple_select: accepted choices joined by '||'
  /// - fill_blank: accepted variants separated by '|'
  final String correctAnswer;
  /// Optional explanation/feedback shown to students after submission.
  final String explanation;

  const QuizQuestion({
    required this.id,
    required this.type,
    required this.questionText,
    required this.points,
    this.options = const [],
    this.correctAnswer = '',
    this.explanation = '',
  });

  bool get isManualGraded => type == 'essay' || type == 'file_upload';

  QuizQuestion copyWith({
    String? id,
    String? type,
    String? questionText,
    double? points,
    List<String>? options,
    String? correctAnswer,
    String? explanation,
  }) =>
      QuizQuestion(
        id: id ?? this.id,
        type: type ?? this.type,
        questionText: questionText ?? this.questionText,
        points: points ?? this.points,
        options: options ?? this.options,
        correctAnswer: correctAnswer ?? this.correctAnswer,
        explanation: explanation ?? this.explanation,
      );

  /// Pure auto-grading for all 9 LMS question types.
  /// Returns ({score, isGraded}). Manual types return (0.0, false).
  ({double score, bool isGraded}) gradeAnswer(String rawAnswer) {
    if (isManualGraded) return (score: 0.0, isGraded: false);
    final ans = rawAnswer.trim();

    switch (type) {
      case 'multiple_select':
        final expected = correctAnswer
            .split('||')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final chosen = ans
            .split('||')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final ok = expected.isNotEmpty &&
            expected.length == chosen.length &&
            expected.containsAll(chosen);
        return (score: ok ? points : 0.0, isGraded: true);

      case 'fill_blank':
        final accepted = correctAnswer
            .split('|')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final ok = accepted.contains(ans.toLowerCase());
        return (score: ok ? points : 0.0, isGraded: true);

      case 'matching':
        final pairs = options
            .where((o) => o.contains('=>'))
            .map((o) {
              final idx = o.indexOf('=>');
              return (
                left: o.substring(0, idx).trim().toLowerCase(),
                right: o.substring(idx + 2).trim().toLowerCase(),
              );
            })
            .toList();
        if (pairs.isEmpty) return (score: 0.0, isGraded: true);
        final studentMap = <String, String>{};
        for (final entry in ans.split('||')) {
          final idx = entry.indexOf('=>');
          if (idx == -1) continue;
          studentMap[entry.substring(0, idx).trim().toLowerCase()] =
              entry.substring(idx + 2).trim().toLowerCase();
        }
        var matched = 0;
        for (final p in pairs) {
          if (studentMap[p.left] == p.right) matched++;
        }
        final earned = double.parse(((matched / pairs.length) * points).toStringAsFixed(2));
        return (score: earned, isGraded: true);

      case 'enumeration':
        final expected = options
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        if (expected.isEmpty) return (score: 0.0, isGraded: true);
        final given = ans
            .split(RegExp(r'[\n,|]+'))
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final matched = given.intersection(expected).length;
        final earned = double.parse(((matched / expected.length) * points).toStringAsFixed(2));
        return (score: earned, isGraded: true);

      default:
        // multiple_choice, true_false, identification
        final ok = ans.toLowerCase() == correctAnswer.trim().toLowerCase() && ans.isNotEmpty;
        return (score: ok ? points : 0.0, isGraded: true);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'questionText': questionText,
        'points': points,
        'options': options,
        'correctAnswer': correctAnswer,
        'explanation': explanation,
      };

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: json['id'] as String? ?? '',
        type: json['type'] as String? ?? 'multiple_choice',
        questionText: json['questionText'] as String? ?? '',
        points: (json['points'] as num? ?? 1.0).toDouble(),
        options: List<String>.from(json['options'] ?? []),
        correctAnswer: json['correctAnswer'] as String? ?? '',
        explanation: json['explanation'] as String? ?? '',
      );
}

// shortcut: student file/link attachments ride in the existing grade_records.answers jsonb under this
// pseudo-question id, avoiding a new submissions table/column; upgrade when attachments need per-file metadata (size, status).
const String kAttachmentQuestionId = '__attachment__';

// shortcut: link-only turn-ins store a marker answer (no file/link payload) in the same
// answers jsonb; upgrade to a real submissions table if submissions need their own status/history.
const String kTurnInMarkerId = '__turned_in__';

// shortcut: teacher feedback on a turn-in rides in the same answers jsonb as a
// pseudo-answer, so no migration is needed; upgrade to a comments table when
// students need to reply or each comment needs its own read state.
const String kCommentQuestionId = '__comment__';

class QuizSubmissionAnswer {
  final String questionId;
  final String answerText; // student's answer (option letter/text, true/false, text for identification/essay)
  final double? score; // assigned score (e.g. for essay, or auto-assigned for objective)
  final bool isGraded; // true if objective (auto-graded) or if essay is manually graded by teacher
  final String? submittedAt; // ISO turn-in time (attachment submissions & comments)
  final String? authorRole; // 'teacher' | 'student' (two-way comments)
  final String? authorName;

  const QuizSubmissionAnswer({
    required this.questionId,
    required this.answerText,
    this.score,
    this.isGraded = false,
    this.submittedAt,
    this.authorRole,
    this.authorName,
  });

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'answerText': answerText,
        'score': score,
        'isGraded': isGraded,
        if (submittedAt != null) 'submittedAt': submittedAt,
        if (authorRole != null) 'authorRole': authorRole,
        if (authorName != null) 'authorName': authorName,
      };

  factory QuizSubmissionAnswer.fromJson(Map<String, dynamic> json) => QuizSubmissionAnswer(
        questionId: json['questionId'] as String? ?? '',
        answerText: json['answerText'] as String? ?? '',
        score: json['score'] != null ? (json['score'] as num).toDouble() : null,
        isGraded: json['isGraded'] as bool? ?? false,
        submittedAt: json['submittedAt'] as String?,
        authorRole: json['authorRole'] as String?,
        authorName: json['authorName'] as String?,
      );
}

/// Category names that represent term examinations rather than class-standing work.
/// Everything else (Quizzes, Assignments, Recitations, Attendance, Projects and any
/// teacher-defined custom category) is treated as a class-standing component.
const List<String> kExamCategoryNames = ['Prelim Exam', 'Midterm Exam', 'Final Exam'];

bool isExamCategory(String name) =>
    kExamCategoryNames.any((e) => e.toLowerCase() == name.toLowerCase());

/// Weights the institution fixes on the GF sheet — the blue cells of
/// GRADESHEET TEMPLATE.xlsx. Attendance holds 5% of class standing and the term
/// examinations hold the whole 35% MTG/FTG share, leaving 60 points for the
/// teacher to distribute among Quizzes, Recitations, Assignments and any custom
/// class-standing category so that TOTAL CS lands on 65%.
const Map<String, double> kFixedCategoryWeights = {
  'Attendance': 0.05,
  'Prelim Exam': 0.10,
  'Midterm Exam': 0.25,
  'Final Exam': 0.35,
};

bool isFixedWeightCategory(String name) => kFixedCategoryWeights.keys
    .any((e) => e.toLowerCase() == name.toLowerCase());

class Activity {
  final String id;
  final String title;
  final String categoryName;
  final double hps;
  final String date;
  final GradingPeriod period;
  final String sectionId;
  final bool isLinkedToGradebook;
  final List<QuizQuestion> questions;
  final String? availableFrom;
  final String? until;

  /// Optional ISO-8601 timestamp when a scheduled activity automatically goes live.
  final String? publishAt;

  /// Optional per-attempt countdown timer in minutes (null/0 == untimed).
  final int? timeLimitMinutes;

  /// When true, each student sees questions and multiple-choice options in a deterministic shuffled order.
  final bool shuffleQuestions;

  /// Teacher-authored instructions / requirements shown to students.
  final String instructions;

  /// Whether students may submit their work through the app.
  final bool allowOnlineSubmission;

  /// Turn-in only: students complete an external (linked) form, then press Turn in.
  /// No file/link attachments are collected.
  final bool linkOnlySubmission;

  /// Links only: students paste a link instead of uploading files.
  final bool linksOnlySubmission;

  /// Draft activities are hidden from students and excluded from grade computation.
  final bool isPublished;

  /// The activity kind chosen on the create screen (Quiz, Assignment, Project, ...).
  /// Kept separate from [categoryName] so a Project can map to any grading category.
  final String activityType;

  const Activity({
    required this.id,
    required this.title,
    required this.categoryName,
    required this.hps,
    required this.date,
    required this.period,
    required this.sectionId,
    this.isLinkedToGradebook = true,
    this.questions = const [],
    this.availableFrom,
    this.until,
    this.publishAt,
    this.timeLimitMinutes,
    this.shuffleQuestions = false,
    this.instructions = '',
    this.allowOnlineSubmission = false,
    this.linkOnlySubmission = false,
    this.linksOnlySubmission = false,
    this.isPublished = true,
    this.activityType = '',
  });

  /// True when this activity belongs to the LAB grade sheet.
  bool get isLabActivity {
    if (id.startsWith('att_lab_')) return true;
    if (id.startsWith('att_')) return false;
    final t = activityType.trim().toUpperCase();
    if (t.startsWith('LAB:')) return true;
    final c = categoryName.trim().toLowerCase();
    return c == 'lab exercises' || c == 'machine problem';
  }

  /// True once the `until` close date has passed so post-deadline answer keys may be reviewed.
  bool get isPastUntil {
    if (until == null || until!.trim().isEmpty) return false;
    final dt = DateTime.tryParse(until!);
    return dt != null && !DateTime.now().isBefore(dt);
  }

  Activity copyWith({
    String? id,
    String? title,
    String? categoryName,
    double? hps,
    String? date,
    GradingPeriod? period,
    String? sectionId,
    bool? isLinkedToGradebook,
    List<QuizQuestion>? questions,
    String? availableFrom,
    String? until,
    String? publishAt,
    bool clearPublishAt = false,
    int? timeLimitMinutes,
    bool clearTimeLimit = false,
    bool? shuffleQuestions,
    String? instructions,
    bool? allowOnlineSubmission,
    bool? linkOnlySubmission,
    bool? linksOnlySubmission,
    bool? isPublished,
    String? activityType,
  }) {
    return Activity(
      id: id ?? this.id,
      title: title ?? this.title,
      categoryName: categoryName ?? this.categoryName,
      hps: hps ?? this.hps,
      date: date ?? this.date,
      period: period ?? this.period,
      sectionId: sectionId ?? this.sectionId,
      isLinkedToGradebook: isLinkedToGradebook ?? this.isLinkedToGradebook,
      questions: questions ?? this.questions,
      availableFrom: availableFrom ?? this.availableFrom,
      until: until ?? this.until,
      publishAt: clearPublishAt ? null : (publishAt ?? this.publishAt),
      timeLimitMinutes: clearTimeLimit ? null : (timeLimitMinutes ?? this.timeLimitMinutes),
      shuffleQuestions: shuffleQuestions ?? this.shuffleQuestions,
      instructions: instructions ?? this.instructions,
      allowOnlineSubmission: allowOnlineSubmission ?? this.allowOnlineSubmission,
      linkOnlySubmission: linkOnlySubmission ?? this.linkOnlySubmission,
      linksOnlySubmission: linksOnlySubmission ?? this.linksOnlySubmission,
      isPublished: isPublished ?? this.isPublished,
      activityType: activityType ?? this.activityType,
    );
  }

  // shortcut: publishAt unlocks visibility via client clock without firing a Web Push at that instant; extend pg_cron/send-push if scheduled-publish push alerts are needed.
  /// True when scheduled for a future timestamp (still hidden from students).
  bool get isScheduled {
    if (!isPublished || publishAt == null || publishAt!.isEmpty) return false;
    final dt = DateTime.tryParse(publishAt!);
    return dt != null && DateTime.now().isBefore(dt);
  }

  /// True when published and its scheduled post time (if any) has arrived.
  bool get isLive => isPublished && !isScheduled;

  /// True when this activity should contribute to computed gradebook figures.
  bool get countsTowardGrade => isLinkedToGradebook && isLive;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'categoryName': categoryName,
        'hps': hps,
        'date': date,
        'period': period.name,
        'sectionId': sectionId,
        'isLinkedToGradebook': isLinkedToGradebook,
        'instructions': instructions,
        'allowOnlineSubmission': allowOnlineSubmission,
        'linkOnlySubmission': linkOnlySubmission,
        'linksOnlySubmission': linksOnlySubmission,
        'isPublished': isPublished,
        'activityType': activityType,
        'questions': {
          'quizQuestions': questions.map((q) => q.toJson()).toList(),
          'availableFrom': availableFrom,
          'until': until,
          'publishAt': publishAt,
          if (timeLimitMinutes != null && timeLimitMinutes! > 0)
            'timeLimitMinutes': timeLimitMinutes,
          if (shuffleQuestions) 'shuffleQuestions': shuffleQuestions,
        },
      };

  factory Activity.fromJson(Map<String, dynamic> json) {
    List<QuizQuestion> qs = [];
    String? avFrom;
    String? unt;
    String? pubAt;
    int? timeLim;
    bool shuf = false;

    final rawQuestions = json['questions'];
    if (rawQuestions is List) {
      qs = rawQuestions.map((q) => QuizQuestion.fromJson(q as Map<String, dynamic>)).toList();
    } else if (rawQuestions is Map) {
      final qList = rawQuestions['quizQuestions'] as List?;
      if (qList != null) {
        qs = qList.map((q) => QuizQuestion.fromJson(q as Map<String, dynamic>)).toList();
      }
      avFrom = rawQuestions['availableFrom'] as String?;
      unt = rawQuestions['until'] as String?;
      pubAt = rawQuestions['publishAt'] as String?;
      final rawLim = rawQuestions['timeLimitMinutes'];
      if (rawLim is num && rawLim.toInt() > 0) timeLim = rawLim.toInt();
      shuf = rawQuestions['shuffleQuestions'] as bool? ?? false;
    }

    return Activity(
      id: json['id'] as String,
      title: json['title'] as String,
      categoryName: (json['categoryName'] ?? json['category_name'] ?? '') as String,
      hps: (json['hps'] as num).toDouble(),
      date: json['date'] as String,
      period: GradingPeriod.values.byName(json['period'] as String),
      sectionId: (json['sectionId'] ?? json['section_id'] ?? '') as String,
      isLinkedToGradebook:
          (json['isLinkedToGradebook'] ?? json['is_linked_to_gradebook']) as bool? ?? true,
      questions: qs,
      availableFrom: avFrom,
      until: unt,
      publishAt: pubAt,
      timeLimitMinutes: timeLim,
      shuffleQuestions: shuf,
      instructions: (json['instructions'] ?? '') as String,
      allowOnlineSubmission:
          (json['allowOnlineSubmission'] ?? json['allow_online_submission']) as bool? ?? false,
      linkOnlySubmission:
          (json['linkOnlySubmission'] ?? json['link_only_submission']) as bool? ?? false,
      linksOnlySubmission:
          (json['linksOnlySubmission'] ?? json['links_only_submission']) as bool? ?? false,
      isPublished: (json['isPublished'] ?? json['is_published']) as bool? ?? true,
      activityType: (json['activityType'] ?? json['activity_type'] ?? '') as String,
    );
  }
}

typedef GradedActivity = Activity;

class GradeItem {
  final String id;
  final String activityId;
  final String categoryName;
  final double weight;
  final double hps;

  const GradeItem({
    required this.id,
    required this.activityId,
    required this.categoryName,
    required this.weight,
    required this.hps,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'activityId': activityId,
        'categoryName': categoryName,
        'weight': weight,
        'hps': hps,
      };

  factory GradeItem.fromJson(Map<String, dynamic> json) => GradeItem(
        id: json['id'] as String,
        activityId: json['activityId'] as String,
        categoryName: json['categoryName'] as String,
        weight: (json['weight'] as num).toDouble(),
        hps: (json['hps'] as num).toDouble(),
      );
}

class GradeRecord {
  final String studentId;
  final String activityId;
  final double rawScore;
  final String remarks;
  final List<QuizSubmissionAnswer> answers;

  const GradeRecord({
    required this.studentId,
    required this.activityId,
    required this.rawScore,
    this.remarks = '',
    this.answers = const [],
  });

  Map<String, dynamic> toJson() => {
        'studentId': studentId,
        'activityId': activityId,
        'rawScore': rawScore,
        'remarks': remarks,
        'answers': answers.map((a) => a.toJson()).toList(),
      };

  factory GradeRecord.fromJson(Map<String, dynamic> json) => GradeRecord(
        studentId: json['studentId'] as String,
        activityId: json['activityId'] as String,
        rawScore: (json['rawScore'] as num).toDouble(),
        remarks: json['remarks'] != null ? json['remarks'] as String : '',
        answers: (json['answers'] as List? ?? [])
            .map((a) => QuizSubmissionAnswer.fromJson(a as Map<String, dynamic>))
            .toList(),
      );
}

typedef StudentScore = GradeRecord;

class EquivalentGradeRule {
  final double minPercentage;
  final double maxPercentage;
  final double numericGrade;
  final String remarks;

  const EquivalentGradeRule({
    required this.minPercentage,
    required this.maxPercentage,
    required this.numericGrade,
    required this.remarks,
  });

  Map<String, dynamic> toJson() => {
        'minPercentage': minPercentage,
        'maxPercentage': maxPercentage,
        'numericGrade': numericGrade,
        'remarks': remarks,
      };

  factory EquivalentGradeRule.fromJson(Map<String, dynamic> json) => EquivalentGradeRule(
        minPercentage: (json['minPercentage'] as num).toDouble(),
        maxPercentage: (json['maxPercentage'] as num).toDouble(),
        numericGrade: (json['numericGrade'] as num).toDouble(),
        remarks: json['remarks'] as String,
      );
}

class GradingCategory {
  final String name;
  final double weight; // e.g. 0.20 for 20%
  final GradingPeriod period;

  const GradingCategory({
    required this.name,
    required this.weight,
    required this.period,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'weight': weight,
        'period': period.name,
      };

  factory GradingCategory.fromJson(Map<String, dynamic> json) => GradingCategory(
        name: json['name'] as String,
        weight: (json['weight'] as num).toDouble(),
        period: GradingPeriod.values.byName(json['period'] as String),
      );
}

class GradeTemplate {
  final String id;
  final String name;
  final List<GradingCategory> categories;
  final List<EquivalentGradeRule> rules;
  final double prelimWeight;
  final double midtermWeight;
  final double finalWeight;
  final bool isCumulative;

  const GradeTemplate({
    required this.id,
    required this.name,
    required this.categories,
    required this.rules,
    this.prelimWeight = 0.30,
    this.midtermWeight = 0.30,
    this.finalWeight = 0.40,
    this.isCumulative = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'categories': categories.map((e) => e.toJson()).toList(),
        'rules': rules.map((e) => e.toJson()).toList(),
        'prelimWeight': prelimWeight,
        'midtermWeight': midtermWeight,
        'finalWeight': finalWeight,
        'isCumulative': isCumulative,
      };

  factory GradeTemplate.fromJson(Map<String, dynamic> json) => GradeTemplate(
        id: json['id'] as String,
        name: json['name'] as String,
        categories: (json['categories'] as List).map((e) => GradingCategory.fromJson(e as Map<String, dynamic>)).toList(),
        rules: (json['rules'] as List).map((e) => EquivalentGradeRule.fromJson(e as Map<String, dynamic>)).toList(),
        prelimWeight: json['prelimWeight'] != null ? (json['prelimWeight'] as num).toDouble() : 0.30,
        midtermWeight: json['midtermWeight'] != null ? (json['midtermWeight'] as num).toDouble() : 0.30,
        finalWeight: json['finalWeight'] != null ? (json['finalWeight'] as num).toDouble() : 0.40,
        isCumulative: json['isCumulative'] as bool? ?? true,
      );
}

class Course {
  final String id;
  final String subject;
  final String section;
  final String semester;
  final String schoolYear;
  final String schedule;
  final String inviteCode;

  /// Teacher-pasted online class link (Google Meet, Zoom, ...); empty when none.
  final String meetingLink;
  final List<String> enrolledStudentIds;
  final List<Module> modules;
  final List<Lesson> lessons;
  final List<AttendanceSession> attendanceSessions;
  final List<Activity> activities;
  final GradeTemplate gradeTemplate;
  final bool isArchived;

  /// When false, students see their coursework but not their computed standing.
  final bool showGradesToStudents;
  final String versionLabel;
  final String sourceCourseId;

  const Course({
    required this.id,
    required this.subject,
    required this.section,
    required this.semester,
    required this.schoolYear,
    required this.schedule,
    required this.inviteCode,
    this.meetingLink = '',
    required this.enrolledStudentIds,
    required this.modules,
    required this.lessons,
    required this.attendanceSessions,
    required this.activities,
    required this.gradeTemplate,
    this.isArchived = false,
    this.showGradesToStudents = true,
    this.versionLabel = 'v1',
    this.sourceCourseId = '',
  });

  Course copyWith({
    String? id,
    String? subject,
    String? section,
    String? semester,
    String? schoolYear,
    String? schedule,
    String? inviteCode,
    String? meetingLink,
    List<String>? enrolledStudentIds,
    List<Module>? modules,
    List<Lesson>? lessons,
    List<AttendanceSession>? attendanceSessions,
    List<Activity>? activities,
    GradeTemplate? gradeTemplate,
    bool? isArchived,
    bool? showGradesToStudents,
    String? versionLabel,
    String? sourceCourseId,
  }) {
    return Course(
      id: id ?? this.id,
      subject: subject ?? this.subject,
      section: section ?? this.section,
      semester: semester ?? this.semester,
      schoolYear: schoolYear ?? this.schoolYear,
      schedule: schedule ?? this.schedule,
      inviteCode: inviteCode ?? this.inviteCode,
      meetingLink: meetingLink ?? this.meetingLink,
      enrolledStudentIds: enrolledStudentIds ?? this.enrolledStudentIds,
      modules: modules ?? this.modules,
      lessons: lessons ?? this.lessons,
      attendanceSessions: attendanceSessions ?? this.attendanceSessions,
      activities: activities ?? this.activities,
      gradeTemplate: gradeTemplate ?? this.gradeTemplate,
      isArchived: isArchived ?? this.isArchived,
      showGradesToStudents: showGradesToStudents ?? this.showGradesToStudents,
      versionLabel: versionLabel ?? this.versionLabel,
      sourceCourseId: sourceCourseId ?? this.sourceCourseId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'section': section,
        'semester': semester,
        'schoolYear': schoolYear,
        'schedule': schedule,
        'inviteCode': inviteCode,
        'meetingLink': meetingLink,
        'enrolledStudentIds': enrolledStudentIds,
        'modules': modules.map((e) => e.toJson()).toList(),
        'lessons': lessons.map((e) => e.toJson()).toList(),
        'attendanceSessions': attendanceSessions.map((e) => e.toJson()).toList(),
        'activities': activities.map((e) => e.toJson()).toList(),
        'gradeTemplate': gradeTemplate.toJson(),
        'isArchived': isArchived,
        'showGradesToStudents': showGradesToStudents,
      };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: json['id'] as String,
        subject: json['subject'] as String,
        section: json['section'] as String,
        semester: json['semester'] as String,
        schoolYear: json['schoolYear'] as String,
        schedule: json['schedule'] as String,
        inviteCode: json['inviteCode'] as String,
        meetingLink: (json['meetingLink'] ?? json['meeting_link'] ?? '') as String,
        enrolledStudentIds: List<String>.from(json['enrolledStudentIds'] as List),
        modules: (json['modules'] as List).map((e) => Module.fromJson(e as Map<String, dynamic>)).toList(),
        lessons: (json['lessons'] as List).map((e) => Lesson.fromJson(e as Map<String, dynamic>)).toList(),
        attendanceSessions: (json['attendanceSessions'] as List).map((e) => AttendanceSession.fromJson(e as Map<String, dynamic>)).toList(),
        activities: (json['activities'] as List).map((e) => Activity.fromJson(e as Map<String, dynamic>)).toList(),
        gradeTemplate: GradeTemplate.fromJson(json['gradeTemplate'] as Map<String, dynamic>),
        isArchived: (json['isArchived'] ?? json['is_archived']) as bool? ?? false,
        showGradesToStudents:
            (json['showGradesToStudents'] ?? json['show_grades_to_students']) as bool? ?? true,
      );
}

class AuditLogEntry {
  final String timestamp;
  final String category;
  final String description;
  final String actor;
  final String status;

  /// Value before the change ('' when the change has no measurable prior value).
  final String previousValue;

  /// Value after the change.
  final String newValue;

  /// Id of the activity / attendance session that drove the gradebook change.
  final String sourceId;

  /// Human-readable label of that source (e.g. "Quiz 2: Boolean Algebra").
  final String sourceLabel;

  /// Student the change applied to, when the entry is a per-student grade change.
  final String targetStudent;

  const AuditLogEntry({
    required this.timestamp,
    required this.category,
    required this.description,
    required this.actor,
    required this.status,
    this.previousValue = '',
    this.newValue = '',
    this.sourceId = '',
    this.sourceLabel = '',
    this.targetStudent = '',
  });

  /// True when this entry records a measurable before/after transition.
  bool get hasValueChange => previousValue.isNotEmpty || newValue.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp,
        'category': category,
        'description': description,
        'actor': actor,
        'status': status,
        'previousValue': previousValue,
        'newValue': newValue,
        'sourceId': sourceId,
        'sourceLabel': sourceLabel,
        'targetStudent': targetStudent,
      };

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        timestamp: json['timestamp'] as String,
        category: json['category'] as String,
        description: json['description'] as String,
        actor: json['actor'] as String,
        status: json['status'] as String,
        previousValue: (json['previousValue'] ?? json['previous_value'] ?? '') as String,
        newValue: (json['newValue'] ?? json['new_value'] ?? '') as String,
        sourceId: (json['sourceId'] ?? json['source_id'] ?? '') as String,
        sourceLabel: (json['sourceLabel'] ?? json['source_label'] ?? '') as String,
        targetStudent: (json['targetStudent'] ?? json['target_student'] ?? '') as String,
      );
}

typedef AuditLogItem = AuditLogEntry;

class EquivalentGradeRecord {
  final double numeric;
  final String remarks;

  const EquivalentGradeRecord(this.numeric, this.remarks);
}

/// Institutional transmutation table, taken from the `GF` sheet of
/// GRADESHEET TEMPLATE.xlsx (columns I/J/K, the `remarks` named range).
///
/// The sheet looks these up with VLOOKUP(..., TRUE), i.e. a banded match on the
/// lower bound. Passing starts at 75. Editable from Grading Template Setup.
const List<EquivalentGradeRule> kDefaultEquivalentGradeRules = [
  EquivalentGradeRule(minPercentage: 99.0, maxPercentage: 100.0, numericGrade: 1.00, remarks: 'EXCELLENT'),
  EquivalentGradeRule(minPercentage: 96.0, maxPercentage: 98.99, numericGrade: 1.25, remarks: 'H. DISTINCTION'),
  EquivalentGradeRule(minPercentage: 93.0, maxPercentage: 95.99, numericGrade: 1.50, remarks: 'W. DISTINCTION'),
  EquivalentGradeRule(minPercentage: 90.0, maxPercentage: 92.99, numericGrade: 1.75, remarks: 'V. GOOD'),
  EquivalentGradeRule(minPercentage: 87.0, maxPercentage: 89.99, numericGrade: 2.00, remarks: 'GOOD'),
  EquivalentGradeRule(minPercentage: 84.0, maxPercentage: 86.99, numericGrade: 2.25, remarks: 'V. SATISFACTORY'),
  EquivalentGradeRule(minPercentage: 81.0, maxPercentage: 83.99, numericGrade: 2.50, remarks: 'SATISFACTORY'),
  EquivalentGradeRule(minPercentage: 78.0, maxPercentage: 80.99, numericGrade: 2.75, remarks: 'FAIR'),
  EquivalentGradeRule(minPercentage: 75.0, maxPercentage: 77.99, numericGrade: 3.00, remarks: 'PASSED'),
  EquivalentGradeRule(minPercentage: 0.0, maxPercentage: 74.99, numericGrade: 5.00, remarks: 'FAILED'),
];

/// Class-standing and examination weights seeded on first run, taken from the
/// `GF` sheet of GRADESHEET TEMPLATE.xlsx:
///   Midterm  — Quiz .30 + Recitation .10 + Assignment .20 + Attendance .05
///              + Project .00  = Total CS .65, plus Prelim .10 + Midterm .25
///   Final    — same class standing .65, plus Final Exam .35
const List<GradingCategory> kDefaultGradingCategories = [
  GradingCategory(name: 'Quizzes', weight: 0.30, period: GradingPeriod.midterm),
  GradingCategory(name: 'Recitations', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.midterm),
  GradingCategory(name: 'Projects', weight: 0.00, period: GradingPeriod.midterm),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.midterm),
  GradingCategory(name: 'Prelim Exam', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Midterm Exam', weight: 0.25, period: GradingPeriod.midterm),
  GradingCategory(name: 'Quizzes', weight: 0.30, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Recitations', weight: 0.10, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Assignments', weight: 0.20, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Projects', weight: 0.00, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Final Exam', weight: 0.35, period: GradingPeriod.finalPeriod),
];

/// Default separate grading weights for Laboratory (LAB) grade sheets.
const List<GradingCategory> kDefaultLabGradingCategories = [
  GradingCategory(name: 'Lab Exercises', weight: 0.35, period: GradingPeriod.midterm),
  GradingCategory(name: 'Machine Problem', weight: 0.20, period: GradingPeriod.midterm),
  GradingCategory(name: 'Projects', weight: 0.05, period: GradingPeriod.midterm),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.midterm),
  GradingCategory(name: 'Prelim Exam', weight: 0.10, period: GradingPeriod.midterm),
  GradingCategory(name: 'Midterm Exam', weight: 0.25, period: GradingPeriod.midterm),
  GradingCategory(name: 'Lab Exercises', weight: 0.35, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Machine Problem', weight: 0.20, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Projects', weight: 0.05, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Attendance', weight: 0.05, period: GradingPeriod.finalPeriod),
  GradingCategory(name: 'Final Exam', weight: 0.35, period: GradingPeriod.finalPeriod),
];

/// Order the column groups appear in on the class record, matching the layout
/// of the MIDTERM_Genrec / FINAL_Genrec sheets: class standing first, then the
/// term examinations, with Attendance sitting immediately before the totals.
const List<String> kCategoryDisplayOrder = [
  'Quizzes',
  'Recitations',
  'Assignments',
  'Projects',
  'Prelim Exam',
  'Midterm Exam',
  'Final Exam',
  'Attendance',
];

/// Institution-wide computation settings, mirroring the constants baked into
/// the spreadsheet's formulas.
class GradingSettings {
  /// The "+50" in `SUM(raw)/HPS*50+50`. A zero raw score transmutes to this
  /// figure and a perfect score to 100. Set to 0 for straight percentages.
  final double transmutationBase;

  /// MTG's share of the final grade — `AA*0.5 + AB*0.5` on the FINAL_Genrec
  /// sheet. The Final Term grade takes the remainder.
  final double midtermShare;

  const GradingSettings({
    this.transmutationBase = 50.0,
    this.midtermShare = 0.5,
  });

  double get finalShare => 1.0 - midtermShare;

  GradingSettings copyWith({double? transmutationBase, double? midtermShare}) =>
      GradingSettings(
        transmutationBase: transmutationBase ?? this.transmutationBase,
        midtermShare: midtermShare ?? this.midtermShare,
      );
}

const GradingSettings kDefaultGradingSettings = GradingSettings();


class Announcement {
  final String id;
  final String title;
  final String content;
  final String createdAt;
  final String category;
  final String sectionId;
  final String courseId;

  const Announcement({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    this.category = 'General',
    required this.sectionId,
    required this.courseId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'createdAt': createdAt,
        'category': category,
        'sectionId': sectionId,
        'courseId': courseId,
      };

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAt: (json['created_at'] ?? json['createdAt'] ?? '') as String,
        category: json['category'] as String? ?? 'General',
        sectionId: (json['section_id'] ?? json['sectionId'] ?? '') as String,
        courseId: (json['course_id'] ?? json['courseId'] ?? '') as String,
      );
}

/// Official GRC non-numeric grade status overrides per student on a LEC or LAB sheet.
const List<String> kSpecialGradeStatuses = ['INC', 'UD', 'OD', 'FDA'];

String specialGradeRemarks(String code) {
  switch (code.toUpperCase()) {
    case 'INC':
      return 'INCOMPLETE';
    case 'UD':
      return 'UNOFFICIALLY DROPPED';
    case 'OD':
      return 'OFFICIALLY DROPPED';
    case 'FDA':
      return 'FAILURE DUE TO ABSENCES';
    default:
      return code.toUpperCase();
  }
}

/// Submission & Program Head sign-off status for one `(sectionId, period, isLab)` grade sheet.
class GradeSheetApproval {
  /// `'draft' | 'submitted' | 'approved' | 'reopen_requested'`
  final String status;
  final String submittedBy;
  final String submittedAt;
  final String approvedBy;
  final String approvedAt;
  final String note;

  const GradeSheetApproval({
    this.status = 'draft',
    this.submittedBy = '',
    this.submittedAt = '',
    this.approvedBy = '',
    this.approvedAt = '',
    this.note = '',
  });

  bool get isLocked => status == 'submitted' || status == 'approved' || status == 'reopen_requested';
  bool get isApproved => status == 'approved';

  Map<String, dynamic> toJson() => {
        'status': status,
        'submittedBy': submittedBy,
        'submittedAt': submittedAt,
        'approvedBy': approvedBy,
        'approvedAt': approvedAt,
        'note': note,
      };

  factory GradeSheetApproval.fromJson(Map<String, dynamic> json) => GradeSheetApproval(
        status: (json['status'] ?? 'draft') as String,
        submittedBy: (json['submittedBy'] ?? '') as String,
        submittedAt: (json['submittedAt'] ?? '') as String,
        approvedBy: (json['approvedBy'] ?? '') as String,
        approvedAt: (json['approvedAt'] ?? '') as String,
        note: (json['note'] ?? '') as String,
      );
}
