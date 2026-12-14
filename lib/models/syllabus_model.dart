/// Official GRC College of Computer Studies Course Syllabus data model & version record.

class CourseSyllabus {
  static const String defaultMission =
      'GRC is creating a culture for successful, socially responsible, morally upright skilled workers and highly competent professionals through values-based quality education.';
  static const String defaultVision =
      'A global community of excellent individuals with values.';
  static const String defaultCoreValues =
      'God-Fearing, Reciprocating, Committing to Excellence.';
  static const String defaultPhilosophy =
      'Touching Hearts, Renewing Minds, Transforming Lives.';
  static const String defaultSupplementaryResources =
      '• Peer-reviewed journals\n'
      '• Government publications\n'
      '• Open Educational Resources\n'
      '• AI-assisted learning tools (as permitted by institutional policy)\n'
      '• Learning Management System (LMS)';
  static const String defaultClassroomPolicies =
      '1. Checking of attendance during synchronous sessions and in-person classes will be strictly monitored.\n'
      '2. Academic honesty must always be observed in all course requirements. Any student caught in cheating and/or plagiarizing shall be punished based on the disciplinary actions of the college.\n'
      '3. Class standing shall be monitored and students may inquire during consultation hours. Midterm and final term grade consultation shall be practiced before its submission to the Registrar Office. Once grades are submitted to the Registrar\'s Office at the end of the semester shall be considered final. Change of grades shall be possible only if there is an honest mistake or error in the computation process.\n'
      '4. In coherence with the provisions of Republic Act 11313 or the Safe Streets and Public Spaces Act of 2019, the GRC community and this class in particular will not tolerate any form of gender-based sexual harassment. Members of the classroom are expected to respect one another regardless of sexual orientation and gender identity expression.';

  final String courseTitle;
  final String courseCode;
  final String semesterYear;
  final String courseCredit;
  final String contactWeeks;
  final String contactHours;
  final String prerequisite;
  final String professor;
  final String enrolledStudents;
  final String scheduleDay;
  final String scheduleTime;
  final String scheduleRoom;
  final String courseDescription;
  final String courseObjectives;
  final List<String> programOutcomes; // PO1..PO6
  final String preparedBy;
  final String recommendingApproval;
  final String approvedBy;
  final List<Map<String, String>> cloMappings; // {clo, po1..po6}
  final List<Map<String, String>> courseOutline; // {timeframe, content}
  final List<Map<String, String>> summativeAlignments; // {outcome, assessmentTask}
  final List<Map<String, String>> requiredOutputs; // {output, description, cloAlignment}
  final List<Map<String, String>> learningPlan; // {period, dlo, content, references, activities, assessment, resources, timetable}
  final String requiredTextbooks;
  final String supplementaryResources;
  final List<Map<String, String>> courseRequirements; // {period, activities, cloAlignment}
  final String classroomPolicies;
  final List<Map<String, String>> rubric; // {criterion, excellent, good, fair, needsImprovement}

  const CourseSyllabus({
    required this.courseTitle,
    required this.courseCode,
    this.semesterYear = '2nd Semester A.Y. 2026–2027',
    this.courseCredit = '(3) units',
    this.contactWeeks = '(18) weeks',
    this.contactHours = '',
    this.prerequisite = 'None',
    this.professor = '',
    this.enrolledStudents = '',
    this.scheduleDay = '',
    this.scheduleTime = '',
    this.scheduleRoom = '',
    this.courseDescription = '',
    this.courseObjectives = '',
    required this.programOutcomes,
    this.preparedBy = '',
    this.recommendingApproval = 'Program Head',
    this.approvedBy = 'DR. RON LOUIE LIM',
    required this.cloMappings,
    required this.courseOutline,
    required this.summativeAlignments,
    required this.requiredOutputs,
    required this.learningPlan,
    this.requiredTextbooks = '',
    this.supplementaryResources = defaultSupplementaryResources,
    required this.courseRequirements,
    this.classroomPolicies = defaultClassroomPolicies,
    required this.rubric,
  });

  factory CourseSyllabus.templateFor({
    required String courseCode,
    required String courseTitle,
    String semesterYear = '2nd Semester A.Y. 2026–2027',
    String courseCredit = '(3) units',
    String contactHours = '',
    String prerequisite = 'None',
    String professor = '',
    String enrolledStudents = '',
    String scheduleTime = '',
  }) {
    return CourseSyllabus(
      courseTitle: courseTitle,
      courseCode: courseCode.toUpperCase(),
      semesterYear: semesterYear,
      courseCredit: courseCredit,
      contactWeeks: '(18) weeks',
      contactHours: contactHours,
      prerequisite: prerequisite.isEmpty ? 'None' : prerequisite,
      professor: professor,
      enrolledStudents: enrolledStudents,
      scheduleTime: scheduleTime,
      programOutcomes: List<String>.filled(6, ''),
      preparedBy: professor,
      recommendingApproval: 'Program Head',
      approvedBy: 'DR. RON LOUIE LIM',
      cloMappings: [
        for (var i = 1; i <= 4; i++)
          {'clo': 'CLO $i. ', 'po1': '', 'po2': '', 'po3': '', 'po4': '', 'po5': '', 'po6': ''},
      ],
      courseOutline: [
        {'timeframe': 'Weeks 1–4', 'content': ''},
        {'timeframe': 'Weeks 6–9', 'content': ''},
        {'timeframe': 'Weeks 11–17', 'content': ''},
      ],
      summativeAlignments: [
        {'outcome': '1. ', 'assessmentTask': ''},
      ],
      requiredOutputs: [
        {'output': '', 'description': '', 'cloAlignment': ''},
      ],
      learningPlan: [
        {
          'period': 'Prelim',
          'dlo': '',
          'content': '',
          'references': '',
          'activities': '',
          'assessment': '',
          'resources': '',
          'timetable': 'Weeks 1–4',
        },
        {
          'period': 'Midterm',
          'dlo': '',
          'content': '',
          'references': '',
          'activities': '',
          'assessment': '',
          'resources': '',
          'timetable': 'Weeks 6–9',
        },
        {
          'period': 'Finals',
          'dlo': '',
          'content': '',
          'references': '',
          'activities': '',
          'assessment': '',
          'resources': '',
          'timetable': 'Weeks 11–17',
        },
      ],
      requiredTextbooks: '',
      supplementaryResources: defaultSupplementaryResources,
      courseRequirements: [
        {'period': 'Preliminary', 'activities': '', 'cloAlignment': ''},
        {'period': 'Midterm', 'activities': '', 'cloAlignment': ''},
        {'period': 'Final', 'activities': '', 'cloAlignment': ''},
      ],
      classroomPolicies: defaultClassroomPolicies,
      rubric: [
        {'criterion': '', 'excellent': '', 'good': '', 'fair': '', 'needsImprovement': ''},
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'courseTitle': courseTitle,
        'courseCode': courseCode,
        'semesterYear': semesterYear,
        'courseCredit': courseCredit,
        'contactWeeks': contactWeeks,
        'contactHours': contactHours,
        'prerequisite': prerequisite,
        'professor': professor,
        'enrolledStudents': enrolledStudents,
        'scheduleDay': scheduleDay,
        'scheduleTime': scheduleTime,
        'scheduleRoom': scheduleRoom,
        'courseDescription': courseDescription,
        'courseObjectives': courseObjectives,
        'programOutcomes': programOutcomes,
        'preparedBy': preparedBy,
        'recommendingApproval': recommendingApproval,
        'approvedBy': approvedBy,
        'cloMappings': cloMappings,
        'courseOutline': courseOutline,
        'summativeAlignments': summativeAlignments,
        'requiredOutputs': requiredOutputs,
        'learningPlan': learningPlan,
        'requiredTextbooks': requiredTextbooks,
        'supplementaryResources': supplementaryResources,
        'courseRequirements': courseRequirements,
        'classroomPolicies': classroomPolicies,
        'rubric': rubric,
      };

  static List<Map<String, String>> _readRows(dynamic raw) {
    if (raw is! List) return [];
    return raw.map<Map<String, String>>((item) {
      if (item is Map) {
        return item.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
      }
      return <String, String>{};
    }).toList();
  }

  factory CourseSyllabus.fromJson(Map<String, dynamic> json) {
    final posRaw = json['programOutcomes'];
    final pos = posRaw is List
        ? posRaw.map((e) => (e ?? '').toString()).toList()
        : <String>[];
    while (pos.length < 6) {
      pos.add('');
    }
    return CourseSyllabus(
      courseTitle: (json['courseTitle'] ?? '').toString(),
      courseCode: (json['courseCode'] ?? '').toString(),
      semesterYear: (json['semesterYear'] ?? '2nd Semester A.Y. 2026–2027').toString(),
      courseCredit: (json['courseCredit'] ?? '(3) units').toString(),
      contactWeeks: (json['contactWeeks'] ?? '(18) weeks').toString(),
      contactHours: (json['contactHours'] ?? '').toString(),
      prerequisite: (json['prerequisite'] ?? 'None').toString(),
      professor: (json['professor'] ?? '').toString(),
      enrolledStudents: (json['enrolledStudents'] ?? '').toString(),
      scheduleDay: (json['scheduleDay'] ?? '').toString(),
      scheduleTime: (json['scheduleTime'] ?? '').toString(),
      scheduleRoom: (json['scheduleRoom'] ?? '').toString(),
      courseDescription: (json['courseDescription'] ?? '').toString(),
      courseObjectives: (json['courseObjectives'] ?? '').toString(),
      programOutcomes: pos.take(6).toList(),
      preparedBy: (json['preparedBy'] ?? '').toString(),
      recommendingApproval: (json['recommendingApproval'] ?? 'Program Head').toString(),
      approvedBy: (json['approvedBy'] ?? 'DR. RON LOUIE LIM').toString(),
      cloMappings: _readRows(json['cloMappings']),
      courseOutline: _readRows(json['courseOutline']),
      summativeAlignments: _readRows(json['summativeAlignments']),
      requiredOutputs: _readRows(json['requiredOutputs']),
      learningPlan: _readRows(json['learningPlan']),
      requiredTextbooks: (json['requiredTextbooks'] ?? '').toString(),
      supplementaryResources:
          (json['supplementaryResources'] ?? defaultSupplementaryResources).toString(),
      courseRequirements: _readRows(json['courseRequirements']),
      classroomPolicies: (json['classroomPolicies'] ?? defaultClassroomPolicies).toString(),
      rubric: _readRows(json['rubric']),
    );
  }
}

class SyllabusVersion {
  final String id;
  final String subjectCode;
  final String courseId;
  final int versionNumber;
  final CourseSyllabus data;
  final String changeNote;
  final String updatedBy;
  final String updatedByRole; // 'program_head' | 'teacher' | 'super_admin'
  final DateTime createdAt;

  const SyllabusVersion({
    required this.id,
    required this.subjectCode,
    this.courseId = '',
    required this.versionNumber,
    required this.data,
    this.changeNote = '',
    this.updatedBy = '',
    this.updatedByRole = 'program_head',
    required this.createdAt,
  });

  String get versionLabel => 'v$versionNumber';

  factory SyllabusVersion.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final dataMap = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};
    return SyllabusVersion(
      id: (json['id'] ?? '').toString(),
      subjectCode: (json['subject_code'] ?? json['subjectCode'] ?? '').toString().toUpperCase(),
      courseId: (json['course_id'] ?? json['courseId'] ?? '').toString(),
      versionNumber: (json['version_number'] ?? json['versionNumber'] as num? ?? 1).toInt(),
      data: CourseSyllabus.fromJson(dataMap),
      changeNote: (json['change_note'] ?? json['changeNote'] ?? '').toString(),
      updatedBy: (json['updated_by'] ?? json['updatedBy'] ?? '').toString(),
      updatedByRole: (json['updated_by_role'] ?? json['updatedByRole'] ?? 'program_head').toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}
