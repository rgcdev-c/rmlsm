import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../utils/date_format.dart';
import 'package:url_launcher/url_launcher.dart';

class SubmissionCheckingView extends StatefulWidget {
  final AppStateController state;

  const SubmissionCheckingView({Key? key, required this.state}) : super(key: key);

  @override
  State<SubmissionCheckingView> createState() => _SubmissionCheckingViewState();
}

class _SubmissionCheckingViewState extends State<SubmissionCheckingView> {
  late String _selectedStudentId;
  String _selectedActivityId = '';
  double _score = 42;
  final Map<String, double> _essayScores = {};

  @override
  void initState() {
    super.initState();
    // Default to the first student and the first activity that accepts
    // submissions; the old hard-coded seed id ('q2') crashes sections that
    // never had seed data.
    _selectedStudentId =
        widget.state.students.isEmpty ? '' : widget.state.students.first.studentId;
    final activities =
        widget.state.activities.where((a) => !a.id.startsWith('att_')).toList();
    _selectedActivityId = activities.isEmpty
        ? ''
        : activities
            .firstWhere((a) => a.allowOnlineSubmission, orElse: () => activities.first)
            .id;
    _updateScoreFromState();
  }

  void _updateScoreFromState() {
    final match = widget.state.scores.firstWhere(
      (sc) => sc.studentId == _selectedStudentId && sc.activityId == _selectedActivityId,
      orElse: () => StudentScore(studentId: _selectedStudentId, activityId: _selectedActivityId, rawScore: 0.0),
    );

    _essayScores.clear();
    final activeActivity = widget.state.activities.firstWhere(
      (a) => a.id == _selectedActivityId,
      orElse: () => Activity(id: _selectedActivityId, title: '', categoryName: '', hps: 1.0, date: '', period: GradingPeriod.midterm, sectionId: ''),
    );

    if (activeActivity.questions.isNotEmpty) {
      // It's a quiz, populate essay scores from student's grade records
      for (var q in activeActivity.questions) {
        if (q.type == 'essay') {
          final ans = match.answers.firstWhere(
            (a) => a.questionId == q.id,
            orElse: () => QuizSubmissionAnswer(questionId: q.id, answerText: '', score: 0.0, isGraded: false),
          );
          _essayScores[q.id] = ans.score ?? 0.0;
        }
      }
    }

    setState(() {
      _score = match.rawScore;
    });
  }

  @override
  Widget build(BuildContext context) {
    final students = widget.state.students;
    final activities =
        widget.state.activities.where((a) => !a.id.startsWith('att_')).toList();
    if (students.isEmpty || activities.isEmpty) {
      return const Center(child: Text('No students or activities in this section yet.'));
    }
    // Switching sections in the header leaves this route open; fall back to the
    // first valid roster/activity instead of throwing on a stale selection.
    if (!activities.any((a) => a.id == _selectedActivityId)) {
      _selectedActivityId = activities.first.id;
    }
    if (!students.any((s) => s.studentId == _selectedStudentId)) {
      _selectedStudentId = students.first.studentId;
    }
    final activeStudent = students.firstWhere((s) => s.studentId == _selectedStudentId);
    final activeActivity = activities.firstWhere((a) => a.id == _selectedActivityId);

    return LayoutBuilder(
      builder: (context, constraints) {
        bool isWide = constraints.maxWidth > 950;

        return Row(
          children: [
            // Left Panel: PDF/Mock Submission preview or Live Quiz breakdown
            Expanded(
              flex: isWide ? 3 : 1,
              child: _buildSubmissionPreviewPanel(activeStudent, activeActivity),
            ),

            // Right Panel: Rubric scoring sheet
            if (isWide) ...[
              const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
              Container(
                width: 380,
                color: Colors.white,
                child: _buildRubricPanel(activeStudent, activeActivity),
              ),
            ] else
              // Fallback or bottom sheets for smaller screens
              const SizedBox.shrink(),
          ],
        );
      },
    );
  }

  String _attachmentName(String value) {
    final name = value.split('/').last;
    try {
      return Uri.decodeComponent(name);
    } catch (_) {
      return name;
    }
  }

  Widget _buildSubmissionPreviewPanel(Student student, GradedActivity activity) {
    final bool isQuiz = activity.questions.isNotEmpty;

    // Find student's grade record
    final record = widget.state.scores.firstWhere(
      (sc) => sc.studentId == _selectedStudentId && sc.activityId == _selectedActivityId,
      orElse: () => StudentScore(studentId: _selectedStudentId, activityId: _selectedActivityId, rawScore: 0.0),
    );

    final bool hasAnswers = record.answers.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header select controllers
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isQuiz
                          ? 'Review student quiz submissions and grade subjective questions.'
                          : 'Evaluate uploaded files against grading criteria rubrics.',
                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isQuiz ? 'Quiz Submission Review' : 'Evaluate Work Uploads',
                      style: GoogleFonts.plusJakartaSans(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildDropdown<String>(
                    _selectedStudentId,
                    widget.state.students.map((s) => DropdownMenuItem(value: s.studentId, child: Text(s.name))).toList(),
                    (val) {
                      setState(() {
                        _selectedStudentId = val!;
                        _updateScoreFromState();
                      });
                    },
                  ),
                  const SizedBox(width: 12),
                  _buildDropdown<String>(
                    _selectedActivityId,
                    widget.state.activities
                        .where((a) => !a.id.startsWith('att_'))
                        .map((a) => DropdownMenuItem(value: a.id, child: Text(a.title)))
                        .toList(),
                    (val) {
                      setState(() {
                        _selectedActivityId = val!;
                        _updateScoreFromState();
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // File / Quiz Content Wrapper
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: isQuiz
                ? (!hasAnswers
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.quiz_outlined, size: 64, color: Color(0xFF94A3B8)),
                          const SizedBox(height: 16),
                          Text(
                            'No submission yet.',
                            style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Student "${student.name}" has not taken this quiz online.',
                            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'STUDENT RESPONSES',
                                style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Submitted Online',
                                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF059669)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(),
                          const SizedBox(height: 16),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: activity.questions.length,
                            separatorBuilder: (context, index) => const Divider(height: 32),
                            itemBuilder: (context, index) {
                              final q = activity.questions[index];
                              final ans = record.answers.firstWhere(
                                (a) => a.questionId == q.id,
                                orElse: () => QuizSubmissionAnswer(questionId: q.id, answerText: '', score: 0.0, isGraded: false),
                              );

                              final bool isEssay = q.type == 'essay';
                              final bool isCorrect = !isEssay && ans.answerText.trim().toLowerCase() == q.correctAnswer.trim().toLowerCase();

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Q${index + 1}.',
                                        style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF9E0B0F)),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          q.questionText,
                                          style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        isEssay 
                                            ? '${(_essayScores[q.id] ?? 0.0).toStringAsFixed(1)} / ${q.points.toInt()} pts'
                                            : '${(ans.score ?? 0.0).toStringAsFixed(1)} / ${q.points.toInt()} pts',
                                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isEssay
                                          ? const Color(0xFFF8FAFC)
                                          : (isCorrect ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isEssay
                                            ? const Color(0xFFE2E8F0)
                                            : (isCorrect ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2)),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Student Answer: ',
                                              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                                            ),
                                            Expanded(
                                              child: Text(
                                                ans.answerText.isEmpty ? '(No answer)' : ans.answerText,
                                                style: GoogleFonts.inter(
                                                  fontSize: 12, 
                                                  fontWeight: FontWeight.w600, 
                                                  color: ans.answerText.isEmpty ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                                                ),
                                              ),
                                            ),
                                            if (!isEssay) ...[
                                              const SizedBox(width: 8),
                                              Icon(
                                                isCorrect ? Icons.check_circle : Icons.cancel,
                                                color: isCorrect ? const Color(0xFF059669) : const Color(0xFFEF4444),
                                                size: 16,
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (!isEssay && !isCorrect) ...[
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Text(
                                                'Correct Key: ',
                                                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                                              ),
                                              Text(
                                                q.correctAnswer,
                                                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF059669)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Student Work',
                        style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 12),
                      if (record.answers.where((a) => a.questionId == kAttachmentQuestionId).isEmpty)
                        Text(
                          record.answers.any((a) => a.questionId == kTurnInMarkerId)
                              ? 'Turned in — link-only submission, no attached files.'
                              : 'No work turned in yet.',
                          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                        )
                      else
                        for (final item in record.answers
                            .where((a) => a.questionId == kAttachmentQuestionId)
                            .map((a) => a.answerText))
                          InkWell(
                            onTap: () async {
                              final uri = Uri.tryParse(item.trim());
                              var opened = false;
                              try {
                                opened = uri != null &&
                                    uri.hasScheme &&
                                    await canLaunchUrl(uri) &&
                                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                              } catch (_) {}
                              if (!opened && mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Could not open: $item')));
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  const Icon(Icons.attach_file, size: 16, color: Color(0xFF9E0B0F)),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _attachmentName(item),
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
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
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRubricPanel(Student student, GradedActivity activity) {
    final bool isQuiz = activity.questions.isNotEmpty;

    // Find student's grade record
    final record = widget.state.scores.firstWhere(
      (sc) => sc.studentId == _selectedStudentId && sc.activityId == _selectedActivityId,
      orElse: () => StudentScore(studentId: _selectedStudentId, activityId: _selectedActivityId, rawScore: 0.0),
    );

    if (isQuiz) {
      final bool hasAnswers = record.answers.isNotEmpty;
      final essayQuestions = activity.questions.where((q) => q.type == 'essay').toList();
      final hasEssays = essayQuestions.isNotEmpty;

      // Calculate objective score
      double objectiveScore = 0.0;
      for (var q in activity.questions) {
        if (q.type != 'essay') {
          final ans = record.answers.firstWhere(
            (a) => a.questionId == q.id,
            orElse: () => QuizSubmissionAnswer(questionId: q.id, answerText: '', score: 0.0, isGraded: false),
          );
          objectiveScore += ans.score ?? 0.0;
        }
      }

      // Calculate current total
      double totalEssayScore = 0.0;
      for (var eq in essayQuestions) {
        totalEssayScore += _essayScores[eq.id] ?? 0.0;
      }
      final double calculatedTotalScore = objectiveScore + totalEssayScore;

      return Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quiz Evaluation Panel',
              style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            Text(
              'Activity: "${activity.title}" (HPS: ${activity.hps.toInt()})',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 24),

            if (!hasAnswers) ...[
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'This student has not yet submitted an attempt for this quiz.',
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B), height: 1.4),
                  textAlign: TextAlign.center,
                ),
              ),
              const Spacer(),
            ] else ...[
              // Score breakdown card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Objective Score:',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: const Color(0xFF64748B)),
                        ),
                        Text(
                          '${objectiveScore.toStringAsFixed(1)} / ${(activity.hps - essayQuestions.fold(0.0, (sum, eq) => sum + eq.points)).toStringAsFixed(1)} pts',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                        ),
                      ],
                    ),
                    if (hasEssays) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Essay Evaluation Score:',
                            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: const Color(0xFF64748B)),
                          ),
                          Text(
                            '${totalEssayScore.toStringAsFixed(1)} / ${essayQuestions.fold(0.0, (sum, eq) => sum + eq.points).toStringAsFixed(1)} pts',
                            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          ),
                        ],
                      ),
                    ],
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Final Score:',
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                        ),
                        Text(
                          '${calculatedTotalScore.toStringAsFixed(1)} / ${activity.hps.toStringAsFixed(1)} pts',
                          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF9E0B0F)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              if (!hasEssays) ...[
                const Spacer(),
                const Icon(Icons.check_circle_outline, size: 48, color: const Color(0xFF059669)),
                const SizedBox(height: 12),
                Text(
                  'No subjective questions',
                  style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B)),
                ),
                const SizedBox(height: 6),
                Text(
                  'All items are objective and automatically scored by CCS LMS.',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                  textAlign: TextAlign.center,
                ),
                const Spacer(),
              ] else ...[
                Text(
                  'SUBJECTIVE ESSAY GRADING',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.builder(
                    itemCount: essayQuestions.length,
                    itemBuilder: (context, idx) {
                      final eq = essayQuestions[idx];
                      final currentVal = _essayScores[eq.id] ?? 0.0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Essay Question ${idx + 1}',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF9E0B0F)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              eq.questionText,
                              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Awarded Marks:',
                                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
                                ),
                                Text(
                                  '${currentVal.toStringAsFixed(1)} / ${eq.points.toInt()} pts',
                                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                ),
                              ],
                            ),
                            Slider(
                              value: currentVal,
                              min: 0,
                              max: eq.points,
                              activeColor: const Color(0xFF9E0B0F),
                              onChanged: (val) {
                                setState(() {
                                  _essayScores[eq.id] = val;
                                });
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],

              _buildMappingBanner(activity),
              _buildSaveActions(
                activity: activity,
                studentName: student.name,
                onSave: () {
                  // Update answers structures
                  final List<QuizSubmissionAnswer> updatedAnswers = [];
                  for (var q in activity.questions) {
                    final originalAns = record.answers.firstWhere(
                      (a) => a.questionId == q.id,
                      orElse: () => QuizSubmissionAnswer(questionId: q.id, answerText: '', score: 0.0, isGraded: false),
                    );
                    if (q.type == 'essay') {
                      updatedAnswers.add(QuizSubmissionAnswer(
                        questionId: q.id,
                        answerText: originalAns.answerText,
                        score: _essayScores[q.id] ?? 0.0,
                        isGraded: true, // Mark essay as graded now!
                      ));
                    } else {
                      updatedAnswers.add(originalAns);
                    }
                  }

                  widget.state.saveStudentScore(
                    _selectedStudentId,
                    _selectedActivityId,
                    calculatedTotalScore,
                    answers: updatedAnswers,
                    remarks: 'Graded by teacher',
                  );
                },
              ),
            ],
          ],
        ),
      );
    }

    // Default regular Non-quiz view
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Evaluation Rubric',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 8),
          Text(
            'Activity: "${activity.title}" (HPS: ${activity.hps.toInt()})',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 20),
          _buildMappingBanner(activity),

          // Slider score
          Text(
            'Assigned Score: ${_score.toInt()} / ${activity.hps.toInt()}',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          Slider(
            value: _score,
            min: 0,
            max: activity.hps,
            activeColor: const Color(0xFF9E0B0F),
            onChanged: (val) {
              setState(() {
                _score = val;
              });
            },
          ),
          const SizedBox(height: 16),

          // Checkboxes criteria
          _buildCriteriaRow('Mathematical Correctness (40%)', true),
          _buildCriteriaRow('Logical Structure & Proofs (30%)', true),
          _buildCriteriaRow('Formatting & Syntax (30%)', false),

          const Spacer(),
          _buildSaveActions(
            activity: activity,
            studentName: student.name,
            onSave: () => widget.state
                .saveStudentScore(_selectedStudentId, _selectedActivityId, _score),
          ),
        ],
      ),
    );
  }

  /// Shows exactly which gradebook column this activity feeds, so the teacher
  /// can see where a posted score lands before posting it.
  Widget _buildMappingBanner(Activity activity) {
    final periodLabel = activity.period == GradingPeriod.finalPeriod
        ? 'Final Term sheet'
        : 'Midterm sheet';
    final linked = activity.countsTowardGrade;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: linked ? const Color(0xFFEFF6FF) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: linked ? const Color(0xFFBFDBFE) : const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          Icon(linked ? Icons.table_chart_outlined : Icons.visibility_off_outlined,
              size: 18, color: linked ? const Color(0xFF1D4ED8) : const Color(0xFFB45309)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  linked ? 'Feeds gradebook column' : 'Not counted in computed grades',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: linked ? const Color(0xFF1E3A8A) : const Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  linked
                      ? '${activity.categoryName} · $periodLabel · HPS ${activity.hps.toInt()}'
                      : activity.isScheduled
                          ? 'Scheduled to post on ${formatRawDateTime(activity.publishAt!)} — publish now to release scores early.'
                          : activity.isPublished
                              ? 'This activity is not linked to the gradebook.'
                              : 'This activity is still a draft — publish it to release scores.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Draft keeps the score off the students' view; publish releases it.
  Widget _buildSaveActions({
    required Activity activity,
    required String studentName,
    required VoidCallback onSave,
  }) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () {
              onSave();
              if (activity.isPublished) {
                widget.state.setActivityPublished(activity.id, false);
              }
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Saved as draft for $studentName. '
                    'Scores stay hidden until you publish.'),
                backgroundColor: const Color(0xFF334155),
              ));
            },
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Save Draft'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed: () {
              onSave();
              if (!activity.isLive) {
                widget.state.setActivityPublished(activity.id, true);
              }
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Published to ${activity.categoryName} for $studentName.'),
                backgroundColor: const Color(0xFF059669),
              ));
              widget.state.navigateTo('gradebook');
            },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 18),
              backgroundColor: const Color(0xFF9E0B0F),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Publish Gradebook Score'),
          ),
        ),
      ],
    );
  }

  Widget _buildCriteriaRow(String text, bool isChecked) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(
            isChecked ? Icons.check_circle : Icons.radio_button_unchecked,
            color: isChecked ? const Color(0xFF9E0B0F) : const Color(0xFF94A3B8),
            size: 20,
          ),
          const SizedBox(width: 12),
          Text(
            text,
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown<T>(T val, List<DropdownMenuItem<T>> items, ValueChanged<T?> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: val,
          items: items,
          onChanged: onChanged,
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
      ),
    );
  }
}
