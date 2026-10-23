import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';

class DiscussionsView extends StatefulWidget {
  final AppStateController state;

  const DiscussionsView({Key? key, required this.state}) : super(key: key);

  @override
  State<DiscussionsView> createState() => _DiscussionsViewState();
}

class _DiscussionsViewState extends State<DiscussionsView> {
  Lesson? _selectedLesson;
  final TextEditingController _replyComposerController = TextEditingController();
  final Map<String, TextEditingController> _scoreControllers = {};

  @override
  void dispose() {
    _replyComposerController.dispose();
    for (var ctrl in _scoreControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  // Retrieve or create a controller for grading to avoid desync
  TextEditingController _getScoreController(String replyId, double currentScore) {
    if (!_scoreControllers.containsKey(replyId)) {
      _scoreControllers[replyId] = TextEditingController(text: currentScore > 0 ? currentScore.toInt().toString() : '');
    }
    return _scoreControllers[replyId]!;
  }

  @override
  Widget build(BuildContext context) {
    final isTeacher = widget.state.currentRole == 'teacher';
    
    // Filter active section's lessons containing discussion prompts
    final promptLessons = widget.state.lessons.where((l) => l.discussionPrompt.isNotEmpty).toList();

    // Re-evaluate selected lesson if none is selected or if section changed
    if (promptLessons.isNotEmpty) {
      if (_selectedLesson == null || !promptLessons.any((l) => l.id == _selectedLesson!.id)) {
        _selectedLesson = promptLessons.first;
      }
    } else {
      _selectedLesson = null;
    }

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
                'Review and score student forum replies directly as recitation marks in the Gradebook.',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Recitation Forums Discussion',
                style: GoogleFonts.outfit(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          if (promptLessons.isEmpty)
            _buildEmptyState()
          else ...[
            // Lesson selection dropdown and details panel
            _buildLessonSelector(promptLessons),
            const SizedBox(height: 24),

            if (_selectedLesson != null) ...[
              // Active discussion prompt details
              _buildActivePromptCard(),
              const SizedBox(height: 24),

              // Student responses thread
              _buildResponsesThread(isTeacher),
              const SizedBox(height: 24),

              // Student Composer panel
              if (!isTeacher) _buildComposerPanel(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final isTeacher = widget.state.currentRole == 'teacher';
    return Center(
      child: Container(
        padding: const EdgeInsets.all(40),
        width: 600,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.forum_outlined, size: 48, color: Color(0xFF94A3B8)),
            const SizedBox(height: 16),
            Text(
              'No Active Discussion Prompts',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isTeacher
                  ? 'No lessons have been configured with a discussion prompt yet. Go to the Lessons page to publish a lesson outline containing a graded recitation discussion prompt!'
                  : 'No graded discussion forum streams have been started for this section yet.',
              style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B), height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (isTeacher)
              ElevatedButton(
                onPressed: () {
                  widget.state.navigateTo('lessons');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Go to Lessons Outline'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonSelector(List<Lesson> promptLessons) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(Icons.filter_list, color: const Color(0xFF0D9488), size: 20),
          const SizedBox(width: 12),
          Text(
            'Select Forum Board:',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _selectedLesson?.id,
              decoration: const InputDecoration(
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(),
              ),
              style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
              items: promptLessons.map((l) {
                return DropdownMenuItem<String>(
                  value: l.id,
                  child: Text('${l.duration}: ${l.title}'),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _selectedLesson = promptLessons.firstWhere((l) => l.id == val);
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Resolves the graded activity a discussion feeds, or null when the teacher
  /// posted it as an ungraded open forum. There is deliberately no fabricated
  /// fallback activity — an unlinked discussion is simply not graded.
  Activity? _linkedActivityFor(Lesson lesson) {
    if (lesson.relatedActivityId.isEmpty) return null;
    for (final a in widget.state.activities) {
      if (a.id == lesson.relatedActivityId) return a;
    }
    return null;
  }

  Widget _buildActivePromptCard() {
    final lesson = _selectedLesson!;
    final linkedActivity = _linkedActivityFor(lesson);
    final graded = linkedActivity != null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.01),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: graded ? const Color(0xFFE0F2FE) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  graded
                      ? 'Graded Discussion · ${linkedActivity.categoryName}'
                      : 'Open Discussion · Not graded',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: graded ? const Color(0xFF0369A1) : const Color(0xFF475569),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: graded ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  graded
                      ? 'Feeds ${linkedActivity.categoryName} · "${linkedActivity.title}" (HPS ${linkedActivity.hps.toInt()})'
                      : 'No gradebook column linked',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: graded ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Forum Topic:',
            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 4),
          Text(
            lesson.discussionPrompt,
            style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 12),
          Text(
            'Instructions:',
            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 4),
          Text(
            lesson.description.isNotEmpty
                ? lesson.description
                : 'Post your solutions or critiques below. Ensure all logic operators are detailed formally.',
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildResponsesThread(bool isTeacher) {
    final lesson = _selectedLesson!;
    final replies = widget.state.discussionReplies.where((r) => r.lessonId == lesson.id).toList();

    // Null when the discussion is an ungraded open forum.
    final linkedActivity = _linkedActivityFor(lesson);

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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Discussion Board Stream',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  '${replies.length} replies posted',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                ),
              ],
            ),
          ),

          if (replies.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40.0),
              child: Center(
                child: Text(
                  'No replies posted yet. Be the first to answer the prompt!',
                  style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF94A3B8)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: replies.length,
              separatorBuilder: (context, idx) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, index) {
                final reply = replies[index];

                if (linkedActivity == null) {
                  // Ungraded forum — show the reply without any scoring controls.
                  return _buildResponseItem(reply, null, null, isTeacher);
                }

                final gradeMatch = widget.state.scores.firstWhere(
                  (sc) => sc.studentId == reply.studentId && sc.activityId == linkedActivity.id,
                  orElse: () => GradeRecord(
                      studentId: reply.studentId, activityId: linkedActivity.id, rawScore: 0.0),
                );

                return _buildResponseItem(reply, gradeMatch, linkedActivity, isTeacher);
              },
            ),
        ],
      ),
    );
  }

  /// [score] and [activity] are null for ungraded open-forum discussions, in
  /// which case no scoring controls are rendered for either role.
  Widget _buildResponseItem(
      DiscussionReply reply, GradeRecord? score, Activity? activity, bool isTeacher) {
    final controller = _getScoreController(reply.id, score?.rawScore ?? 0.0);
    final formattedTime = _formatTime(reply.createdAt);

    final bool gradable = activity != null && score != null;
    final bool isGraded = gradable && score.rawScore > 0;

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFF1F5F9),
            radius: 20,
            child: Text(
              reply.studentName.substring(0, 2).toUpperCase(),
              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0D9488)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      reply.studentName,
                      style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                    ),
                    Row(
                      children: [
                        Text(
                          formattedTime,
                          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF94A3B8)),
                        ),
                        if (isTeacher || widget.state.currentStudentId == reply.studentId) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                            onPressed: () => _confirmDeleteReply(reply.id),
                            tooltip: 'Delete post',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  reply.content,
                  style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF334155), height: 1.4),
                ),
                const SizedBox(height: 8),
                if (!isTeacher && isGraded)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFDCFCE7)),
                    ),
                    child: Text(
                      'Teacher Grade: ${score.rawScore.toInt()} / ${activity.hps.toInt()}',
                      style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF16A34A)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 24),

          // Grading interface for Teacher — only for graded discussions.
          if (isTeacher && gradable)
            Column(
              children: [
                SizedBox(
                  width: 90,
                  child: TextFormField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      labelText: 'Score / ${activity.hps.toInt()}',
                      labelStyle: GoogleFonts.inter(fontSize: 11),
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () {
                    final newScore = double.tryParse(controller.text);
                    if (newScore != null && newScore >= 0 && newScore <= activity.hps) {
                      widget.state.saveStudentScore(reply.studentId, activity.id, newScore);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Posted Recitation Grade: ${newScore.toInt()}/${activity.hps.toInt()} to ${reply.studentName}!'),
                          backgroundColor: const Color(0xFF0D9488),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Please enter a valid score between 0 and ${activity.hps.toInt()}'),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isGraded ? const Color(0xFF0D9488).withOpacity(0.8) : const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    textStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  child: Text(isGraded ? 'Update Grade' : 'Post Grade'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildComposerPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compose Your Board Contribution',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Support your solutions with formal propositions. Your contribution will be evaluated by your teacher.',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _replyComposerController,
            maxLines: 4,
            style: GoogleFonts.inter(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Type your proof or answer explanation here...',
              hintStyle: GoogleFonts.inter(color: const Color(0xFF94A3B8)),
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: () async {
                final content = _replyComposerController.text.trim();
                if (content.isEmpty) return;

                final currentStudent = widget.state.currentStudent;
                final reply = DiscussionReply(
                  id: 'dr-${DateTime.now().millisecondsSinceEpoch}',
                  lessonId: _selectedLesson!.id,
                  studentId: widget.state.currentStudentId ?? '2026-0001',
                  studentName: currentStudent?.name ?? 'Enrolled Student',
                  content: content,
                  createdAt: DateTime.now().toIso8601String(),
                );

                await widget.state.addDiscussionReply(reply);
                _replyComposerController.clear();
                
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Your participation reply was posted successfully!'),
                    backgroundColor: Color(0xFF0D9488),
                  ),
                );
              },
              icon: const Icon(Icons.send_rounded, size: 14),
              label: const Text('Post Reply'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteReply(String replyId) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Board Post', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: const Text('Are you sure you want to delete this response? This action will remove it from the forum thread.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: GoogleFonts.inter(color: const Color(0xFF64748B), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () async {
                await widget.state.deleteDiscussionReply(replyId);
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Discussion post deleted.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  String _formatTime(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      final now = DateTime.now();
      final diff = now.difference(dt);
      
      if (diff.inMinutes < 60) {
        return '${diff.inMinutes}m ago';
      } else if (diff.inHours < 24) {
        return '${diff.inHours}h ago';
      } else {
        return '${diff.inDays}d ago';
      }
    } catch (_) {
      // In case we pass a non ISO string from seed database
      if (isoString.contains('h ago') || isoString.contains('d ago') || isoString.contains('w ago')) {
        return isoString;
      }
      return 'just now';
    }
  }
}
