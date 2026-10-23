import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/grade_calculation_service.dart';

class StudentView extends StatefulWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const StudentView({
    Key? key,
    required this.onNavigate,
    required this.state,
  }) : super(key: key);

  @override
  State<StudentView> createState() => _StudentViewState();
}

class _StudentViewState extends State<StudentView> {
  @override
  Widget build(BuildContext context) {
    final String activeStudentId = widget.state.activeStudentId;

    final midtermPercent = GradeCalculationService.calculateTermTotal(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.midterm,
      categories: widget.state.categories,
      activities: widget.state.activities,
      scores: widget.state.scores,
    );

    final finalPercent = GradeCalculationService.calculateTermTotal(
      studentId: activeStudentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.finalPeriod,
      categories: widget.state.categories,
      activities: widget.state.activities,
      scores: widget.state.scores,
    );

    final grandFinalPercent = GradeCalculationService.calculateGrandFinalGrade(
      midtermTotal: midtermPercent,
      finalTotal: finalPercent,
    );

    final equivRecord = GradeCalculationService.getEquivalentGrade(
      grandFinalPercent,
      widget.state.equivalentRules,
    );

    // The teacher controls whether computed standing is released to students.
    final bool gradesVisible = widget.state.activeCourseGradesVisible;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header block
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back, ${widget.state.currentStudent?.firstName ?? 'Student'}! Check your current subject standing and tasks below.',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Student Workspace Hub',
                style: GoogleFonts.outfit(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Course context standing card
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0D9488), Color(0xFF0F766E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.state.activeCourse.subject,
                        style: GoogleFonts.outfit(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Section ${widget.state.activeSection.name} • Schedule: ${widget.state.activeCourse.schedule}',
                        style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFFCCFBF1)),
                      ),
                      const SizedBox(height: 16),
                      if (gradesVisible)
                        ElevatedButton(
                          onPressed: () {
                            widget.onNavigate('student-grade-summary');
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF0D9488),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          child: const Text('View Detailed Grade Summary'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'MY SEMESTER STANDING',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFCCFBF1),
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (!gradesVisible) ...[
                      const Icon(Icons.lock_outline, color: Colors.white, size: 30),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 190,
                        child: Text(
                          'Your instructor has not released grade standing for this course yet.',
                          textAlign: TextAlign.right,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFCCFBF1),
                          ),
                        ),
                      ),
                    ] else ...[
                      Text(
                        '${grandFinalPercent.toStringAsFixed(1)}%',
                        style: GoogleFonts.outfit(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'Equiv: ${equivRecord.numeric.toStringAsFixed(2)} (${equivRecord.remarks})',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFCCFBF1),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Midterm: ${midtermPercent.toStringAsFixed(1)}% | Final: ${finalPercent.toStringAsFixed(1)}%',
                        style: GoogleFonts.inter(
                          fontSize: 9,
                          color: const Color(0xFFCCFBF1),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Core details layout
          LayoutBuilder(
            builder: (context, constraints) {
              bool isWide = constraints.maxWidth > 950;
              final classUpdates = _buildClassUpdatesPanel();
              final pendingDeadlines = _buildPendingDeadlinesCard();

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: classUpdates,
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 1,
                      child: Column(
                        children: [
                          pendingDeadlines,
                          _buildJoinSectionCard(context),
                        ],
                      ),
                    ),
                  ],
                );
              } else {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    classUpdates,
                    const SizedBox(height: 24),
                    pendingDeadlines,
                    _buildJoinSectionCard(context),
                  ],
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildClassUpdatesPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Text(
              'Announcements & Lecture Updates',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
          ),
          ListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildAnnouncementRow('Prof. Margaret C.', '2h ago', 'Discrete Mathematics midterm weights templates have been verified. Quiz 2 submissions graded and uploaded. Please view My Grading Breakdown.'),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              _buildAnnouncementRow('Prof. Margaret C.', '1d ago', 'I have posted Study Sheet slides for Week 3 Propositional Calculus. Please download PDFs before Wednesday class.'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAnnouncementRow(String author, String time, String content) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                author,
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
              ),
              Text(
                time,
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), height: 1.4),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final month = months[dt.month - 1];
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$month ${dt.day}, ${dt.year} at $hour:$minute $amPm';
  }

  Widget _buildPendingDeadlinesCard() {
    final String activeStudentId = widget.state.activeStudentId;
    final activeActivities = widget.state.activities
        .where((a) => a.sectionId == widget.state.activeSectionId)
        .toList();

    return Container(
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
            'Tasks & Deadlines',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 16),
          if (activeActivities.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: Text(
                'No pending tasks or activities listed.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activeActivities.length,
              separatorBuilder: (context, index) => const Divider(height: 20),
              itemBuilder: (context, index) {
                final activity = activeActivities[index];
                
                // Find student's grade record for this activity
                final recordIdx = widget.state.scores.indexWhere(
                    (s) => s.studentId == activeStudentId && s.activityId == activity.id);
                final GradeRecord? record = recordIdx != -1 ? widget.state.scores[recordIdx] : null;

                final bool isQuiz = activity.questions.isNotEmpty;

                // Parse due date to check if it's in the past
                DateTime? parsedDueDate;
                try {
                  parsedDueDate = DateTime.parse(activity.date);
                } catch (e) {
                  try {
                    parsedDueDate = DateTime.parse('${activity.date}T23:59:59');
                  } catch (_) {}
                }

                final DateTime? availableFrom = activity.availableFrom != null ? DateTime.tryParse(activity.availableFrom!) : null;
                final DateTime? until = activity.until != null ? DateTime.tryParse(activity.until!) : null;

                final bool isNotYetAvailable = availableFrom != null && DateTime.now().isBefore(availableFrom);
                final bool isPastUntil = until != null && DateTime.now().isAfter(until);

                final bool isPastDeadline = parsedDueDate != null && DateTime.now().isAfter(parsedDueDate);
                
                // Submission check using category average logic consistency
                final bool hasSubmitted = record != null && (record.answers.isNotEmpty || record.rawScore > 0.0 || record.remarks.isNotEmpty);

                String statusText = '';
                Color statusColor = Colors.grey;
                Widget? actionWidget;

                if (isQuiz) {
                  if (hasSubmitted) {
                    // Check if there are essays that are not graded yet
                    final bool hasPendingEssays = record.answers.any((ans) {
                      final qIdx = activity.questions.indexWhere((q) => q.id == ans.questionId);
                      if (qIdx != -1) {
                        return activity.questions[qIdx].type == 'essay' && !ans.isGraded;
                      }
                      return false;
                    });

                    if (hasPendingEssays) {
                      statusText = 'Submitted - Pending Review';
                      statusColor = const Color(0xFFD97706); // Orange
                    } else {
                      statusText = 'Graded: ${record.rawScore.toStringAsFixed(1)}/${activity.hps.toStringAsFixed(1)}';
                      statusColor = Colors.green;
                    }
                  } else {
                    if (isNotYetAvailable) {
                      statusText = 'Locked';
                      statusColor = const Color(0xFF64748B); // Slate
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock_outline, color: Color(0xFF64748B), size: 18),
                      );
                    } else if (isPastUntil) {
                      statusText = 'Missed - Closed';
                      statusColor = const Color(0xFFEF4444); // Red
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock, color: Color(0xFFEF4444), size: 18),
                      );
                    } else if (isPastDeadline) {
                      statusText = 'Missed - Automatic Zero (0.0)';
                      statusColor = const Color(0xFFEF4444); // Red
                      actionWidget = const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Icon(Icons.lock_clock, color: Colors.red, size: 18),
                      );
                    } else {
                      statusText = 'Interactive Quiz - Take Now!';
                      statusColor = const Color(0xFF0D9488); // Teal
                      actionWidget = MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => _startQuizWizard(activity),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE6F4F1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Start',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0D9488),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 12,
                                  color: Color(0xFF0D9488),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                  }
                } else {
                  // Non-quiz item
                  if (hasSubmitted) {
                    statusText = 'Graded: ${record.rawScore.toStringAsFixed(1)}/${activity.hps.toStringAsFixed(1)}';
                    statusColor = Colors.green;
                  } else {
                    if (isNotYetAvailable) {
                      statusText = 'Locked';
                      statusColor = const Color(0xFF64748B);
                    } else if (isPastUntil) {
                      statusText = 'Missed - Closed';
                      statusColor = const Color(0xFFEF4444);
                    } else if (isPastDeadline) {
                      statusText = 'Missed - Automatic Zero (0.0)';
                      statusColor = const Color(0xFFEF4444); // Red
                    } else {
                      statusText = 'Pending Submission';
                      statusColor = const Color(0xFF4F46E5); // Indigo
                    }
                  }
                }

                return Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activity.title,
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                statusText,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor,
                                ),
                              ),
                              if (parsedDueDate != null) ...[
                                Text(
                                  '•',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                                ),
                                Text(
                                  'Due: ${_formatDateTime(parsedDueDate)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                              if (availableFrom != null && isNotYetAvailable) ...[
                                Text(
                                  '•',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                                ),
                                Text(
                                  'Opens: ${_formatDateTime(availableFrom)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFFE11D48), // Highlighted lock time
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ] else if (availableFrom != null) ...[
                                Text(
                                  '•',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                                ),
                                Text(
                                  'Opened: ${_formatDateTime(availableFrom)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                              if (until != null && isPastUntil) ...[
                                Text(
                                  '•',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                                ),
                                Text(
                                  'Closed: ${_formatDateTime(until)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFFEF4444),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ] else if (until != null) ...[
                                Text(
                                  '•',
                                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                                ),
                                Text(
                                  'Closes: ${_formatDateTime(until)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (actionWidget != null) actionWidget,
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  void _startQuizWizard(Activity activity) {
    // Map to hold student responses. Key: question.id, Value: student's response string
    final Map<String, String> responses = {};
    for (var q in activity.questions) {
      responses[q.id] = '';
    }

    int currentQuestionIndex = 0;
    String validationMessage = '';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setWizardState) {
            final questions = activity.questions;
            final totalQuestions = questions.length;
            final currentQuestion = questions[currentQuestionIndex];
            final progress = (currentQuestionIndex + 1) / totalQuestions;

            Widget buildQuestionInput() {
              switch (currentQuestion.type) {
                case 'multiple_choice':
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: currentQuestion.options.map((option) {
                      final bool isSelected = responses[currentQuestion.id] == option;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: InkWell(
                          onTap: () {
                            setWizardState(() {
                              responses[currentQuestion.id] = option;
                              validationMessage = '';
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFFF0FDFA) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF0D9488) : const Color(0xFFE2E8F0),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF0D9488) : const Color(0xFF94A3B8),
                                      width: 2,
                                    ),
                                    color: isSelected ? const Color(0xFF0D9488) : Colors.transparent,
                                  ),
                                  child: isSelected
                                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                                      : null,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    option,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                      color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                case 'true_false':
                  return Row(
                    children: ['True', 'False'].map((option) {
                      final bool isSelected = responses[currentQuestion.id] == option;
                      final bool isTrueOption = option == 'True';
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          child: InkWell(
                            onTap: () {
                              setWizardState(() {
                                responses[currentQuestion.id] = option;
                                validationMessage = '';
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              decoration: BoxDecoration(
                                color: isSelected 
                                    ? (isTrueOption ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)) 
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected 
                                      ? (isTrueOption ? const Color(0xFF10B981) : const Color(0xFFEF4444)) 
                                      : const Color(0xFFE2E8F0),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    isTrueOption ? Icons.check_circle_outline : Icons.cancel_outlined,
                                    size: 32,
                                    color: isSelected 
                                        ? (isTrueOption ? const Color(0xFF10B981) : const Color(0xFFEF4444)) 
                                        : const Color(0xFF94A3B8),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    option,
                                    style: GoogleFonts.outfit(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected 
                                          ? (isTrueOption ? const Color(0xFF065F46) : const Color(0xFF991B1B)) 
                                          : const Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                case 'identification':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    decoration: InputDecoration(
                      hintText: 'Type your exact answer here...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF0D9488), width: 2),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14),
                  );
                case 'essay':
                  return TextField(
                    controller: TextEditingController(text: responses[currentQuestion.id])
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: responses[currentQuestion.id]?.length ?? 0),
                      ),
                    onChanged: (text) {
                      responses[currentQuestion.id] = text;
                      validationMessage = '';
                    },
                    maxLines: 8,
                    decoration: InputDecoration(
                      hintText: 'Write your comprehensive essay response here...',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF0D9488), width: 2),
                      ),
                    ),
                    style: GoogleFonts.inter(fontSize: 14, height: 1.5),
                  );
                default:
                  return const SizedBox.shrink();
              }
            }

            void handleNext() {
              final answer = responses[currentQuestion.id]?.trim() ?? '';
              if (answer.isEmpty) {
                setWizardState(() {
                  validationMessage = 'Please provide an answer to proceed.';
                });
                return;
              }

              if (currentQuestionIndex < totalQuestions - 1) {
                setWizardState(() {
                  currentQuestionIndex++;
                  validationMessage = '';
                });
              } else {
                // Submit Quiz!
                // Validate if any questions are unanswered
                final List<String> unanswered = [];
                for (int i = 0; i < totalQuestions; i++) {
                  final q = questions[i];
                  if ((responses[q.id]?.trim() ?? '').isEmpty) {
                    unanswered.add('Question ${i + 1}');
                  }
                }

                if (unanswered.isNotEmpty) {
                  setWizardState(() {
                    validationMessage = 'You have unanswered questions: ${unanswered.join(", ")}';
                  });
                  return;
                }

                // Autograde objective questions
                double calculatedScore = 0.0;
                final List<QuizSubmissionAnswer> answers = [];

                for (var q in questions) {
                  final studentAns = responses[q.id]?.trim() ?? '';
                  if (q.type == 'essay') {
                    // Essay is subjective, pending grade by teacher.
                    answers.add(QuizSubmissionAnswer(
                      questionId: q.id,
                      answerText: studentAns,
                      score: 0.0,
                      isGraded: false,
                    ));
                  } else {
                    // Objective: MC, TF, ID
                    final bool isCorrect = studentAns.toLowerCase() == q.correctAnswer.trim().toLowerCase();
                    final scoreValue = isCorrect ? q.points : 0.0;
                    calculatedScore += scoreValue;

                    answers.add(QuizSubmissionAnswer(
                      questionId: q.id,
                      answerText: studentAns,
                      score: scoreValue,
                      isGraded: true,
                    ));
                  }
                }

                // Save to State & Supabase
                widget.state.saveStudentScore(
                  widget.state.activeStudentId,
                  activity.id,
                  calculatedScore,
                  answers: answers,
                  remarks: 'Submitted online',
                );

                Navigator.pop(dialogContext); // Close wizard

                // Show dynamic quiz result overview
                showDialog(
                  context: context,
                  builder: (context) {
                    final hasEssays = questions.any((q) => q.type == 'essay');
                    return AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      title: Text(
                        'Quiz Submitted Successfully!',
                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your answers have been stored in the Gradebook ledger and synced to Supabase.',
                            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Objective Score:',
                                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                                ),
                                Text(
                                  '${calculatedScore.toStringAsFixed(1)} pts',
                                  style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0D9488)),
                                ),
                              ],
                            ),
                          ),
                          if (hasEssays) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.info_outline, size: 16, color: Color(0xFFD97706)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'This quiz contains Essay questions. Your final grade will remain "Pending Review" until your instructor manually reviews your essays.',
                                    style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFD97706), fontWeight: FontWeight.w500),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                            // Refresh outer student view
                            this.setState(() {});
                          },
                          child: Text(
                            'Return to Workspace',
                            style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF0D9488)),
                          ),
                        ),
                      ],
                    );
                  },
                );
              }
            }

            void handleBack() {
              if (currentQuestionIndex > 0) {
                setWizardState(() {
                  currentQuestionIndex--;
                  validationMessage = '';
                });
              }
            }

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 700, maxHeight: 650),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Area
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activity.title,
                                      style: GoogleFonts.outfit(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Interactive Quiz Session',
                                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, color: Color(0xFF94A3B8)),
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (confirmContext) => AlertDialog(
                                      title: const Text('Exit Quiz?'),
                                      content: const Text(
                                          'Are you sure you want to exit? Your answers for this attempt will not be saved.'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(confirmContext),
                                          child: const Text('Resume Quiz'),
                                        ),
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(confirmContext); // close confirm dialog
                                            Navigator.pop(dialogContext);  // close quiz wizard
                                          },
                                          style: TextButton.styleFrom(foregroundColor: Colors.red),
                                          child: const Text('Exit & Discard'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Progress indicators
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    backgroundColor: const Color(0xFFE2E8F0),
                                    color: const Color(0xFF0D9488),
                                    minHeight: 8,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Text(
                                'Question ${currentQuestionIndex + 1} of $totalQuestions',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Question Content Area
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Question text
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Q${currentQuestionIndex + 1}.',
                                  style: GoogleFonts.outfit(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0D9488),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    currentQuestion.questionText,
                                    style: GoogleFonts.outfit(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF0F172A),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${currentQuestion.points.toInt()} pts',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                            // Question options or inputs
                            buildQuestionInput(),
                            if (validationMessage.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  const Icon(Icons.error_outline, size: 16, color: Colors.red),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      validationMessage,
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: Colors.red,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Footer Area with Buttons
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                        color: Color(0xFFF8FAFC),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Back Button
                          Opacity(
                            opacity: currentQuestionIndex > 0 ? 1.0 : 0.0,
                            child: OutlinedButton(
                              onPressed: currentQuestionIndex > 0 ? handleBack : null,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: Text(
                                'Back',
                                style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                              ),
                            ),
                          ),

                          // Next / Submit Button
                          ElevatedButton(
                            onPressed: handleNext,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0D9488),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text(
                              currentQuestionIndex == totalQuestions - 1 ? 'Submit Quiz' : 'Next Question',
                              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildJoinSectionCard(BuildContext context) {
    final TextEditingController codeController = TextEditingController();

    return Container(
      margin: const EdgeInsets.only(top: 24),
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
            'Enroll in a Section',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter the invite code shared by your teacher (e.g. MATH-201-302) to join a specific class section roster.',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B), height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: codeController,
                  style: GoogleFonts.inter(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'e.g. MATH-201-302',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: () {
                  final code = codeController.text.trim();
                  if (code.isEmpty) return;

                  final success = widget.state.joinCourseWithInviteCode('2026-0001', code);
                  if (success) {
                    setState(() {});
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Successfully joined section roster with code "$code"!'),
                        backgroundColor: const Color(0xFF0D9488),
                      ),
                    );
                    codeController.clear();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Error: Invalid section code or student already enrolled.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Join'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
