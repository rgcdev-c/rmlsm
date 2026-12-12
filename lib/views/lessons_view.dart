import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import '../services/supabase_service.dart';
import 'package:url_launcher/url_launcher.dart';


class LessonsView extends StatefulWidget {
  final AppStateController state;

  const LessonsView({Key? key, required this.state}) : super(key: key);

  @override
  State<LessonsView> createState() => _LessonsViewState();
}

class _LessonsViewState extends State<LessonsView> {
  // Track expanded state for weeks/modules
  final Map<String, bool> _expandedGroups = {};

  String _getCourseId() {
    final sec = widget.state.sections.firstWhere(
      (s) => s.id == widget.state.activeSectionId,
      orElse: () => const Section(id: '', name: '', courseId: 'math201'),
    );
    return sec.courseId;
  }

  void _showLessonDialog({Lesson? lesson}) {
    final isEdit = lesson != null;
    final titleController = TextEditingController(text: lesson?.title ?? '');
    final descController = TextEditingController(text: lesson?.description ?? '');
    final durationController = TextEditingController(text: lesson?.duration ?? 'Week 1');
    List<String> attachedFiles = List.from(lesson?.resources ?? []);
    String selectedActivityId = lesson?.relatedActivityId ?? '';
    bool postToAllSections = false;
    final subjectSections = widget.state.activeSubjectSections;
    final selectedSectionIds = <String>{widget.state.activeSectionId};
    final multiSectionCount = subjectSections.length;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                isEdit ? 'Edit Lesson Outline' : 'Post Lesson Resource',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              content: SingleChildScrollView(
                child: Container(
                  width: 500,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Provide lesson structured details below to organize class contents.',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: titleController,
                        style: GoogleFonts.inter(fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Lesson Title',
                          hintText: 'e.g. Propositional Logic Basics',
                          labelStyle: GoogleFonts.inter(fontSize: 13),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: descController,
                        style: GoogleFonts.inter(fontSize: 14),
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Description',
                          labelStyle: GoogleFonts.inter(fontSize: 13),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: durationController,
                        style: GoogleFonts.inter(fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Duration / Week',
                          hintText: 'e.g. Week 1 or Module 1',
                          labelStyle: GoogleFonts.inter(fontSize: 13),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'File Attachments',
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
                      ),
                      const SizedBox(height: 8),
                      if (attachedFiles.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12.0),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: attachedFiles.map((file) {
                              return Chip(
                                label: Text(file, style: GoogleFonts.inter(fontSize: 12)),
                                onDeleted: () {
                                  setDialogState(() {
                                    attachedFiles.remove(file);
                                  });
                                },
                                backgroundColor: const Color(0xFFF1F5F9),
                                deleteIconColor: const Color(0xFF64748B),
                              );
                            }).toList(),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final result = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['pdf', 'doc', 'docx'],
                            withData: true,
                          );

                          if (result != null && result.files.single.bytes != null) {
                            final file = result.files.single;
                            if (file.bytes!.lengthInBytes > SupabaseService.maxAttachmentBytes) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('File is too large. Maximum size is 10 MB.'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }
                            
                            // Show loading indicator in snackbar
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Uploading ${file.name}...'), duration: const Duration(seconds: 1)),
                            );

                            final publicUrl = await SupabaseService.instance.uploadLessonAttachment(file.name, file.bytes!);
                            
                            if (publicUrl != null) {
                              setDialogState(() {
                                attachedFiles.add(publicUrl);
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('File uploaded successfully!'), backgroundColor: Color(0xFF0D9488)),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Failed to upload file.'), backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: const Text('Attach File (DOC, PDF)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0D9488),
                          side: const BorderSide(color: Color(0xFF0D9488)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: selectedActivityId.isEmpty ? null : selectedActivityId,
                        style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          labelText: 'Related Quiz / Assignment',
                          labelStyle: GoogleFonts.inter(fontSize: 13),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('None / Unlinked'),
                          ),
                          ...widget.state.activities.map((act) {
                            return DropdownMenuItem<String>(
                              value: act.id,
                              child: Text('${act.title} (${act.categoryName})'),
                            );
                          }).toList(),
                        ],
                        onChanged: (val) {
                          setDialogState(() {
                            selectedActivityId = val ?? '';
                          });
                        },
                      ),
                      if (!isEdit && multiSectionCount > 1) ...[
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          value: postToAllSections,
                          onChanged: (v) => setDialogState(() => postToAllSections = v ?? false),
                          title: Text('Post to all sections ($multiSectionCount)', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: const Color(0xFF0D9488),
                          dense: true,
                        ),
                        if (!postToAllSections) ...[
                          Text('Post to:', style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final sec in subjectSections)
                                FilterChip(
                                  label: Text(sec.name, style: GoogleFonts.inter(fontSize: 12)),
                                  selected: selectedSectionIds.contains(sec.id),
                                  onSelected: (on) => setDialogState(() => on
                                      ? selectedSectionIds.add(sec.id)
                                      : selectedSectionIds.remove(sec.id)),
                                  selectedColor: const Color(0xFFCCFBF1),
                                  checkmarkColor: const Color(0xFF0F766E),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Cancel', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: const Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (titleController.text.trim().isEmpty) return;

                    final resourceList = attachedFiles;

                    final newLesson = Lesson(
                      id: lesson?.id ?? 'les-${DateTime.now().millisecondsSinceEpoch}',
                      title: titleController.text.trim(),
                      description: descController.text.trim(),
                      duration: durationController.text.trim(),
                      resources: resourceList,
                      isCompleted: lesson?.isCompleted ?? false,
                      learningObjectives: '',
                      discussionPrompt: '',
                      relatedActivityId: selectedActivityId,
                      sectionId: widget.state.activeSectionId,
                      courseId: _getCourseId(),
                    );

                    if (isEdit) {
                      await widget.state.updateLesson(newLesson);
                    } else {
                      await widget.state.addLesson(newLesson, allSections: postToAllSections, sectionIds: selectedSectionIds);
                    }

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isEdit
                              ? 'Lesson outline updated successfully!'
                              : 'New lesson outline published successfully!',
                        ),
                        backgroundColor: const Color(0xFF0D9488),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: Text(isEdit ? 'Save Changes' : 'Post Lesson', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmDeleteLesson(String lessonId, String title) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Delete Lesson Outline',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          content: Text(
            'Are you sure you want to delete "$title"? This will remove it from the students\' course outlines and syllabus feeds.',
            style: GoogleFonts.inter(color: const Color(0xFF475569)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: const Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () async {
                await widget.state.deleteLesson(lessonId);
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Lesson outline deleted successfully.'),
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

  @override
  Widget build(BuildContext context) {
    final isTeacher = widget.state.currentRole == 'teacher';
    final lessonsList = widget.state.lessons;

    // Group lessons by duration field (e.g. Week 1, Week 2)
    final Map<String, List<Lesson>> groupedLessons = {};
    for (var l in lessonsList) {
      final key = l.duration.isNotEmpty ? l.duration : 'General Modules';
      groupedLessons.putIfAbsent(key, () => []).add(l);
    }

    // Sort group keys
    final sortedKeys = groupedLessons.keys.toList()..sort();

    final isMobile = MediaQuery.sizeOf(context).width < 640;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                      'Publish structured modules, study sheets, and syllabus details.',
                      style: GoogleFonts.inter(
                        fontSize: isMobile ? 12.5 : 14,
                        color: const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lessons & Course Material',
                      style: GoogleFonts.outfit(
                        fontSize: isMobile ? 22 : 28,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                if (isTeacher)
                  ElevatedButton.icon(
                    onPressed: () => _showLessonDialog(),
                    icon: const Icon(Icons.upload_file, size: 16),
                    label: const Text('Post Lesson Resource'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          if (lessonsList.isEmpty)
            Center(
              child: Container(
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.import_contacts, size: 48, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 16),
                    Text(
                      'No lessons outline found.',
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isTeacher
                          ? 'Publish your first course lesson/syllabus sheet to get started.'
                          : 'Your teacher has not uploaded any lesson outlines yet.',
                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sortedKeys.length,
              itemBuilder: (context, index) {
                final groupName = sortedKeys[index];
                final lessonsInGroup = groupedLessons[groupName]!;
                final isExpanded = _expandedGroups[groupName] ?? true;

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withOpacity(0.02),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Row / Accordion Toggle
                      InkWell(
                        onTap: () {
                          setState(() {
                            _expandedGroups[groupName] = !isExpanded;
                          });
                        },
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(11),
                          topRight: Radius.circular(11),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          decoration: const BoxDecoration(
                            color: Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(11),
                              topRight: Radius.circular(11),
                            ),
                            border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0D9488).withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      groupName,
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0D9488),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Course Modules & Deliverables',
                                    style: GoogleFonts.outfit(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    '${lessonsInGroup.length} items',
                                    style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    isExpanded ? Icons.expand_less : Icons.expand_more,
                                    color: const Color(0xFF64748B),
                                    size: 20,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Expended Content
                      if (isExpanded)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: lessonsInGroup.map((lesson) {
                              return _buildLessonCard(lesson, isTeacher);
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // Links live in resource chips and in the description; one opener for both.
  Future<void> _openResource(String raw) async {
    final value = raw.trim();
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      _toast('Opening mock/local resource: $value');
      return;
    }
    var opened = false;
    try {
      opened = await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) _toast('Could not open resource: $value');
  }

  Widget _buildLessonCard(Lesson lesson, bool isTeacher) {
    // Look up linked activity details
    Activity? linkedActivity;
    if (lesson.relatedActivityId.isNotEmpty) {
      for (var act in widget.state.activities) {
        if (act.id == lesson.relatedActivityId) {
          linkedActivity = act;
          break;
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main Row: Toggle completion, details, action buttons
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Completion Checkbox
                Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Transform.scale(
                    scale: 1.1,
                    child: Checkbox(
                      value: lesson.isCompleted,
                      onChanged: (val) async {
                        final updatedLesson = Lesson(
                          id: lesson.id,
                          title: lesson.title,
                          description: lesson.description,
                          duration: lesson.duration,
                          resources: lesson.resources,
                          isCompleted: val ?? false,
                          learningObjectives: lesson.learningObjectives,
                          discussionPrompt: lesson.discussionPrompt,
                          relatedActivityId: lesson.relatedActivityId,
                          sectionId: lesson.sectionId,
                          courseId: lesson.courseId,
                        );
                        await widget.state.updateLesson(updatedLesson);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              updatedLesson.isCompleted
                                  ? 'Marked "${lesson.title}" as completed!'
                                  : 'Marked "${lesson.title}" as incomplete.',
                            ),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Text details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              lesson.title,
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0F172A),
                                decoration: lesson.isCompleted ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          if (lesson.isCompleted)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0D9488).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Completed',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0D9488),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // shortcut: only a URL on its own line is clickable; add a URL matcher if inline links show up.
                      for (final line in (lesson.description.isNotEmpty
                              ? lesson.description
                              : 'No description provided for this lesson module.')
                          .split('\n'))
                        line.trim().startsWith('http')
                            ? InkWell(
                                onTap: () => _openResource(line.trim()),
                                child: Text(
                                  line.trim(),
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: const Color(0xFF0D9488),
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              )
                            : Text(
                                line,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  color: const Color(0xFF475569),
                                  height: 1.4,
                                ),
                              ),


                    ],
                  ),
                ),
                const SizedBox(width: 16),

                // Teacher controls
                if (isTeacher)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF0284C7)),
                        onPressed: () => _showLessonDialog(lesson: lesson),
                        tooltip: 'Edit outline',
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                        onPressed: () => _confirmDeleteLesson(lesson.id, lesson.title),
                        tooltip: 'Delete outline',
                      ),
                    ],
                  ),
              ],
            ),
          ),

          // Divider if there are items below
          if (lesson.resources.isNotEmpty ||
              linkedActivity != null ||
              lesson.discussionPrompt.isNotEmpty)
            const Divider(height: 1, color: Color(0xFFE2E8F0)),

          // Bottom section: Resources & Badges
          if (lesson.resources.isNotEmpty ||
              linkedActivity != null ||
              lesson.discussionPrompt.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Resources lists
                  if (lesson.resources.isNotEmpty) ...[
                    Text(
                      'ATTACHMENTS & LINKS:',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF64748B),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: lesson.resources.map((res) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: InkWell(
                            onTap: () => _openResource(res),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.attach_file, size: 14, color: Color(0xFF0D9488)),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    res,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0D9488),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],

                  // Activity and Discussion Prompts Badges
                  if (linkedActivity != null || lesson.discussionPrompt.isNotEmpty) ...[
                    if (lesson.resources.isNotEmpty) const SizedBox(height: 12),
                    Row(
                      children: [
                        // Linked Activity Badge
                        if (linkedActivity != null)
                          Expanded(
                            child: Card(
                              elevation: 0,
                              color: const Color(0xFFEFF6FF),
                              shape: RoundedRectangleBorder(
                                side: const BorderSide(color: Color(0xFFDBEAFE)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.assignment_outlined, size: 16, color: Color(0xFF2563EB)),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Connected Activity',
                                          style: GoogleFonts.inter(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFF2563EB),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      linkedActivity.title,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1E3A8A),
                                      ),
                                    ),
                                    Text(
                                      'Category: ${linkedActivity.categoryName} • HPS: ${linkedActivity.hps.toInt()}',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: const Color(0xFF2563EB),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
