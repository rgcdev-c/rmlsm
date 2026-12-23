import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../utils/date_format.dart';
import 'package:url_launcher/url_launcher.dart';

class ActivityAssignmentOverride {
  List<String> targetSectionIds; // e.g. ['everyone'] or specific section IDs
  DateTime? dueDateTime;
  DateTime? availableFrom;
  DateTime? until;

  ActivityAssignmentOverride({
    required this.targetSectionIds,
    this.dueDateTime,
    this.availableFrom,
    this.until,
  });
}

class ActivitiesView extends StatefulWidget {
  final AppStateController state;

  const ActivitiesView({Key? key, required this.state}) : super(key: key);

  @override
  State<ActivitiesView> createState() => _ActivitiesViewState();
}

class _ActivitiesViewState extends State<ActivitiesView> {
  // Navigation View modes: 'list' | 'create' | 'detail'
  String _currentMode = 'list';
  Activity? _selectedActivity;
  Activity? _editingActivityBase;

  // Creation Form state controllers
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _hpsController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();

  static const _activityTypes = [
    'Quiz',
    'Assignment',
    'Recitation',
    'Project',
    'Attendance-based activity',
    'Prelim Exam',
    'Midterm Exam',
    'Final Exam',
    'Custom activity',
  ];
  String _selectedType = 'Quiz';
  String _selectedCategory = 'Quizzes';
  String _selectedPeriod = 'Midterm';
  bool _syncGradebook = true;

  /// Posting mode: 'now' (publish immediately), 'schedule' (auto-post at
  /// [_scheduledPublishAt]), or 'draft' (hidden until manually published).
  String _publishMode = 'now';
  DateTime? _scheduledPublishAt;
  bool _studentSubmissions = true;
  bool _linkOnlySubmission = false;
  bool _linksOnlySubmission = false;
  List<QuizQuestion> _quizQuestions = []; // Quiz questions builder state
  int? _timeLimitMinutes; // Optional per-attempt quiz timer
  bool _shuffleQuestions = false; // Per-student deterministic shuffle
  int _createStep = 0; // 0: Details & Lesson, 1: Schedule & Options, 2: Questions
  String? _linkedLessonId;
  bool _isLabActivity = false;

  List<ActivityAssignmentOverride> _assignments = [];

  // Manual Grading panel text controllers
  final Map<String, TextEditingController> _gradeControllers = {};

  @override
  void initState() {
    super.initState();
    final pendingId = widget.state.pendingActivityId;
    if (pendingId != null) {
      widget.state.pendingActivityId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final idx = widget.state.activities.indexWhere((a) => a.id == pendingId);
        if (idx != -1 && mounted) _openActivityDetail(widget.state.activities[idx]);
      });
    }
    _assignments = [
      ActivityAssignmentOverride(
        targetSectionIds: ['everyone'],
        dueDateTime: DateTime.now().add(const Duration(days: 1)),
      )
    ];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _hpsController.dispose();
    _instructionsController.dispose();
    _disposeGradeControllers();
    super.dispose();
  }

  void _disposeGradeControllers() {
    _gradeControllers.values.forEach((ctrl) => ctrl.dispose());
    _gradeControllers.clear();
  }

  void _openActivityDetail(Activity activity) {
    setState(() {
      _selectedActivity = activity;
      _currentMode = 'detail';

      // Initialize score text controllers for each student
      _disposeGradeControllers();
      for (var student in widget.state.students) {
        final scoreMatch = widget.state.scores.firstWhere(
          (sc) => sc.studentId == student.studentId && sc.activityId == activity.id,
          orElse: () => GradeRecord(studentId: student.studentId, activityId: activity.id, rawScore: 0.0),
        );
        // Clean double decimal formatting (e.g. 45.0 -> 45)
        final val = scoreMatch.rawScore % 1 == 0
            ? scoreMatch.rawScore.toInt().toString()
            : scoreMatch.rawScore.toString();
        _gradeControllers[student.studentId] = TextEditingController(text: val);
      }
    });
  }

  void _confirmDeleteActivity(Activity activity) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Delete Activity',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          content: Text(
            'Delete "${activity.title}"? This removes the activity and its posted grades from every section it was assigned to. This cannot be undone.',
            style: GoogleFonts.inter(color: const Color(0xFF475569)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text('Cancel', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: const Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                // Activities are posted one copy per section; delete the whole set
                // from every section, not just the copy open in this detail view.
                final baseId = _extractBaseId(activity.id);
                final copies = widget.state.allActivities
                    .where((a) => _extractBaseId(a.id) == baseId)
                    .toList();
                for (final copy in copies) {
                  await widget.state.deleteActivity(copy.id);
                }
                if (!mounted) return;
                setState(() {
                  _selectedActivity = null;
                  _currentMode = 'list';
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Activity deleted.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text('Delete', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  String _extractBaseId(String id) {
    if (id.startsWith('act_')) {
      final parts = id.split('_');
      if (parts.length >= 3) {
        return '${parts[0]}_${parts[1]}';
      }
    }
    return id;
  }

  void _startEditActivity(Activity activity) {
    setState(() {
      _editingActivityBase = activity;
      _currentMode = 'create';
      _createStep = 0;
      _isLabActivity = activity.isLabActivity;
      final linked = widget.state.lessons.where((l) => l.linkedActivityIds.contains(activity.id));
      _linkedLessonId = linked.isNotEmpty ? linked.first.id : null;
      _titleController.text = activity.title.contains(': ')
          ? activity.title.substring(activity.title.indexOf(': ') + 2)
          : activity.title;
      _hpsController.text = activity.hps.toInt().toString();
      _instructionsController.text = activity.instructions;

      final cleanType = activity.activityType.replaceFirst(RegExp(r'^LAB:\s*', caseSensitive: false), '');
      if (cleanType.isNotEmpty) {
        _selectedType = cleanType;
      } else if (activity.title.startsWith('Quiz:')) {
        _selectedType = 'Quiz';
      } else if (activity.title.startsWith('Assignment:')) {
        _selectedType = 'Assignment';
      } else if (activity.title.startsWith('Recitation:')) {
        _selectedType = 'Recitation';
      } else if (activity.title.startsWith('Project:')) {
        _selectedType = 'Project';
      } else if (activity.title.startsWith('Attendance-based activity:')) {
        _selectedType = 'Attendance-based activity';
      } else if (activity.title.startsWith('Prelim Exam:')) {
        _selectedType = 'Prelim Exam';
      } else if (activity.title.startsWith('Midterm Exam:')) {
        _selectedType = 'Midterm Exam';
      } else if (activity.title.startsWith('Final Exam:')) {
        _selectedType = 'Final Exam';
      } else {
        _selectedType = 'Custom activity';
      }
      // Activities saved before Discussion was removed open as a custom activity.
      if (!_activityTypes.contains(_selectedType)) _selectedType = 'Custom activity';

      _selectedCategory = activity.categoryName;
      _selectedPeriod = activity.period == GradingPeriod.midterm
          ? 'Midterm'
          : activity.period == GradingPeriod.finalPeriod
              ? 'FinalPeriod'
              : 'Prelim';

      _quizQuestions = List.from(activity.questions);
      _timeLimitMinutes = activity.timeLimitMinutes;
      _shuffleQuestions = activity.shuffleQuestions;
      _syncGradebook = activity.isLinkedToGradebook;
      _studentSubmissions = activity.allowOnlineSubmission;
      _linkOnlySubmission = activity.linkOnlySubmission;
      _linksOnlySubmission = activity.linksOnlySubmission;
      if (!activity.isPublished) {
        _publishMode = 'draft';
        _scheduledPublishAt = null;
      } else if (activity.isScheduled) {
        _publishMode = 'schedule';
        _scheduledPublishAt = DateTime.tryParse(activity.publishAt!);
      } else {
        _publishMode = 'now';
        _scheduledPublishAt = null;
      }

      // Editing a section's activity stays scoped and locked to that specific section.
      _assignments = [
        ActivityAssignmentOverride(
          targetSectionIds: [activity.sectionId],
          dueDateTime: DateTime.tryParse(activity.date),
          availableFrom: activity.availableFrom != null ? DateTime.tryParse(activity.availableFrom!) : null,
          until: activity.until != null ? DateTime.tryParse(activity.until!) : null,
        ),
      ];
    });
  }

  void _showStudentWork(Student student, Activity activity, List<String> files) {
    final commentCtrl = TextEditingController();
    final comments = widget.state.scores
        .where((s) => s.studentId == student.studentId && s.activityId == activity.id)
        .expand((s) => s.answers)
        .where((a) => a.questionId == kCommentQuestionId)
        .toList();
    Future<void> open(String raw) async {
      final uri = Uri.tryParse(raw.trim());
      var opened = false;
      try {
        opened = uri != null &&
            uri.hasScheme &&
            await canLaunchUrl(uri) &&
            await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!opened && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not open: $raw')));
      }
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${student.name} · ${activity.title}',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (files.isEmpty)
                Text(
                  'Turned in through the linked form — no attachments.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                ),
              for (final item in files)
                InkWell(
                  onTap: () => open(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(item.startsWith('http') ? Icons.link : Icons.attach_file,
                            size: 16, color: const Color(0xFF9E0B0F)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.split('/').last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF9E0B0F),
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (comments.isNotEmpty) ...[
                const Divider(height: 20),
                for (final c in comments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.mode_comment_outlined, size: 14, color: Color(0xFFB45309)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            c.answerText,
                            style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF334155)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const Divider(height: 20),
              TextField(
                controller: commentCtrl,
                minLines: 1,
                maxLines: 3,
                style: GoogleFonts.inter(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Comment on this submission…',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              final text = commentCtrl.text.trim();
              if (text.isEmpty) return;
              widget.state.addSubmissionComment(student.studentId, activity.id, text);
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Comment sent — the student sees it in their notifications.')),
              );
            },
            child: const Text('Send comment'),
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    ).then((_) => commentCtrl.dispose());
  }

  double _calculateTotalPoints() {
    double total = 0.0;
    for (var q in _quizQuestions) {
      total += q.points;
    }
    return total;
  }

  void _updateQuizHps() {
    if (_quizQuestions.isNotEmpty) {
      _hpsController.text = _calculateTotalPoints().toString();
    }
  }

  /// Resolves the grading category an activity type should feed by default.
  ///
  /// The category must exist in the grading template, otherwise the activity
  /// would land in a column group the gradebook never reads. When no sensible
  /// match exists the teacher is left to pick one explicitly.
  String _defaultCategoryFor(String type) {
    final available = widget.state
        .templateForSubject(widget.state.activeCourse.subject, isLab: _isLabActivity)
        .map((c) => c.name)
        .toSet()
        .toList();

    String? pick(List<String> preferred) {
      for (final want in preferred) {
        for (final have in available) {
          if (have.toLowerCase() == want.toLowerCase()) return have;
        }
      }
      return null;
    }

    switch (type) {
      case 'Prelim Exam':
        return pick(['Prelim Exam']) ?? 'Prelim Exam';
      case 'Midterm Exam':
        return pick(['Midterm Exam']) ?? 'Midterm Exam';
      case 'Final Exam':
        return pick(['Final Exam']) ?? 'Final Exam';
      case 'Quiz':
        return pick(['Quizzes', 'Quiz']) ?? _firstClassStanding(available);
      case 'Assignment':
        return pick(['Assignments', 'Assignment']) ?? _firstClassStanding(available);
      case 'Recitation':
        return pick(['Recitations', 'Recitation', 'Participation']) ??
            _firstClassStanding(available);
      case 'Project':
        return pick(['Projects', 'Project']) ?? _firstClassStanding(available);
      case 'Attendance-based activity':
        return pick(['Attendance']) ?? 'Attendance';
      default:
        return _firstClassStanding(available);
    }
  }

  String _firstClassStanding(List<String> available) {
    for (final name in available) {
      if (!isExamCategory(name)) return name;
    }
    return available.isNotEmpty ? available.first : 'Quizzes';
  }

  // Dynamic Type Rules Handler
  void _onTypeChanged(String? type) {
    if (type == null) return;
    setState(() {
      _selectedType = type;
      _selectedCategory = _defaultCategoryFor(type);

      // Examinations are anchored to the period sheet they are computed on.
      // The Prelim Exam is a column of the Midterm sheet, exactly as it is in
      // GRADESHEET TEMPLATE.xlsx — it is not a sheet of its own.
      if (type == 'Prelim Exam' || type == 'Midterm Exam') {
        _selectedPeriod = 'Midterm';
      } else if (type == 'Final Exam') {
        _selectedPeriod = 'FinalPeriod';
      }

      if (type == 'Quiz') _updateQuizHps();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topLeft,
        fit: StackFit.expand,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      child: _renderModeViewport(),
    );
  }

  Widget _renderModeViewport() {
    // Switching sections drops the open copy (each section has its own id);
    // without this the grading panel keeps stale controllers for the old
    // section's students and the whole view fails to build.
    final selected = _selectedActivity;
    if (selected != null &&
        (selected.id.startsWith('att_') ||
            !widget.state.activities.any((a) => a.id == selected.id))) {
      _selectedActivity = null;
      _currentMode = 'list';
    }
    switch (_currentMode) {
      case 'create':
        return _buildCreateFormView();
      case 'detail':
        return _buildDetailView();
      case 'list':
      default:
        return _buildListView();
    }
  }

  // ==========================================
  // TAB 1: ACTIVITY LIST LEDGER
  // ==========================================
  Widget _buildListView() {
    final activitiesList =
        widget.state.activities.where((a) => !a.id.startsWith('att_')).toList();

    return SingleChildScrollView(
      key: const ValueKey('list'),
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 640 ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header cockpit
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Subject Hub Ledger • ${widget.state.activeSubjectCode}',
                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Syllabus & Graded Activities',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: MediaQuery.sizeOf(context).width < 640 ? 22 : 28,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              if (widget.state.isReadOnlyMonitor)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Text(
                    'Program Head · Read-Only Monitor',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF92400E),
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => widget.state.navigateTo('submission-checking'),
                      icon: const Icon(Icons.grading_outlined, size: 16),
                      label: const Text('Check Submissions'),
                    ),
                    ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _currentMode = 'create';
                    _createStep = 0;
                    _linkedLessonId = null;
                    _isLabActivity = false;
                    _editingActivityBase = null;
                    _titleController.clear();
                    _hpsController.clear();
                    _instructionsController.clear();
                    _selectedType = 'Quiz';
                    _selectedCategory = _defaultCategoryFor('Quiz');
                    _selectedPeriod = 'Midterm';
                    _quizQuestions = [];
                    _timeLimitMinutes = null;
                    _shuffleQuestions = false;
                    _syncGradebook = true;
                    _studentSubmissions = true;
                    _linkOnlySubmission = false;
                    _linksOnlySubmission = false;
                    _publishMode = 'now';
                    _scheduledPublishAt = null;
                    _assignments = [
                      ActivityAssignmentOverride(
                        targetSectionIds: ['everyone'],
                        dueDateTime: DateTime.now().add(const Duration(days: 1)),
                      )
                    ];
                  });
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create Activity / Quiz'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  backgroundColor: const Color(0xFF9E0B0F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () {
                  final course = widget.state.activeCourse;
                  final uri = Uri.https('grcexam.page.gd', '/professor/add_exam', {
                    if (course.subject.isNotEmpty) 'subject': course.subject,
                    if (course.section.isNotEmpty) 'section': course.section,
                    'category': 'quiz',
                  });
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Quiz / Exam in GRCExam'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  foregroundColor: const Color(0xFF9E0B0F),
                  side: const BorderSide(color: Color(0xFF9E0B0F)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
                    ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Search, Status aggregates and mapping notes
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Color(0xFF0F172A), size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Each activity automatically allocates dedicated columns inside the institutional Excel grade sheet. Manual grades entered here immediately sync to computed standing sheets.',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: const Color(0xFF334155),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Datagrid List
          if (activitiesList.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 60.0),
                child: Column(
                  children: [
                    const Icon(Icons.folder_open, size: 48, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 12),
                    Text(
                      'No graded activities found in course syllabus.',
                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activitiesList.length,
              itemBuilder: (context, index) {
                final activity = activitiesList[index];
                final typeColor = _getActivityColor(activity.title);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.01),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Builder(
                    builder: (context) {
                      final isMobile = MediaQuery.sizeOf(context).width < 640;
                      final iconBox = Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: typeColor.withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _getActivityIcon(activity.title),
                          color: typeColor,
                          size: 22,
                        ),
                      );
                      final infoColumn = Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  activity.title,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    activity.period.name.toUpperCase(),
                                    style: GoogleFonts.inter(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                if (activity.isScheduled)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDBEAFE),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'SCHEDULED · ${formatRawDateTime(activity.publishAt!)}',
                                      style: GoogleFonts.inter(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1E40AF),
                                      ),
                                    ),
                                  )
                                else if (!activity.isPublished)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'DRAFT',
                                      style: GoogleFonts.inter(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF92400E),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              runSpacing: 2,
                              children: [
                                Text(
                                  'Category: ${activity.categoryName}',
                                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                ),
                                Text(
                                  '•  Due: ${formatRawDateTime(activity.date)}',
                                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                      final hpsColumn = Column(
                        crossAxisAlignment: isMobile ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${activity.hps.toInt()} PTS',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF059669),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Excel Synced',
                                style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF059669), fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      );
                      final actionButton = ElevatedButton.icon(
                        onPressed: () => _openActivityDetail(activity),
                        icon: Icon(
                          widget.state.isReadOnlyMonitor ? Icons.visibility_outlined : Icons.edit_calendar,
                          size: 14,
                        ),
                        label: Text(widget.state.isReadOnlyMonitor ? 'View Details' : 'Evaluate & Grade'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      );

                      if (isMobile) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                iconBox,
                                const SizedBox(width: 14),
                                infoColumn,
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                hpsColumn,
                                actionButton,
                              ],
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          iconBox,
                          const SizedBox(width: 18),
                          infoColumn,
                          hpsColumn,
                          const SizedBox(width: 28),
                          actionButton,
                        ],
                      );
                    },
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: DETAILED VIEW & SPLIT SCORING PANELS
  // ==========================================
  Widget _buildDetailView() {
    final activity = _selectedActivity!;
    final typeColor = _getActivityColor(activity.title);

    return SingleChildScrollView(
      key: const ValueKey('detail'),
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back Action Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _currentMode = 'list'),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Back to Activities Ledger'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF475569),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                  if (!widget.state.isReadOnlyMonitor) ...[
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => _startEditActivity(activity),
                      icon: const Icon(Icons.edit, size: 16, color: Color(0xFF9E0B0F)),
                      label: Text(
                        'Edit Settings',
                        style: GoogleFonts.inter(color: const Color(0xFF9E0B0F), fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF9E0B0F)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => _confirmDeleteActivity(activity),
                      icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                      label: Text(
                        'Delete',
                        style: GoogleFonts.inter(color: Colors.redAccent, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ],
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_sync, color: Color(0xFF059669), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Connected to Excel Cell Ledger',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF059669)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 950;

              final detailsColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Main Activity Info Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: typeColor.withOpacity(0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(_getActivityIcon(activity.title), color: typeColor, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              activity.categoryName.toUpperCase(),
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: typeColor,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          activity.title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 20,
                          runSpacing: 8,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.event, size: 14, color: Color(0xFF64748B)),
                                const SizedBox(width: 6),
                                Text('Due: ${formatRawDateTime(activity.date)}', style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B))),
                              ],
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_outline, size: 14, color: Color(0xFF64748B)),
                                const SizedBox(width: 6),
                                Text('HPS Limit: ${activity.hps.toInt()} PTS', style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B))),
                              ],
                            ),
                            if (activity.isScheduled)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.schedule_send, size: 14, color: Color(0xFF1D4ED8)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Posts on: ${formatRawDateTime(activity.publishAt!)}',
                                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF1D4ED8)),
                                  ),
                                ],
                              )
                            else if (!activity.isPublished)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.edit_note, size: 16, color: Color(0xFFB45309)),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Draft (Hidden from students)',
                                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFFB45309)),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const Divider(height: 32, color: Color(0xFFE2E8F0)),
                        Text(
                          'Instructions / Description',
                          style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          activity.instructions.isNotEmpty
                              ? activity.instructions
                              : 'No instruction guidelines were provided for this activity. Standard grading criteria are applied.',
                          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), height: 1.5),
                        ),
                        if (activity.questions.isNotEmpty) ...[
                          const Divider(height: 32, color: Color(0xFFE2E8F0)),
                          Text(
                            'Quiz Questions (${activity.questions.length} items)',
                            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 12),
                          ...activity.questions.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final q = entry.value;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Q${idx + 1} • ${q.type.replaceAll('_', ' ').toUpperCase()}',
                                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF9E0B0F)),
                                      ),
                                      Text(
                                        '${q.points.toInt()} PTS',
                                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    q.questionText,
                                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A), fontWeight: FontWeight.w500),
                                  ),
                                  if (q.type == 'multiple_choice' && q.options.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Options: ${q.options.join(', ')}',
                                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                  if (q.type != 'essay' && q.correctAnswer.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Correct Answer Key: ${q.correctAnswer}',
                                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF059669), fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }).toList(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Dynamic Visual Mapping Panel
                  _buildVisualMappingPanel(activity),
                ],
              );

              String? submittedAtFor(Student st) {
                final i = widget.state.scores.indexWhere(
                    (sc) => sc.studentId == st.studentId && sc.activityId == activity.id);
                if (i == -1) return null;
                for (final a in widget.state.scores[i].answers) {
                  if (a.questionId == kAttachmentQuestionId || a.questionId == kTurnInMarkerId) {
                    return a.submittedAt;
                  }
                }
                return null;
              }

              final gradingStudents = widget.state.students;

              final gradedCount = widget.state.students.where((st) {
                final i = widget.state.scores.indexWhere(
                    (s) => s.studentId == st.studentId && s.activityId == activity.id);
                return i != -1 && widget.state.scores[i].rawScore > 0;
              }).length;

              final gradingColumn = Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manual Grading Panel',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Encode raw marks out of ${activity.hps.toInt()} HPS.',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$gradedCount of ${widget.state.students.length} graded'
                      ' · ${widget.state.students.where((st) {
                        final i = widget.state.scores.indexWhere(
                            (s) => s.studentId == st.studentId && s.activityId == activity.id);
                        return i != -1 &&
                            widget.state.scores[i].answers.any((a) =>
                                a.questionId == kAttachmentQuestionId ||
                                a.questionId == kTurnInMarkerId);
                      }).length} of ${widget.state.students.length} turned in',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF059669), fontWeight: FontWeight.w600),
                    ),
                    const Divider(height: 24, color: Color(0xFFE2E8F0)),

                    // Editable List
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: gradingStudents.length,
                      itemBuilder: (context, idx) {
                        final student = gradingStudents[idx];
                        final ctrl = _gradeControllers[student.studentId];
                        final recIdx = widget.state.scores.indexWhere(
                            (sc) => sc.studentId == student.studentId && sc.activityId == activity.id);
                        final files = recIdx == -1
                            ? const <String>[]
                            : widget.state.scores[recIdx].answers
                                .where((a) => a.questionId == kAttachmentQuestionId)
                                .map((a) => a.answerText)
                                .toList();
                        final submittedAt = submittedAtFor(student);
                        final markerTurnedIn = recIdx != -1 &&
                            widget.state.scores[recIdx].answers
                                .any((a) => a.questionId == kTurnInMarkerId);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10.0),
                          child: Row(
                            children: [
                              // Student Name Avatar
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: const Color(0xFFEEF2F6),
                                child: Text(
                                  student.name.isNotEmpty ? student.name[0] : '?',
                                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                ),
                              ),
                              const SizedBox(width: 12),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      student.name,
                                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                    ),
                                    Text(
                                      student.studentId,
                                      style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B)),
                                    ),
                                    if (submittedAt != null)
                                      Text(
                                        'Turned in ${formatRawDateTime(submittedAt)}',
                                        style: GoogleFonts.inter(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF15803D)),
                                      ),
                                  ],
                                ),
                              ),

                              if (files.isNotEmpty || markerTurnedIn)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    onTap: () => _showStudentWork(student, activity, files),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Turned in',
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF15803D),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Form input and instant percentage display
                              ListenableBuilder(
                                listenable: ctrl!,
                                builder: (context, child) {
                                  final double val = double.tryParse(ctrl.text) ?? -1.0;
                                  final bool exceeds = val > activity.hps;
                                  final bool invalid = val < 0;

                                  String pct = '';
                                  Color pctColor = const Color(0xFF64748B);
                                  if (val >= 0 && !exceeds) {
                                    final double ratio = (val / activity.hps) * 100;
                                    pct = '${ratio.toStringAsFixed(1)}%';
                                    pctColor = ratio >= 70.0 ? const Color(0xFF059669) : const Color(0xFFEF4444);
                                  }

                                  return Row(
                                    children: [
                                      if (pct.isNotEmpty)
                                        Container(
                                          margin: const EdgeInsets.only(right: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: pctColor.withOpacity(0.08),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            pct,
                                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: pctColor),
                                          ),
                                        ),
                                      SizedBox(
                                        width: 80,
                                        child: TextFormField(
                                          controller: ctrl,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold),
                                          decoration: InputDecoration(
                                            suffixText: '/${activity.hps.toInt()}',
                                            suffixStyle: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF94A3B8)),
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            errorText: exceeds
                                                ? 'HPS Max!'
                                                : invalid
                                                    ? 'Invalid'
                                                    : null,
                                            errorStyle: GoogleFonts.inter(fontSize: 9),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(6),
                                              borderSide: BorderSide(color: exceeds || invalid ? Colors.red : const Color(0xFF059669)),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(6),
                                              borderSide: BorderSide(color: exceeds || invalid ? Colors.red : const Color(0xFFE2E8F0)),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          // Validate all inputs before saving
                          bool hasError = false;
                          _gradeControllers.forEach((studId, ctrl) {
                            final double val = double.tryParse(ctrl.text) ?? -1;
                            if (val < 0 || val > activity.hps) {
                              hasError = true;
                            }
                          });

                          if (hasError) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Cannot sync! Some scores exceed HPS limits or contain invalid values.'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }

                          // Save and Auto-Sync
                          _gradeControllers.forEach((studId, ctrl) {
                            final score = double.parse(ctrl.text);
                            widget.state.saveStudentScore(studId, activity.id, score);
                          });

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Raw scores successfully verified and written to spreadsheet ledger!'),
                              backgroundColor: Color(0xFF059669),
                            ),
                          );

                          setState(() => _currentMode = 'list');
                        },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          backgroundColor: const Color(0xFF9E0B0F),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Save & Publish to Excel Sheet'),
                      ),
                    ),
                  ],
                ),
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: detailsColumn),
                    const SizedBox(width: 24),
                    Expanded(flex: 2, child: gradingColumn),
                  ],
                );
              } else {
                return Column(
                  children: [
                    detailsColumn,
                    const SizedBox(height: 24),
                    gradingColumn,
                  ],
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVisualMappingPanel(Activity activity) {
    // Read category weight
    final catMatch = widget.state.categories.firstWhere(
      (c) => c.name == activity.categoryName,
      orElse: () => GradingCategory(name: activity.categoryName, weight: 0.20, period: GradingPeriod.midterm),
    );
    final weightPct = '${(catMatch.weight * 100).toInt()}%';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Visual Columns Mapping Flow',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Visual chart showing how student scores feed weighted categories into final terms.',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 28),

          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 600;

              final step1 = _buildMappingStepCard(
                'Source Entry',
                'Raw Marks / HPS',
                '${activity.title} (${activity.hps.toInt()} PTS)',
                const Color(0xFF9E0B0F),
              );

              final step2 = _buildMappingStepCard(
                'Sheet Target',
                'Category Array',
                activity.categoryName,
                const Color(0xFF2563EB),
              );

              final step3 = _buildMappingStepCard(
                'Formula Multiplier',
                'Weighted Factor',
                weightPct,
                const Color(0xFF7C3AED),
              );

              final step4 = _buildMappingStepCard(
                'Aggregate Record',
                'Final Ledger Period',
                activity.period.name.toUpperCase(),
                const Color(0xFFEA580C),
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: step1),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                    ),
                    Expanded(child: step2),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                    ),
                    Expanded(child: step3),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4.0),
                      child: Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                    ),
                    Expanded(child: step4),
                  ],
                );
              } else {
                return Column(
                  children: [
                    step1,
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Icon(Icons.keyboard_arrow_down, color: Color(0xFF94A3B8)),
                    ),
                    step2,
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Icon(Icons.keyboard_arrow_down, color: Color(0xFF94A3B8)),
                    ),
                    step3,
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Icon(Icons.keyboard_arrow_down, color: Color(0xFF94A3B8)),
                    ),
                    step4,
                  ],
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMappingStepCard(String phase, String label, String value, Color borderAccent) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        // Non-uniform border colours are only allowed without a radius.
        border: Border(
          top: BorderSide(color: borderAccent, width: 4),
          left: const BorderSide(color: Color(0xFFE2E8F0)),
          right: const BorderSide(color: Color(0xFFE2E8F0)),
          bottom: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            phase,
            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 3: ADAPTIVE CREATION FORM VIEW
  // ==========================================
  Widget _buildCreateFormView() {
    const steps = ['1. Details & Lesson', '2. Schedule & Options', '3. Questions'];
    final safeStep = _createStep.clamp(0, steps.length - 1);
    final isLastStep = safeStep == steps.length - 1;
    final courseLessons = widget.state.lessons;

    return SingleChildScrollView(
      key: const ValueKey('create'),
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back Action Bar
          OutlinedButton.icon(
            onPressed: () => setState(() => _currentMode = 'list'),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Back'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 20),

          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 820),
              padding: const EdgeInsets.all(28.0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _editingActivityBase != null ? 'Edit Classwork / Quiz' : 'New Classwork / Quiz',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Step ${safeStep + 1} of ${steps.length}',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF9E0B0F),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (safeStep + 1) / steps.length,
                        minHeight: 6,
                        color: const Color(0xFF9E0B0F),
                        backgroundColor: const Color(0xFFE2E8F0),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < steps.length; i++)
                          ChoiceChip(
                            label: Text(steps[i]),
                            selected: safeStep == i,
                            showCheckmark: false,
                            selectedColor: const Color(0xFFFEF2F2),
                            labelStyle: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: safeStep == i ? FontWeight.w700 : FontWeight.w500,
                              color: safeStep == i
                                  ? const Color(0xFF9E0B0F)
                                  : const Color(0xFF64748B),
                            ),
                            onSelected: (_) {
                              if (i > 0 && _titleController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Enter a title first before moving to the next step.'),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                                return;
                              }
                              setState(() => _createStep = i);
                            },
                          ),
                      ],
                    ),
                    const Divider(height: 32, color: Color(0xFFE2E8F0)),

                    if (safeStep == 0) ...[
                    if (widget.state.activeCourse.schedule.contains('LAB:')) ...[
                      _buildInputLabel('Applies To *'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final entry in [('LEC (Lecture)', false), ('LAB (Laboratory)', true)])
                            ChoiceChip(
                              label: Text(entry.$1),
                              selected: _isLabActivity == entry.$2,
                              showCheckmark: false,
                              selectedColor: entry.$2
                                  ? const Color(0xFFE0E7FF)
                                  : const Color(0xFFFEF2F2),
                              labelStyle: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _isLabActivity == entry.$2
                                    ? (entry.$2 ? const Color(0xFF3730A3) : const Color(0xFF9E0B0F))
                                    : const Color(0xFF64748B),
                              ),
                              onSelected: (_) => setState(() {
                                _isLabActivity = entry.$2;
                                _selectedCategory = _defaultCategoryFor(_selectedType);
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    // Activity Type Selector
                    _buildInputLabel('Activity Type *'),
                    const SizedBox(height: 6),
                    _buildDropdownField(
                      _selectedType,
                      _activityTypes,
                      _onTypeChanged,
                    ),
                    const SizedBox(height: 20),

                    // Title Input
                    _buildInputLabel('Activity / Assessment Title *'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _titleController,
                      style: GoogleFonts.inter(fontSize: 14),
                      decoration: _buildInputDecoration(
                        _selectedType.contains('Exam')
                            ? 'e.g. ${widget.state.activeSubjectCode} ${_selectedType}'
                            : 'e.g. Discrete Quiz 3: Formal Relations',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Title is required';
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Adaptable Locked Form fields and inputs
                    LayoutBuilder(
                      builder: (context, constraints) {
                        bool isWide = constraints.maxWidth > 550;

                        // Highest Possible Score (HPS) field
                        final fieldHps = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInputLabel('Highest Possible Score (HPS) *'),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _hpsController,
                              keyboardType: TextInputType.number,
                              style: GoogleFonts.inter(fontSize: 14),
                              readOnly: _selectedType == 'Quiz',
                              decoration: _buildInputDecoration(
                                _selectedType == 'Quiz'
                                    ? 'Auto-computed from questions'
                                    : 'e.g. 50 or 100',
                              ).copyWith(
                                fillColor: _selectedType == 'Quiz' ? const Color(0xFFF1F5F9) : null,
                                filled: _selectedType == 'Quiz',
                                suffixIcon: _selectedType == 'Quiz' ? const Icon(Icons.lock, size: 16, color: Color(0xFF64748B)) : null,
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'HPS is required';
                                final parsed = double.tryParse(value);
                                if (parsed == null || parsed <= 0) return 'Must be positive number';
                                return null;
                              },
                            ),
                          ],
                        );

                        // Category mapping dropdown
                        final bool lockCategory = _selectedType.contains('Exam') || _selectedType == 'Attendance-based activity';
                        final fieldCategory = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInputLabel('Target Gradebook Category *'),
                            const SizedBox(height: 6),
                            if (lockCategory)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.lock, size: 14, color: Color(0xFF64748B)),
                                    const SizedBox(width: 8),
                                    Text(
                                      _selectedCategory,
                                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              )
                            else
                              () {
                                final sheetCats = widget.state
                                    .templateForSubject(
                                      widget.state.activeCourse.subject,
                                      isLab: _isLabActivity,
                                    )
                                    .where((c) => !isExamCategory(c.name))
                                    .map((c) => c.name)
                                    .toSet()
                                    .toList();
                                final items = sheetCats.isNotEmpty ? sheetCats : [_selectedCategory];
                                final selected = items.contains(_selectedCategory)
                                    ? _selectedCategory
                                    : items.first;
                                return _buildDropdownField(
                                  selected,
                                  items,
                                  (val) => setState(() => _selectedCategory = val!),
                                );
                              }(),
                          ],
                        );

                        // Grading Period
                        final bool lockPeriod = _selectedType.contains('Exam');
                        final fieldPeriod = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInputLabel('Academic Grading Period *'),
                            const SizedBox(height: 6),
                            if (lockPeriod)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.lock, size: 14, color: Color(0xFF64748B)),
                                    const SizedBox(width: 8),
                                    Text(
                                      _selectedPeriod.toUpperCase(),
                                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              )
                            else
                              _buildDropdownField(
                                _selectedPeriod,
                                ['Prelim', 'Midterm', 'FinalPeriod'],
                                (val) => setState(() => _selectedPeriod = val!),
                              ),
                          ],
                        );

                        if (isWide) {
                          return Row(
                            children: [
                              Expanded(child: fieldHps),
                              const SizedBox(width: 16),
                              Expanded(child: fieldCategory),
                              const SizedBox(width: 16),
                              Expanded(child: fieldPeriod),
                            ],
                          );
                        } else {
                          return Column(
                            children: [
                              fieldHps,
                              const SizedBox(height: 20),
                              fieldCategory,
                              const SizedBox(height: 20),
                              fieldPeriod,
                            ],
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildInputLabel('Align to Posted Lesson (Optional)'),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String?>(
                      value: courseLessons.any((l) => l.id == _linkedLessonId)
                          ? _linkedLessonId
                          : null,
                      decoration: const InputDecoration(
                        hintText: 'Not linked to a specific lesson',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None (General classwork)'),
                        ),
                        ...courseLessons.map(
                          (l) => DropdownMenuItem<String?>(
                            value: l.id,
                            child: Text('${l.duration.isNotEmpty ? '${l.duration} · ' : ''}${l.title}'),
                          ),
                        ),
                      ],
                      onChanged: (val) => setState(() => _linkedLessonId = val),
                    ),
                    ],
                    if (safeStep == 1) ...[
                    _buildAssignmentOverridesSection(),
                    const SizedBox(height: 24),

                    // Info alerts based on selections
                    if (_selectedType == 'Attendance-based activity')
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning, color: Color(0xFFEF4444), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Attendance-based activities sync directly with global attendance log sheets.',
                                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF991B1B)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 20),

                    // Toggles
                    Row(
                      children: [
                        Checkbox(
                          value: _syncGradebook,
                          activeColor: const Color(0xFF9E0B0F),
                          onChanged: (val) => setState(() => _syncGradebook = val ?? true),
                        ),
                        Expanded(
                          child: Text(
                            'Automatically synchronize scores to connected Gradebook column',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Checkbox(
                          value: _studentSubmissions,
                          activeColor: const Color(0xFF9E0B0F),
                          onChanged: (val) => setState(() => _studentSubmissions = val ?? true),
                        ),
                        Expanded(
                          child: Text(
                            'Enable online student submission uploads',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ),
                    if (_studentSubmissions) ...[
                      Row(
                        children: [
                          Checkbox(
                            value: _linkOnlySubmission,
                            activeColor: const Color(0xFF9E0B0F),
                            onChanged: (val) => setState(() {
                              _linkOnlySubmission = val ?? false;
                              if (_linkOnlySubmission) _linksOnlySubmission = false;
                            }),
                          ),
                          Expanded(
                            child: Text(
                              'Turn-in only — students complete the linked form and press Turn in (no file/link attachments)',
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _linksOnlySubmission,
                            activeColor: const Color(0xFF9E0B0F),
                            onChanged: (val) => setState(() {
                              _linksOnlySubmission = val ?? false;
                              if (_linksOnlySubmission) _linkOnlySubmission = false;
                            }),
                          ),
                          Expanded(
                            child: Text(
                              'Links only — students paste a link instead of uploading files',
                              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_selectedType == 'Quiz') ...[
                      Row(
                        children: [
                          SizedBox(
                            width: 150,
                            child: TextFormField(
                              // Recreate the field when the edited quiz changes.
                              key: ValueKey(_editingActivityBase?.id ?? 'new-quiz'),
                              initialValue: _timeLimitMinutes?.toString(),
                              keyboardType: TextInputType.number,
                              style: GoogleFonts.inter(fontSize: 13),
                              decoration: const InputDecoration(
                                labelText: 'Time limit (min)',
                                hintText: 'Untimed',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (v) {
                                final n = int.tryParse(v.trim());
                                setState(() =>
                                    _timeLimitMinutes = (n != null && n > 0) ? n : null);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Checkbox(
                            value: _shuffleQuestions,
                            activeColor: const Color(0xFF9E0B0F),
                            onChanged: (val) => setState(() => _shuffleQuestions = val ?? false),
                          ),
                          Expanded(
                            child: Text(
                              'Shuffle questions & choices per student',
                              style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 16),
                    _buildInputLabel('Post Schedule & Visibility'),                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opt in [
                          ('now', 'Publish Now', Icons.publish_rounded),
                          ('schedule', 'Schedule Post', Icons.schedule_send_rounded),
                          ('draft', 'Save as Draft', Icons.edit_note_rounded),
                        ])
                          ChoiceChip(
                            avatar: Icon(
                              opt.$3,
                              size: 15,
                              color: _publishMode == opt.$1
                                  ? const Color(0xFF9E0B0F)
                                  : const Color(0xFF64748B),
                            ),
                            label: Text(opt.$2),
                            selected: _publishMode == opt.$1,
                            showCheckmark: false,
                            selectedColor: const Color(0xFFFEF2F2),
                            labelStyle: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: _publishMode == opt.$1 ? FontWeight.w700 : FontWeight.w500,
                              color: _publishMode == opt.$1
                                  ? const Color(0xFF9E0B0F)
                                  : const Color(0xFF64748B),
                            ),
                            onSelected: (_) => setState(() {
                              _publishMode = opt.$1;
                              if (_publishMode == 'schedule' && _scheduledPublishAt == null) {
                                final tomorrow = DateTime.now().add(const Duration(days: 1));
                                _scheduledPublishAt = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 8, 0);
                              }
                            }),
                          ),
                      ],
                    ),
                    if (_publishMode == 'schedule') ...[
                      const SizedBox(height: 12),
                      _buildInputLabel('Scheduled Post Date & Time *'),
                      const SizedBox(height: 6),
                      _buildOverrideDatePicker(
                        'Select date & time to auto-publish',
                        _scheduledPublishAt,
                        (newDt) => setState(() => _scheduledPublishAt = newDt),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      _publishMode == 'now'
                          ? 'Publish now — visible to students immediately and counted in computed grades.'
                          : _publishMode == 'schedule'
                              ? 'Scheduled post — hidden from students and excluded from computed grades until the scheduled date & time.'
                              : 'Save as draft — hidden from students and excluded from computed grades.',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _publishMode == 'now'
                            ? const Color(0xFF475569)
                            : _publishMode == 'schedule'
                                ? const Color(0xFF1D4ED8)
                                : const Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Instructions / Syllabus Details
                    _buildInputLabel('Instructions / Syllabus Details'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _instructionsController,
                      maxLines: 4,
                      style: GoogleFonts.inter(fontSize: 14),
                      decoration: _buildInputDecoration('Describe instructions or reminders for students...'),
                    ),
                    ],
                    if (safeStep == 2) _buildQuizQuestionsBuilder(),
                    const SizedBox(height: 28),

                    // Step navigation & Publish buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            if (safeStep == 0) {
                              setState(() => _currentMode = 'list');
                            } else {
                              setState(() => _createStep = safeStep - 1);
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                            foregroundColor: const Color(0xFF475569),
                          ),
                          child: Text(safeStep == 0 ? 'Cancel' : 'Previous'),
                        ),
                        if (!isLastStep)
                          ElevatedButton.icon(
                            onPressed: () {
                              if (safeStep == 0 && _titleController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please enter a title before continuing.'),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                                return;
                              }
                              setState(() => _createStep = safeStep + 1);
                            },
                            icon: const Icon(Icons.arrow_forward, size: 16),
                            label: const Text('Next Step'),
                          )
                        else
                        ElevatedButton(
                          onPressed: () async {
                            if (_titleController.text.trim().isEmpty) {
                              setState(() => _createStep = 0);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter an activity title in Step 1.'),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                              return;
                            }
                            if (_formKey.currentState!.validate()) {
                              if (_selectedType == 'Quiz' && _quizQuestions.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Please add at least one question to the quiz.'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }

                              // Validate that each override group has at least one section and a due date
                              for (var i = 0; i < _assignments.length; i++) {
                                final override = _assignments[i];
                                if (override.targetSectionIds.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Please assign a target section to Override Group #${i + 1}.'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                  return;
                                }
                                if (override.dueDateTime == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Please select a Due Date for Override Group #${i + 1}.'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                  return;
                                }
                              }

                              if (_publishMode == 'schedule') {
                                if (_scheduledPublishAt == null) {
                                  setState(() => _createStep = 1);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Please select a Scheduled Post Date & Time.'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                  return;
                                }
                                if (!_scheduledPublishAt!.isAfter(DateTime.now())) {
                                  setState(() => _createStep = 1);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Scheduled post time must be in the future (or choose Publish Now).'),
                                      backgroundColor: Colors.orange,
                                    ),
                                  );
                                  return;
                                }
                              }

                              // HPS lives on an earlier step, so it is unmounted here and
                              // Form.validate() skips it; parse defensively instead of throwing.
                              final double? hps = double.tryParse(_hpsController.text.trim());
                              if (hps == null || hps <= 0) {
                                setState(() => _createStep = 0);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Enter a valid HPS in Details & Lesson.'),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                                return;
                              }
                              final GradingPeriod period = _selectedPeriod == 'Midterm'
                                  ? GradingPeriod.midterm
                                  : _selectedPeriod == 'FinalPeriod'
                                      ? GradingPeriod.finalPeriod
                                      : GradingPeriod.prelim;
                              final bool isPublished = _publishMode != 'draft';
                              final String? publishAtIso = _publishMode == 'schedule'
                                  ? _scheduledPublishAt!.toIso8601String()
                                  : null;

                              if (_editingActivityBase != null) {
                                // Update ONLY this section's activity so other sections' copies stay untouched.
                                final override = _assignments.first;
                                final editing = _editingActivityBase!;
                                final updatedAct = Activity(
                                  id: editing.id,
                                  title: '${_selectedType}: ${_titleController.text}',
                                  categoryName: _selectedCategory,
                                  hps: hps,
                                  date: override.dueDateTime!.toIso8601String(),
                                  period: period,
                                  sectionId: editing.sectionId,
                                  questions: _quizQuestions,
                                  availableFrom: override.availableFrom?.toIso8601String(),
                                  until: override.until?.toIso8601String(),
                                  publishAt: publishAtIso,
                                  instructions: _instructionsController.text.trim(),
                                  allowOnlineSubmission: _studentSubmissions,
                                  linkOnlySubmission: _linkOnlySubmission,
                                  linksOnlySubmission: _linksOnlySubmission,
                                  isLinkedToGradebook: _syncGradebook,
                                  isPublished: isPublished,
                                  activityType: _isLabActivity ? 'LAB: $_selectedType' : _selectedType,
                                  timeLimitMinutes: _selectedType == 'Quiz' ? _timeLimitMinutes : null,
                                  shuffleQuestions: _selectedType == 'Quiz' && _shuffleQuestions,
                                );
                                await widget.state.updateActivity(updatedAct);
                                if (_selectedActivity?.id == updatedAct.id) {
                                  _selectedActivity = updatedAct;
                                }

                                // Sync linked lesson strictly within this section without dropping other linked activities.
                                for (final lesson in widget.state.lessons) {
                                  final ids = lesson.linkedActivityIds;
                                  final has = ids.contains(editing.id);
                                  final want = lesson.id == _linkedLessonId;
                                  if (has && !want) {
                                    await widget.state.updateLesson(lesson.copyWith(
                                      relatedActivityIds: ids.where((id) => id != editing.id).toList(),
                                    ));
                                  } else if (!has && want) {
                                    await widget.state.updateLesson(lesson.copyWith(
                                      relatedActivityIds: [...ids, editing.id],
                                    ));
                                  }
                                }
                              } else {
                                final baseId = 'act_${DateTime.now().millisecondsSinceEpoch}';
                                final postedIds = <String>{};
                                final allSectionIds = widget.state.activeSubjectSections.map((s) => s.id).toList();

                                for (var override in _assignments) {
                                  final List<String> resolvedSectionIds = [];
                                  for (var secId in override.targetSectionIds) {
                                    if (secId == 'everyone') {
                                      resolvedSectionIds.addAll(allSectionIds);
                                    } else {
                                      resolvedSectionIds.add(secId);
                                    }
                                  }

                                  final uniqueSections = resolvedSectionIds.toSet().toList();
                                  for (var targetSecId in uniqueSections) {
                                    final String actId = '${baseId}_$targetSecId';
                                    final newAct = Activity(
                                      id: actId,
                                      title: '${_selectedType}: ${_titleController.text}',
                                      categoryName: _selectedCategory,
                                      hps: hps,
                                      date: override.dueDateTime!.toIso8601String(),
                                      period: period,
                                      sectionId: targetSecId,
                                      questions: _quizQuestions,
                                      availableFrom: override.availableFrom?.toIso8601String(),
                                      until: override.until?.toIso8601String(),
                                      publishAt: publishAtIso,
                                      instructions: _instructionsController.text.trim(),
                                      allowOnlineSubmission: _studentSubmissions,
                                      linkOnlySubmission: _linkOnlySubmission,
                                      linksOnlySubmission: _linksOnlySubmission,
                                      isLinkedToGradebook: _syncGradebook,
                                      isPublished: isPublished,
                                      activityType: _isLabActivity ? 'LAB: $_selectedType' : _selectedType,
                                      timeLimitMinutes: _selectedType == 'Quiz' ? _timeLimitMinutes : null,
                                      shuffleQuestions: _selectedType == 'Quiz' && _shuffleQuestions,
                                    );
                                    await widget.state.addActivity(newAct, targetSectionId: targetSecId);
                                    postedIds.add(actId);
                                  }
                                }

                                // Link chosen lesson (and its matching copies in other assigned sections)
                                // after the activity rows exist in Supabase so the FK constraint holds.
                                if (_linkedLessonId != null) {
                                  final lIdx = widget.state.lessons
                                      .indexWhere((l) => l.id == _linkedLessonId);
                                  if (lIdx != -1) {
                                    final chosen = widget.state.lessons[lIdx];
                                    final matchingLessons = widget.state.allLessons.where((l) {
                                      final actIdForSec = '${baseId}_${l.sectionId}';
                                      if (!postedIds.contains(actIdForSec)) return false;
                                      return l.id == chosen.id ||
                                          (l.title == chosen.title && l.duration == chosen.duration);
                                    }).toList();
                                    for (final lesson in matchingLessons) {
                                      final actId = '${baseId}_${lesson.sectionId}';
                                      final ids = lesson.linkedActivityIds;
                                      if (ids.contains(actId)) continue;
                                      await widget.state.updateLesson(
                                        lesson.copyWith(
                                          relatedActivityIds: [...ids, actId],
                                        ),
                                      );
                                    }
                                  }
                                }
                              }

                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(_editingActivityBase != null
                                      ? (_publishMode == 'schedule'
                                          ? 'Activity scheduled for ${formatDateTime(_scheduledPublishAt!)}!'
                                          : 'Activity updated!')
                                      : _publishMode == 'schedule'
                                          ? 'Activity scheduled for ${formatDateTime(_scheduledPublishAt!)}!'
                                          : _publishMode == 'now'
                                              ? 'Activity published!'
                                              : 'Draft saved!'),
                                  backgroundColor: const Color(0xFF059669),
                                ),
                              );

                              setState(() {
                                _createStep = 0;
                                _currentMode = 'list';
                              });
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Please complete the highlighted fields above.'),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            backgroundColor: const Color(0xFF9E0B0F),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text(_editingActivityBase != null
                              ? 'Save Changes'
                              : _publishMode == 'schedule'
                                  ? 'Schedule Activity'
                                  : _publishMode == 'now'
                                      ? 'Publish Activity'
                                      : 'Save as Draft'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // VIEW DESIGN SYSTEM HELPERS
  // ==========================================
  Widget _buildInputLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF475569),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF94A3B8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF9E0B0F), width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    );
  }

  Widget _buildDropdownField(String selectedValue, List<String> options, ValueChanged<String?> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedValue,
          isExpanded: true,
          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A), fontWeight: FontWeight.w500),
          icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF94A3B8)),
          onChanged: onChanged,
          items: options.map((opt) {
            return DropdownMenuItem<String>(
              value: opt,
              child: Text(opt),
            );
          }).toList(),
        ),
      ),
    );
  }

  Color _getActivityColor(String title) {
    final titleLower = title.toLowerCase();
    if (titleLower.contains('quiz')) return const Color(0xFF9E0B0F); // Crimson
    if (titleLower.contains('assignment')) return const Color(0xFF2563EB); // Blue
    if (titleLower.contains('exam')) return const Color(0xFF7C3AED); // Purple
    if (titleLower.contains('discussion')) return const Color(0xFF4F46E5); // Indigo
    if (titleLower.contains('project')) return const Color(0xFFEA580C); // Orange
    if (titleLower.contains('recit')) return const Color(0xFF16A34A); // Green
    if (titleLower.contains('attendance')) return const Color(0xFFE11D48); // Rose
    return const Color(0xFF475569); // Slate
  }

  IconData _getActivityIcon(String title) {
    final titleLower = title.toLowerCase();
    if (titleLower.contains('quiz')) return Icons.quiz;
    if (titleLower.contains('assignment')) return Icons.assignment;
    if (titleLower.contains('exam')) return Icons.assessment;
    if (titleLower.contains('discussion')) return Icons.forum;
    if (titleLower.contains('project')) return Icons.rocket_launch;
    if (titleLower.contains('recit')) return Icons.co_present;
    if (titleLower.contains('attendance')) return Icons.checklist;
    return Icons.star_border;
  }

  Widget _buildQuizQuestionsBuilder() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 40, color: Color(0xFFE2E8F0)),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quiz Questions Builder',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Build quiz items. HPS will lock and sum points automatically.',
                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            PopupMenuButton<String>(
              onSelected: (type) {
                setState(() {
                  final id = 'q_${DateTime.now().millisecondsSinceEpoch}_${_quizQuestions.length}';
                  List<String> options = [];
                  String correct = '';
                  if (type == 'multiple_choice') {
                    options = ['Option A', 'Option B', 'Option C', 'Option D'];
                    correct = 'Option A';
                  } else if (type == 'multiple_select') {
                    options = ['Choice 1', 'Choice 2', 'Choice 3', 'Choice 4'];
                    correct = 'Choice 1||Choice 2';
                  } else if (type == 'true_false') {
                    correct = 'True';
                  } else if (type == 'matching') {
                    options = ['Term 1 => Definition 1', 'Term 2 => Definition 2'];
                  } else if (type == 'enumeration') {
                    options = ['Answer 1', 'Answer 2', 'Answer 3'];
                  }
                  _quizQuestions.add(QuizQuestion(
                    id: id,
                    type: type,
                    questionText: '',
                    points: 5.0,
                    options: options,
                    correctAnswer: correct,
                  ));
                  _updateQuizHps();
                });
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'multiple_choice', child: Text('Multiple Choice (Single Answer)')),
                const PopupMenuItem(value: 'multiple_select', child: Text('Multiple Select (Checkboxes)')),
                const PopupMenuItem(value: 'true_false', child: Text('True / False')),
                const PopupMenuItem(value: 'identification', child: Text('Identification')),
                const PopupMenuItem(value: 'fill_blank', child: Text('Fill-in-the-Blank')),
                const PopupMenuItem(value: 'matching', child: Text('Matching Type')),
                const PopupMenuItem(value: 'enumeration', child: Text('Enumeration (Any Order)')),
                const PopupMenuItem(value: 'essay', child: Text('Essay Question (Manual)')),
                const PopupMenuItem(value: 'file_upload', child: Text('File / Photo Upload (Manual)')),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF9E0B0F),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.add, color: Colors.white, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      '+ Add Question',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_quizQuestions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0), style: BorderStyle.solid),
            ),
            child: Center(
              child: Column(
                children: [
                  const Icon(Icons.quiz_outlined, size: 36, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 8),
                  Text(
                    'No questions added yet. Click + Add Question to build your quiz.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _quizQuestions.length,
            itemBuilder: (context, idx) {
              final q = _quizQuestions[idx];
              return _buildQuestionEditorCard(q, idx);
            },
          ),
      ],
    );
  }

  Widget _buildQuestionEditorCard(QuizQuestion q, int idx) {
    // Always read the latest item from _quizQuestions[idx] inside callbacks so
    // editing one field (e.g. Correct Option) never wipes out another (e.g. Question Text).
    QuizQuestion current() => _quizQuestions[idx];
    final (typeLabel, typeColor, typeIcon) = switch (q.type) {
      'multiple_choice' => ('MULTIPLE CHOICE', const Color(0xFF9E0B0F), Icons.radio_button_checked),
      'multiple_select' => ('MULTIPLE SELECT', const Color(0xFF0284C7), Icons.check_box_outlined),
      'true_false' => ('TRUE / FALSE', const Color(0xFF2563EB), Icons.toggle_on),
      'identification' => ('IDENTIFICATION', const Color(0xFF7C3AED), Icons.font_download),
      'fill_blank' => ('FILL IN THE BLANK', const Color(0xFF4F46E5), Icons.short_text),
      'matching' => ('MATCHING TYPE', const Color(0xFF0891B2), Icons.compare_arrows),
      'enumeration' => ('ENUMERATION', const Color(0xFF059669), Icons.format_list_numbered),
      'file_upload' => ('FILE / PHOTO UPLOAD', const Color(0xFFD97706), Icons.upload_file),
      _ => ('ESSAY', const Color(0xFFEA580C), Icons.article),
    };

    return Container(
      key: ValueKey(q.id),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.01),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: typeColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(typeIcon, color: typeColor, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Item ${idx + 1} • $typeLabel',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: typeColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Move Up',
                    onPressed: idx == 0
                        ? null
                        : () => setState(() {
                              final item = _quizQuestions.removeAt(idx);
                              _quizQuestions.insert(idx - 1, item);
                            }),
                    icon: const Icon(Icons.arrow_upward, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Move Down',
                    onPressed: idx == _quizQuestions.length - 1
                        ? null
                        : () => setState(() {
                              final item = _quizQuestions.removeAt(idx);
                              _quizQuestions.insert(idx + 1, item);
                            }),
                    icon: const Icon(Icons.arrow_downward, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Duplicate Question',
                    onPressed: () => setState(() {
                      final copy = q.copyWith(
                        id: 'q_${DateTime.now().millisecondsSinceEpoch}_${_quizQuestions.length}',
                        options: List<String>.from(q.options),
                      );
                      _quizQuestions.insert(idx + 1, copy);
                      _updateQuizHps();
                    }),
                    icon: const Icon(Icons.copy_outlined, size: 18, color: Color(0xFF475569)),
                  ),
                  IconButton(
                    tooltip: 'Delete Question',
                    onPressed: () {
                      setState(() {
                        _quizQuestions.removeAt(idx);
                        _updateQuizHps();
                      });
                    },
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInputLabel('Question Text *'),
                    const SizedBox(height: 4),
                    TextFormField(
                      initialValue: q.questionText,
                      onChanged: (val) {
                        _quizQuestions[idx] = current().copyWith(questionText: val);
                      },
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: _buildInputDecoration('Enter question text...'),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Question text is required';
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInputLabel('Points *'),
                    const SizedBox(height: 4),
                    TextFormField(
                      initialValue: q.points % 1 == 0 ? q.points.toInt().toString() : q.points.toString(),
                      keyboardType: TextInputType.number,
                      onChanged: (val) {
                        final pts = double.tryParse(val) ?? 0.0;
                        setState(() {
                          _quizQuestions[idx] = current().copyWith(points: pts);
                          _updateQuizHps();
                        });
                      },
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: _buildInputDecoration('e.g. 5'),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Required';
                        final pts = double.tryParse(value);
                        if (pts == null || pts <= 0) return 'Invalid';
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (q.type == 'multiple_choice') ...[
            _buildInputLabel('Multiple Choice Options *'),
            const SizedBox(height: 6),
            Column(
              children: List.generate(4, (oIdx) {
                final String letter = String.fromCharCode(65 + oIdx);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: const Color(0xFFF1F5F9),
                        child: Text(
                          letter,
                          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          initialValue: q.options.length > oIdx ? q.options[oIdx] : '',
                          onChanged: (val) {
                            setState(() {
                              final cur = current();
                              final List<String> newOpts = List.from(cur.options);
                              while (newOpts.length <= oIdx) {
                                newOpts.add('');
                              }
                              final oldVal = newOpts[oIdx];
                              newOpts[oIdx] = val;
                              final newCorrect =
                                  cur.correctAnswer == oldVal ? val : cur.correctAnswer;
                              _quizQuestions[idx] = cur.copyWith(
                                options: newOpts,
                                correctAnswer: newCorrect,
                              );
                            });
                          },
                          style: GoogleFonts.inter(fontSize: 13),
                          decoration: _buildInputDecoration('Option $letter text...'),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Option text is required';
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildInputLabel('Correct Option *'),
                const SizedBox(width: 12),
                Expanded(
                  child: () {
                    final nonEmpty = q.options.where((o) => o.isNotEmpty).toSet().toList();
                    final items = nonEmpty.isNotEmpty ? nonEmpty : ['Option A'];
                    final selected = items.contains(q.correctAnswer) ? q.correctAnswer : items.first;
                    return _buildDropdownField(
                      selected,
                      items,
                      (val) {
                        setState(() {
                          _quizQuestions[idx] = current().copyWith(correctAnswer: val ?? '');
                        });
                      },
                    );
                  }(),
                ),
              ],
            ),
          ] else if (q.type == 'true_false') ...[
            Row(
              children: [
                _buildInputLabel('Correct Answer *'),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildDropdownField(
                    q.correctAnswer.isEmpty ? 'True' : q.correctAnswer,
                    ['True', 'False'],
                    (val) {
                      setState(() {
                        _quizQuestions[idx] = current().copyWith(correctAnswer: val ?? 'True');
                      });
                    },
                  ),
                ),
              ],
            ),
          ] else if (q.type == 'identification') ...[
            _buildInputLabel('Correct Key Answer (Exact Match) *'),
            const SizedBox(height: 4),
            TextFormField(
              initialValue: q.correctAnswer,
              onChanged: (val) => _quizQuestions[idx] = current().copyWith(correctAnswer: val),
              style: GoogleFonts.inter(fontSize: 13),
              decoration: _buildInputDecoration('Enter correct identification key answer...'),
              validator: (value) {
                if (value == null || value.isEmpty) return 'Correct answer key is required';
                return null;
              },
            ),
          ] else if (q.type == 'multiple_select') ...[
            _buildInputLabel('Check ALL correct choices *'),
            const SizedBox(height: 6),
            ...q.options.asMap().entries.map((entry) {
              final optIdx = entry.key;
              final optVal = entry.value;
              final selectedSet = q.correctAnswer
                  .split('||')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toSet();
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Checkbox(
                      value: selectedSet.contains(optVal),
                      activeColor: const Color(0xFF9E0B0F),
                      onChanged: (checked) {
                        setState(() {
                          final cur = current();
                          final liveSet = cur.correctAnswer
                              .split('||')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toSet();
                          final liveOpt = optIdx < cur.options.length ? cur.options[optIdx] : optVal;
                          if (checked == true) {
                            liveSet.add(liveOpt);
                          } else {
                            liveSet.remove(liveOpt);
                          }
                          _quizQuestions[idx] =
                              cur.copyWith(correctAnswer: liveSet.join('||'));
                        });
                      },
                    ),
                    Expanded(
                      child: TextFormField(
                        initialValue: optVal,
                        style: GoogleFonts.inter(fontSize: 13),
                        decoration: _buildInputDecoration('Choice ${optIdx + 1}'),
                        onChanged: (newText) {
                          final cur = current();
                          final updatedOpts = List<String>.from(cur.options);
                          final liveSet = cur.correctAnswer
                              .split('||')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toSet();
                          final wasChecked = liveSet.contains(updatedOpts[optIdx]);
                          liveSet.remove(updatedOpts[optIdx]);
                          updatedOpts[optIdx] = newText;
                          if (wasChecked) liveSet.add(newText);
                          _quizQuestions[idx] = cur.copyWith(
                            options: updatedOpts,
                            correctAnswer: liveSet.join('||'),
                          );
                        },
                      ),
                    ),
                    if (q.options.length > 2)
                      IconButton(
                        icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                        onPressed: () => setState(() {
                          final cur = current();
                          final removed = cur.options[optIdx];
                          final updatedOpts = List<String>.from(cur.options)..removeAt(optIdx);
                          final liveSet = cur.correctAnswer
                              .split('||')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toSet()
                            ..remove(removed);
                          _quizQuestions[idx] = cur.copyWith(
                            options: updatedOpts,
                            correctAnswer: liveSet.join('||'),
                          );
                        }),
                      ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              onPressed: () => setState(() {
                final cur = current();
                final updatedOpts = [...cur.options, 'Choice ${cur.options.length + 1}'];
                _quizQuestions[idx] = cur.copyWith(options: updatedOpts);
              }),
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add Choice'),
            ),
          ] else if (q.type == 'fill_blank') ...[
            _buildInputLabel('Accepted Answers (separate variants with | ) *'),
            const SizedBox(height: 4),
            TextFormField(
              initialValue: q.correctAnswer,
              onChanged: (val) => _quizQuestions[idx] = current().copyWith(correctAnswer: val),
              style: GoogleFonts.inter(fontSize: 13),
              decoration: _buildInputDecoration('e.g. H2O | water | dihydrogen monoxide'),
              validator: (value) =>
                  (value == null || value.trim().isEmpty) ? 'Enter at least one accepted answer' : null,
            ),
          ] else if (q.type == 'matching') ...[
            _buildInputLabel('Matching Pairs (format: Left Prompt => Right Match) *'),
            const SizedBox(height: 6),
            ...q.options.asMap().entries.map((entry) {
              final pIdx = entry.key;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: entry.value,
                        style: GoogleFonts.inter(fontSize: 13),
                        decoration: _buildInputDecoration('Term => Matching Answer'),
                        onChanged: (val) {
                          final cur = current();
                          final updated = List<String>.from(cur.options);
                          updated[pIdx] = val;
                          _quizQuestions[idx] = cur.copyWith(options: updated);
                        },
                      ),
                    ),
                    if (q.options.length > 2)
                      IconButton(
                        icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                        onPressed: () => setState(() {
                          final cur = current();
                          final updated = List<String>.from(cur.options)..removeAt(pIdx);
                          _quizQuestions[idx] = cur.copyWith(options: updated);
                        }),
                      ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              onPressed: () => setState(() {
                final cur = current();
                final updated = [...cur.options, 'Term ${cur.options.length + 1} => Match ${cur.options.length + 1}'];
                _quizQuestions[idx] = cur.copyWith(options: updated);
              }),
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add Pair'),
            ),
          ] else if (q.type == 'enumeration') ...[
            _buildInputLabel('Expected Items (any order, auto-graded per item) *'),
            const SizedBox(height: 6),
            ...q.options.asMap().entries.map((entry) {
              final eIdx = entry.key;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: entry.value,
                        style: GoogleFonts.inter(fontSize: 13),
                        decoration: _buildInputDecoration('Expected item ${eIdx + 1}'),
                        onChanged: (val) {
                          final cur = current();
                          final updated = List<String>.from(cur.options);
                          updated[eIdx] = val;
                          _quizQuestions[idx] = cur.copyWith(options: updated);
                        },
                      ),
                    ),
                    if (q.options.length > 1)
                      IconButton(
                        icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                        onPressed: () => setState(() {
                          final cur = current();
                          final updated = List<String>.from(cur.options)..removeAt(eIdx);
                          _quizQuestions[idx] = cur.copyWith(options: updated);
                        }),
                      ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              onPressed: () => setState(() {
                final cur = current();
                final updated = [...cur.options, 'Answer ${cur.options.length + 1}'];
                _quizQuestions[idx] = cur.copyWith(options: updated);
              }),
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add Expected Item'),
            ),
          ] else if (q.type == 'file_upload') ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Text(
                'Students will upload a PDF, image, or document file. You will score this item manually in Submission Checking.',
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF92400E)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildInputLabel('Answer Explanation / Student Feedback (Optional)'),
          const SizedBox(height: 4),
          TextFormField(
            initialValue: q.explanation,
            onChanged: (val) => _quizQuestions[idx] = current().copyWith(explanation: val),
            style: GoogleFonts.inter(fontSize: 12.5),
            decoration: _buildInputDecoration('Optional explanation shown after submission...'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CANVAS-STYLE ASSIGN TO OVERRIDES
  // ==========================================
  Widget _buildAssignmentOverridesSection() {
    final isEditing = _editingActivityBase != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_ind, color: Color(0xFF9E0B0F), size: 20),
                const SizedBox(width: 8),
                Text(
                  isEditing ? 'Section Assignment & Deadlines' : 'Assign To Overrides',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            if (!isEditing)
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _assignments.add(
                      ActivityAssignmentOverride(
                        targetSectionIds: [],
                        dueDateTime: null,
                      ),
                    );
                  });
                },
                icon: const Icon(Icons.add, size: 16, color: Color(0xFF9E0B0F)),
                label: Text(
                  'Add Assign To Override',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF9E0B0F),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_assignments.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Center(
              child: Text(
                'No section overrides configured. Press "+ Add Assign To Override" to add one.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            ),
          )
        else
          ..._assignments.asMap().entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: _buildOverrideCard(entry.key),
            );
          }).toList(),
      ],
    );
  }

  Widget _buildOverrideCard(int index) {
    final override = _assignments[index];
    final isEditing = _editingActivityBase != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isEditing) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Override Group #${index + 1}',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF475569),
                  ),
                ),
                if (_assignments.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                    onPressed: () {
                      setState(() {
                        _assignments.removeAt(index);
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _buildInputLabel('Assign To *'),
          const SizedBox(height: 6),
          _buildAssignToPicker(index),
          const SizedBox(height: 16),
          
          // Due date
          _buildInputLabel('Due Date *'),
          const SizedBox(height: 6),
          _buildOverrideDatePicker(
            'Select Due Date & Time',
            override.dueDateTime,
            (newDt) {
              setState(() {
                override.dueDateTime = newDt;
              });
            },
          ),
          const SizedBox(height: 16),
          
          // Available From & Until
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 500;
              final availPicker = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInputLabel('Available From'),
                  const SizedBox(height: 6),
                  _buildOverrideDatePicker(
                    'Not set (Available now)',
                    override.availableFrom,
                    (newDt) {
                      setState(() {
                        override.availableFrom = newDt;
                      });
                    },
                  ),
                ],
              );
              final untilPicker = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInputLabel('Until'),
                  const SizedBox(height: 6),
                  _buildOverrideDatePicker(
                    'Not set (No deadline lock)',
                    override.until,
                    (newDt) {
                      setState(() {
                        override.until = newDt;
                      });
                    },
                  ),
                ],
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: availPicker),
                    const SizedBox(width: 16),
                    Expanded(child: untilPicker),
                  ],
                );
              } else {
                return Column(
                  children: [
                    availPicker,
                    const SizedBox(height: 16),
                    untilPicker,
                  ],
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAssignToPicker(int index) {
    final override = _assignments[index];
    if (_editingActivityBase != null) {
      final lockedSecId = override.targetSectionIds.isNotEmpty
          ? override.targetSectionIds.first
          : _editingActivityBase!.sectionId;
      final match = widget.state.sections.firstWhere(
        (s) => s.id == lockedSecId,
        orElse: () => Section(id: lockedSecId, name: lockedSecId, courseId: ''),
      );
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock, size: 14, color: Color(0xFF64748B)),
            const SizedBox(width: 8),
            Text(
              match.name,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF475569),
              ),
            ),
          ],
        ),
      );
    }

    final activeSections = widget.state.activeSubjectSections;

    // Available targets to select from dropdown:
    final List<Map<String, String>> dropdownOptions = [];
    
    final hasEveryone = override.targetSectionIds.contains('everyone');
    
    if (!hasEveryone) {
      if (!override.targetSectionIds.contains('everyone')) {
        dropdownOptions.add({'id': 'everyone', 'name': 'Everyone'});
      }
      for (var sec in activeSections) {
        if (!override.targetSectionIds.contains(sec.id)) {
          dropdownOptions.add({'id': sec.id, 'name': sec.name});
        }
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (override.targetSectionIds.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: Text(
                'No sections selected yet.',
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8), fontStyle: FontStyle.italic),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: override.targetSectionIds.map((secId) {
                String label = 'Everyone';
                if (secId != 'everyone') {
                  final match = activeSections.firstWhere(
                    (s) => s.id == secId,
                    orElse: () => Section(id: secId, name: secId, courseId: ''),
                  );
                  label = match.name;
                }
                return Chip(
                  label: Text(
                    label,
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                  ),
                  backgroundColor: const Color(0xFFE2E8F0),
                  deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFF64748B)),
                  onDeleted: () {
                    setState(() {
                      override.targetSectionIds.remove(secId);
                    });
                  },
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                );
              }).toList(),
            ),
          if (dropdownOptions.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    hint: Text(
                      'Add target section...',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF9E0B0F), fontWeight: FontWeight.bold),
                    ),
                    icon: const Icon(Icons.add_circle_outline, color: Color(0xFF9E0B0F), size: 16),
                    items: dropdownOptions.map((opt) {
                      return DropdownMenuItem<String>(
                        value: opt['id'],
                        child: Text(
                          opt['name']!,
                          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF0F172A)),
                        ),
                      );
                    }).toList(),
                    onChanged: (selectedId) {
                      if (selectedId != null) {
                        setState(() {
                          if (selectedId == 'everyone') {
                            // Clear everything else and set to everyone
                            override.targetSectionIds = ['everyone'];
                          } else {
                            // If was everyone, clear and set to this specific
                            override.targetSectionIds.remove('everyone');
                            override.targetSectionIds.add(selectedId);
                          }
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverrideDatePicker(String placeholder, DateTime? dateVal, Function(DateTime?) onSelected) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () async {
                final newDt = await _pickDateTime(context, dateVal);
                if (newDt != null) {
                  onSelected(newDt);
                }
              },
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, size: 16, color: Color(0xFF64748B)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      dateVal != null ? formatDateTime(dateVal) : placeholder,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: dateVal != null ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
                        fontWeight: dateVal != null ? FontWeight.w500 : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (dateVal != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => onSelected(null),
              child: Text(
                'Clear',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFEF4444),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<DateTime?> _pickDateTime(BuildContext context, DateTime? initialValue) async {
    final DateTime now = DateTime.now();
    final DateTime startVal = initialValue ?? now;

    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: startVal,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF9E0B0F), // Crimson color theme
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (date == null) return null;

    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: initialValue != null
          ? TimeOfDay.fromDateTime(initialValue)
          : const TimeOfDay(hour: 23, minute: 59), // Default to 11:59 PM like Canvas
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF9E0B0F),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    // If date is selected but time is cancelled, default to 11:59 PM
    final hour = time?.hour ?? 23;
    final minute = time?.minute ?? 59;

    return DateTime(date.year, date.month, date.day, hour, minute);
  }
}
