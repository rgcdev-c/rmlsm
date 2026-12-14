import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../models/gradebook_models.dart';
import '../state/app_state.dart';
import '../services/supabase_service.dart';
import '../utils/date_format.dart';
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
  String _filter = 'All';
  String _query = '';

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
    GradingPeriod selectedPeriod = lesson?.period ?? GradingPeriod.prelim;
    List<String> attachedFiles = List.from(lesson?.resources ?? []);
    String selectedActivityId = lesson?.relatedActivityId ?? '';
    bool published = lesson?.isPublished ?? true;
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: Text(
                isEdit ? 'Edit Lesson Outline' : 'New Lesson Module',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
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
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: durationController,
                              style: GoogleFonts.inter(fontSize: 14),
                              decoration: InputDecoration(
                                labelText: 'Duration / Week',
                                hintText: 'e.g. Week 1 or Module 1',
                                labelStyle: GoogleFonts.inter(fontSize: 13),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<GradingPeriod>(
                              value: selectedPeriod,
                              style: GoogleFonts.inter(
                                  fontSize: 14, color: const Color(0xFF0F172A)),
                              decoration: InputDecoration(
                                labelText: 'Grading Period',
                                labelStyle: GoogleFonts.inter(fontSize: 13),
                                border: const OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: GradingPeriod.prelim,
                                  child: Text('Prelim'),
                                ),
                                DropdownMenuItem(
                                  value: GradingPeriod.midterm,
                                  child: Text('Midterm'),
                                ),
                                DropdownMenuItem(
                                  value: GradingPeriod.finalPeriod,
                                  child: Text('Finals'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() => selectedPeriod = val);
                                }
                              },
                            ),
                          ),
                        ],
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
                                const SnackBar(content: Text('File uploaded successfully!'), backgroundColor: Color(0xFF059669)),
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
                          foregroundColor: const Color(0xFF9E0B0F),
                          side: const BorderSide(color: Color(0xFF9E0B0F)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        value: published,
                        onChanged: (v) => setDialogState(() => published = v),
                        title: Text('Visible to students',
                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
                        subtitle: Text('Draft lessons are hidden from students',
                            style: GoogleFonts.inter(
                                fontSize: 11.5, color: const Color(0xFF64748B))),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: const Color(0xFF9E0B0F),
                        dense: true,
                      ),
                      const SizedBox(height: 8),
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
                          ...widget.state.activities
                              .where((a) => !a.id.startsWith('att_'))
                              .map((act) {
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
                          activeColor: const Color(0xFF9E0B0F),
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
                                  selectedColor: const Color(0xFFFEF2F2),
                                  checkmarkColor: const Color(0xFF9E0B0F),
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

                    final existingOrders = widget.state.lessons.map((l) => l.sortOrder);
                    final nextOrder = existingOrders.isEmpty
                        ? 0
                        : existingOrders.reduce((a, b) => a > b ? a : b) + 1;

                    final newLesson = Lesson(
                      id: lesson?.id ?? 'les-${DateTime.now().millisecondsSinceEpoch}',
                      title: titleController.text.trim(),
                      description: descController.text.trim(),
                      duration: durationController.text.trim(),
                      resources: resourceList,
                      isCompleted: lesson?.isCompleted ?? false,
                      isPublished: published,
                      period: selectedPeriod,
                      sortOrder: lesson?.sortOrder ?? nextOrder,
                      learningObjectives: lesson?.learningObjectives ?? '',
                      relatedActivityId: selectedActivityId,
                      sectionId: widget.state.activeSectionId,
                      courseId: _getCourseId(),
                    );

                    final ok = isEdit
                        ? await widget.state.updateLesson(newLesson)
                        : await widget.state.addLesson(
                            newLesson,
                            allSections: postToAllSections,
                            sectionIds: selectedSectionIds,
                          );
                    if (ok && selectedActivityId.isNotEmpty) {
                      final linked = widget.state.activities
                          .where((a) => a.id == selectedActivityId)
                          .toList();
                      if (linked.isNotEmpty && linked.first.period != selectedPeriod) {
                        widget.state.remapActivity(selectedActivityId, period: selectedPeriod);
                      }
                    }
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Failed to save module. Please try again.'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isEdit
                              ? 'Lesson outline updated successfully!'
                              : published
                                  ? 'New lesson outline published successfully!'
                                  : 'Draft saved — hidden from students.',
                        ),
                        backgroundColor: const Color(0xFF059669),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF9E0B0F),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: Text(isEdit ? 'Save Changes' : 'Post Lesson', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(
            'Delete Lesson Outline',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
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
  @override
  Widget build(BuildContext context) {
    final isTeacher = widget.state.currentRole == 'teacher';
    final lessonsList = widget.state.lessons;
    final course = widget.state.activeCourse;
    final section = widget.state.sections.firstWhere(
      (sec) => sec.id == widget.state.activeSectionId,
      orElse: () => const Section(id: '', name: '', courseId: ''),
    );

    final total = lessonsList.length;
    final publishedCount = lessonsList.where((l) => l.isPublished).length;
    final draftCount = total - publishedCount;
    final completedCount = lessonsList.where((l) => l.isCompleted).length;
    final completionPct = total == 0 ? 0.0 : completedCount / total * 100;
    final weeks = lessonsList
        .map((l) => l.duration.isNotEmpty ? l.duration : 'General Modules')
        .toSet()
        .length;

    final q = _query.trim().toLowerCase();
    final filtered = lessonsList.where((l) {
      final matchesFilter = _filter == 'All'
          ? true
          : _filter == 'Published'
              ? l.isPublished
              : !l.isPublished;
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return l.title.toLowerCase().contains(q) ||
          l.description.toLowerCase().contains(q) ||
          l.resources.any((r) => r.toLowerCase().contains(q));
    }).toList();

    // Group lessons by duration field (e.g. Week 1, Week 2) and bucket by grading period.
    final Map<String, List<Lesson>> groupedLessons = {};
    for (var l in filtered) {
      final key = l.duration.isNotEmpty ? l.duration : 'General Modules';
      groupedLessons.putIfAbsent(key, () => []).add(l);
    }

    int compareGroups(String a, String b) {
      final la = groupedLessons[a]!;
      final lb = groupedLessons[b]!;
      final oa = la.map((l) => l.sortOrder).reduce((x, y) => x < y ? x : y);
      final ob = lb.map((l) => l.sortOrder).reduce((x, y) => x < y ? x : y);
      if (oa != ob) return oa.compareTo(ob);
      final na = int.tryParse(RegExp(r'\d+').firstMatch(a)?.group(0) ?? '');
      final nb = int.tryParse(RegExp(r'\d+').firstMatch(b)?.group(0) ?? '');
      if (na != null && nb != null && na != nb) return na.compareTo(nb);
      return a.compareTo(b);
    }

    final Map<GradingPeriod, List<String>> keysByPeriod = {
      for (final p in GradingPeriod.values) p: <String>[],
    };
    for (final entry in groupedLessons.entries) {
      keysByPeriod[entry.value.first.period]!.add(entry.key);
    }
    for (final list in keysByPeriod.values) {
      list.sort(compareGroups);
    }
    final sortedKeys = [
      for (final p in GradingPeriod.values) ...keysByPeriod[p]!,
    ];
    final allExpanded = sortedKeys.isNotEmpty &&
        sortedKeys.every((k) => _expandedGroups[k] ?? k == sortedKeys.first);
    final canDragWeeks = isTeacher && _filter == 'All' && q.isEmpty;

    final isMobile = MediaQuery.sizeOf(context).width < 640;
    final subtitle = [
      course.subject,
      if (section.name.isNotEmpty) section.name,
      '${course.semester} AY ${course.schoolYear}',
    ].join(' • ');

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Course Modules & Materials',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: isMobile ? 22 : 26,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: isMobile ? 12.5 : 13.5,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (total > 0)
                    OutlinedButton(
                      onPressed: () => setState(() {
                        final expand = !allExpanded;
                        for (final k in sortedKeys) {
                          _expandedGroups[k] = expand;
                        }
                      }),
                      child: Text(allExpanded ? 'Collapse All' : 'Expand All'),
                    ),
                  if (isTeacher)
                    ElevatedButton.icon(
                      onPressed: () => _showLessonDialog(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('New Module'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols =
                  constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 560 ? 2 : 1;
              final cardW = cols == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 12 * (cols - 1)) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _statCard(
                    width: cardW,
                    label: 'Total Modules',
                    trailing: const Icon(Icons.menu_book_outlined,
                        size: 16, color: Color(0xFF94A3B8)),
                    value: '$total',
                    sub: '$weeks weeks',
                  ),
                  _statCard(
                    width: cardW,
                    label: 'Published',
                    trailing: _statChip(
                        'Live', const Color(0xFFECFDF5), const Color(0xFF065F46)),
                    value: '$publishedCount',
                    sub: 'Visible',
                  ),
                  _statCard(
                    width: cardW,
                    label: 'Drafts',
                    trailing: _statChip(
                        'Unpublished', const Color(0xFFFFFBEB), const Color(0xFF92400E)),
                    value: '$draftCount',
                    sub: draftCount > 0 ? 'Hidden from students' : 'None',
                  ),
                  _statCard(
                    width: cardW,
                    label: 'Completion',
                    trailing: const Icon(Icons.visibility_outlined,
                        size: 16, color: Color(0xFF94A3B8)),
                    value: '${completionPct.toStringAsFixed(1)}%',
                    sub: '$completedCount/$total done',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _filterPill('All', total),
                  _filterPill('Published', publishedCount),
                  _filterPill('Drafts', draftCount),
                ],
              ),
              SizedBox(
                width: isMobile ? double.infinity : 260,
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Filter modules or files...',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (lessonsList.isEmpty)
            Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.import_contacts, size: 48, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 16),
                    Text(
                      'No lessons outline found.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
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
          else if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                'No modules match "$_query".',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            )
          else if (canDragWeeks)
            _buildReorderablePeriodWeeks(
              keysByPeriod: keysByPeriod,
              groupedLessons: groupedLessons,
              firstGroupKey: sortedKeys.isNotEmpty ? sortedKeys.first : '',
              isTeacher: isTeacher,
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final period in GradingPeriod.values)
                  if (keysByPeriod[period]!.isNotEmpty) ...[
                    _buildPeriodHeader(
                      period,
                      keysByPeriod[period]!.length,
                      showDropHint: false,
                    ),
                    for (final groupName in keysByPeriod[period]!)
                      _buildWeekGroupCard(
                        key: ValueKey('week_$groupName'),
                        groupName: groupName,
                        lessonsInGroup: groupedLessons[groupName]!,
                        defaultExpanded:
                            sortedKeys.isNotEmpty && groupName == sortedKeys.first,
                        isTeacher: isTeacher,
                        dragIndex: null,
                      ),
                  ],
              ],
            ),
        ],
      ),
    );
  }


  static String _periodTitle(GradingPeriod period) => switch (period) {
        GradingPeriod.prelim => 'PRELIM',
        GradingPeriod.midterm => 'MIDTERM',
        GradingPeriod.finalPeriod => 'FINALS',
      };

  Activity? _linkedActivityFor(Lesson lesson, bool isTeacher) {
    if (lesson.relatedActivityId.isEmpty) return null;
    for (final act in widget.state.activities) {
      if (act.id == lesson.relatedActivityId && !act.id.startsWith('att_')) {
        if (!isTeacher && !act.isPublished) return null;
        return act;
      }
    }
    return null;
  }

  Widget _buildPeriodHeader(
    GradingPeriod period,
    int weekCount, {
    Key? key,
    required bool showDropHint,
  }) {
    final label = _periodTitle(period);
    return Container(
      key: key,
      margin: const EdgeInsets.only(top: 6, bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$label PERIOD',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: const Color(0xFF9E0B0F),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              weekCount == 0 && showDropHint
                  ? 'No weeks yet — drag a week up or down into $label'
                  : '$weekCount ${weekCount == 1 ? 'week' : 'weeks'}',
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReorderablePeriodWeeks({
    required Map<GradingPeriod, List<String>> keysByPeriod,
    required Map<String, List<Lesson>> groupedLessons,
    required String firstGroupKey,
    required bool isTeacher,
  }) {
    final entries = <({GradingPeriod? headerPeriod, String? groupName})>[
      for (final p in GradingPeriod.values) ...[
        (headerPeriod: p, groupName: null),
        for (final g in keysByPeriod[p]!) (headerPeriod: null, groupName: g),
      ],
    ];

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: entries.length,
      onReorder: (oldIndex, newIndex) async {
        final moved = entries[oldIndex];
        if (moved.groupName == null) return;
        if (newIndex > oldIndex) newIndex -= 1;
        // Keep index 0 (PRELIM header) anchored so every week belongs to a period.
        if (newIndex < 1) newIndex = 1;

        final oldPeriod = groupedLessons[moved.groupName!]!.first.period;
        final updated = List.of(entries)..removeAt(oldIndex);
        updated.insert(newIndex, moved);

        var currentPeriod = GradingPeriod.prelim;
        var order = 0;
        GradingPeriod? newMovedPeriod;
        final orderedWeeks = <({String groupName, GradingPeriod period, int sortOrder})>[];
        for (final item in updated) {
          if (item.headerPeriod != null) {
            currentPeriod = item.headerPeriod!;
          } else {
            if (item.groupName == moved.groupName) newMovedPeriod = currentPeriod;
            orderedWeeks.add((
              groupName: item.groupName!,
              period: currentPeriod,
              sortOrder: order++,
            ));
          }
        }

        await widget.state.reorderLessonWeeks(orderedWeeks);
        if (newMovedPeriod != null && newMovedPeriod != oldPeriod) {
          _toast('Moved "${moved.groupName}" to ${_periodTitle(newMovedPeriod)}.');
        }
      },
      itemBuilder: (context, index) {
        final item = entries[index];
        if (item.headerPeriod != null) {
          final p = item.headerPeriod!;
          return _buildPeriodHeader(
            p,
            keysByPeriod[p]!.length,
            key: ValueKey('period_hdr_${p.name}'),
            showDropHint: true,
          );
        }
        final groupName = item.groupName!;
        return _buildWeekGroupCard(
          key: ValueKey('week_$groupName'),
          groupName: groupName,
          lessonsInGroup: groupedLessons[groupName]!,
          defaultExpanded: groupName == firstGroupKey,
          isTeacher: isTeacher,
          dragIndex: index,
        );
      },
    );
  }

  Widget _buildWeekGroupCard({
    required Key key,
    required String groupName,
    required List<Lesson> lessonsInGroup,
    required bool defaultExpanded,
    required bool isTeacher,
    required int? dragIndex,
  }) {
    final isExpanded = _expandedGroups[groupName] ?? defaultExpanded;
    final groupDrafts = lessonsInGroup.where((l) => !l.isPublished).length;
    final statusLabel = groupDrafts == 0
        ? 'Published'
        : groupDrafts == lessonsInGroup.length
            ? 'Draft'
            : 'Mixed';
    final statusBg =
        statusLabel == 'Published' ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB);
    final statusFg =
        statusLabel == 'Published' ? const Color(0xFF065F46) : const Color(0xFF92400E);
    final resourceCount = lessonsInGroup.fold(0, (sum, l) => sum + l.resources.length);
    final itemsLabel = resourceCount > 0 ? resourceCount : lessonsInGroup.length;
    final statusText = groupDrafts == 0
        ? 'Visible to students'
        : groupDrafts == lessonsInGroup.length
            ? 'Not visible to students'
            : '$groupDrafts drafts';

    final linkedActs = <String, Activity>{};
    for (final l in lessonsInGroup) {
      final act = _linkedActivityFor(l, isTeacher);
      if (act != null) linkedActs[act.id] = act;
    }
    final hasQuiz = linkedActs.values.any(
      (a) => a.questions.isNotEmpty || a.activityType.toLowerCase().contains('quiz'),
    );
    final actBadgeLabel = linkedActs.isEmpty
        ? null
        : linkedActs.length == 1
            ? (hasQuiz ? '1 Quiz' : '1 Activity')
            : '${linkedActs.length} Activities';

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _expandedGroups[groupName] = !isExpanded;
              });
            },
            borderRadius: isExpanded
                ? const BorderRadius.only(
                    topLeft: Radius.circular(11),
                    topRight: Radius.circular(11),
                  )
                : BorderRadius.circular(11),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  if (dragIndex != null) ...[
                    ReorderableDragStartListener(
                      index: dragIndex,
                      child: Tooltip(
                        message: 'Drag to reorder week or move across periods',
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.drag_indicator,
                              size: 20,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          groupName,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$itemsLabel items${actBadgeLabel != null ? ' • $actBadgeLabel assigned' : ''} • $statusText',
                          style:
                              GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  if (actBadgeLabel != null) ...[
                    const SizedBox(width: 6),
                    _statChip(
                      actBadgeLabel,
                      const Color(0xFFFEF2F2),
                      const Color(0xFF9E0B0F),
                    ),
                  ],
                  const SizedBox(width: 8),
                  _statChip(statusLabel, statusBg, statusFg),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
              child: Column(
                children: [
                  for (var i = 0; i < lessonsInGroup.length; i++) ...[
                    if (i > 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                      ),
                    _buildLessonCard(lessonsInGroup[i], isTeacher),
                  ],
                ],
              ),
            ),
          ],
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

  Widget _statCard({
    required double width,
    required String label,
    required Widget trailing,
    required String value,
    required String sub,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(label,
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B))),
              const Spacer(),
              trailing,
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              Text(sub,
                  style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF94A3B8))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statChip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  Widget _filterPill(String label, int count) {
    final selected = _filter == label;
    return InkWell(
      onTap: () => setState(() => _filter = label),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF9E0B0F) : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: selected ? const Color(0xFF9E0B0F) : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          '$label ($count)',
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  String _resExt(String res) {
    final uri = Uri.tryParse(res);
    final path = (uri?.path ?? res).toLowerCase();
    final dot = path.lastIndexOf('.');
    return dot >= 0 ? path.substring(dot + 1) : '';
  }

  String _resName(String res) {
    final uri = Uri.tryParse(res);
    var seg = (uri != null && uri.pathSegments.isNotEmpty) ? uri.pathSegments.last : res;
    try {
      seg = Uri.decodeComponent(seg);
    } catch (_) {}
    return seg.isEmpty ? res : seg;
  }

  bool _isVideoExt(String e) => ['mp4', 'mov', 'webm', 'mkv', 'avi'].contains(e);

  String _resTypeLabel(String res) {
    final e = _resExt(res);
    if (_isVideoExt(e)) return 'Video';
    if (e == 'pdf') return 'PDF';
    if (['zip', 'rar', '7z'].contains(e)) return 'ZIP';
    if (['doc', 'docx'].contains(e)) return 'DOC';
    if (['ppt', 'pptx'].contains(e)) return 'Slides';
    if (['png', 'jpg', 'jpeg', 'gif', 'webp'].contains(e)) return 'Image';
    if (['py', 'dart', 'js', 'ts', 'java', 'cpp', 'c', 'json', 'html', 'css'].contains(e)) {
      return 'Code';
    }
    return e.isNotEmpty ? e.toUpperCase() : 'Link';
  }

  String _resActionLabel(String res) {
    final e = _resExt(res);
    if (_isVideoExt(e)) return 'Watch';
    if (['zip', 'rar', '7z'].contains(e)) return 'Download';
    return 'Preview';
  }

  Widget _buildResourceRow(String res) {
    final type = _resTypeLabel(res);
    final (icon, tileBg, tileFg) = switch (type) {
      'Video' => (Icons.play_circle_outline, const Color(0xFFECFDF5), const Color(0xFF065F46)),
      'PDF' || 'DOC' || 'Slides' =>
        (Icons.description_outlined, const Color(0xFFFEF2F2), const Color(0xFF9E0B0F)),
      'Image' => (Icons.image_outlined, const Color(0xFFFFFBEB), const Color(0xFF92400E)),
      'Code' || 'ZIP' => (Icons.code, const Color(0xFFF1F5F9), const Color(0xFF475569)),
      _ => (Icons.link_outlined, const Color(0xFFF1F5F9), const Color(0xFF475569)),
    };
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tileBg, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: tileFg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _resName(res),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 13, fontWeight: FontWeight.w500, color: const Color(0xFF0F172A)),
              ),
              Text(
                type,
                style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: () => _openResource(res),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(0, 32),
            textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          child: Text(_resActionLabel(res)),
        ),
      ],
    );
  }

  Widget _buildLessonCard(Lesson lesson, bool isTeacher) {
    final linkedActivity = _linkedActivityFor(lesson, isTeacher);
    final isQuiz = linkedActivity != null &&
        (linkedActivity.questions.isNotEmpty ||
            linkedActivity.activityType.toLowerCase().contains('quiz'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Transform.scale(
              scale: 1.05,
              child: Checkbox(
                activeColor: const Color(0xFF9E0B0F),
                value: lesson.isCompleted,
                onChanged: (val) async {
                  final updatedLesson = lesson.copyWith(isCompleted: val ?? false);
                  await widget.state.updateLesson(updatedLesson);
                  if (!mounted) return;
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
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lesson.title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0F172A),
                            decoration:
                                lesson.isCompleted ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      if (lesson.isCompleted) ...[
                        const SizedBox(width: 8),
                        _statChip(
                            'Completed', const Color(0xFFECFDF5), const Color(0xFF065F46)),
                      ],
                      if (!lesson.isPublished) ...[
                        const SizedBox(width: 8),
                        _statChip(
                            'Draft', const Color(0xFFFFFBEB), const Color(0xFF92400E)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  _LinkifiedText(
                    text: lesson.description.isNotEmpty
                        ? lesson.description
                        : 'No description provided for this lesson module.',
                    onOpenUrl: _openResource,
                  ),
                ],
              ),
            ),
            if (isTeacher) ...[
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 19, color: Color(0xFF9E0B0F)),
                onPressed: () => _showLessonDialog(lesson: lesson),
                tooltip: 'Edit outline',
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 19, color: Color(0xFFE11D48)),
                onPressed: () => _confirmDeleteLesson(lesson.id, lesson.title),
                tooltip: 'Delete outline',
              ),
            ],
          ],
        ),
        if (lesson.resources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(44, 12, 0, 0),
            child: Column(
              children: [
                for (var i = 0; i < lesson.resources.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _buildResourceRow(lesson.resources[i]),
                ],
              ],
            ),
          ),
        if (linkedActivity != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(44, 12, 0, 0),
            child: InkWell(
              onTap: () => widget.state.navigateTo(isTeacher ? 'activities' : 'student-view'),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Icon(
                            isQuiz ? Icons.quiz_outlined : Icons.assignment_outlined,
                            size: 17,
                            color: const Color(0xFF9E0B0F),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    isQuiz ? 'ASSIGNED QUIZ' : 'ASSIGNED ACTIVITY',
                                    style: GoogleFonts.inter(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.4,
                                      color: const Color(0xFF9E0B0F),
                                    ),
                                  ),
                                  _statChip(
                                    _periodTitle(linkedActivity.period),
                                    Colors.white,
                                    const Color(0xFF475569),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                linkedActivity.title,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${linkedActivity.categoryName} • ${linkedActivity.hps.toInt()} PTS'
                                '${linkedActivity.date.isNotEmpty ? ' • Due ${formatRawDateTime(linkedActivity.date)}' : ''}',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          widget.state.navigateTo(isTeacher ? 'activities' : 'student-view'),
                      icon: Icon(
                        isTeacher ? Icons.open_in_new : Icons.arrow_forward,
                        size: 14,
                      ),
                      label: Text(
                        isTeacher
                            ? 'Open Classwork'
                            : (isQuiz ? 'Take Quiz' : 'View Task'),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF9E0B0F),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF9E0B0F)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(0, 32),
                        textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}


class _LinkifiedText extends StatefulWidget {
  final String text;
  final ValueChanged<String> onOpenUrl;

  const _LinkifiedText({required this.text, required this.onOpenUrl});

  @override
  State<_LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<_LinkifiedText> {
  static final _urlRegex = RegExp(r'https?://[^\s<>"]+');
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant _LinkifiedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _disposeRecognizers();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final baseStyle = GoogleFonts.inter(
      fontSize: 13.5,
      color: const Color(0xFF475569),
      height: 1.5,
    );
    final linkStyle = GoogleFonts.inter(
      fontSize: 13.5,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF9E0B0F),
      decoration: TextDecoration.underline,
      decorationColor: const Color(0xFF9E0B0F),
      height: 1.5,
    );

    final spans = <InlineSpan>[];
    int cursor = 0;
    for (final match in _urlRegex.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }
      var url = match.group(0)!;
      var trailing = '';
      while (url.isNotEmpty && '.,;:!?)'.contains(url[url.length - 1])) {
        trailing = url[url.length - 1] + trailing;
        url = url.substring(0, url.length - 1);
      }
      final recognizer = TapGestureRecognizer()..onTap = () => widget.onOpenUrl(url);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: url,
          style: linkStyle,
          mouseCursor: SystemMouseCursors.click,
          recognizer: recognizer,
        ),
      );
      if (trailing.isNotEmpty) {
        spans.add(TextSpan(text: trailing));
      }
      cursor = match.end;
    }
    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
