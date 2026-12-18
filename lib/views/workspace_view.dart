import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/grade_calculation_service.dart';
import '../services/supabase_service.dart';
import '../utils/date_format.dart';
import '../widgets/linkified_text.dart';
import 'package:url_launcher/url_launcher.dart';


class WorkspaceView extends StatefulWidget {
  final Function(String) onNavigate;
  final AppStateController state;

  const WorkspaceView({
    Key? key,
    required this.onNavigate,
    required this.state,
  }) : super(key: key);

  @override
  State<WorkspaceView> createState() => _WorkspaceViewState();
}

class _WorkspaceViewState extends State<WorkspaceView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _annTitleCtrl = TextEditingController();
  final _annContentCtrl = TextEditingController();
  String _annCategory = 'General';
  bool _annPostToAll = false;
  final Set<String> _annSelectedSections = {};
  bool _annInitialized = false;
  static const _annCategories = ['General', 'Reminder', 'Exam / Quiz', 'Schedule', 'Lab Activity'];

  Section get _activeSection {
    final sections = widget.state.activeCourseSections;
    return sections.firstWhere(
      (s) => s.id == widget.state.activeSectionId,
      orElse: () => sections.isNotEmpty ? sections.first : const Section(id: '', name: '301', courseId: 'math201', inviteCode: 'MATH-201-301'),
    );
  }

  Course get _activeCourse => widget.state.activeCourse;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    widget.state.addListener(_onStateChange);
    // Trigger an initial refresh to ensure section-specific data is fresh
    widget.state.refreshAllData();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChange);
    _annTitleCtrl.dispose();
    _annContentCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _showAddSectionDialog() {
    final TextEditingController controller = TextEditingController();
    
    // Find active course ID
    final activeSecIdx = widget.state.sections.indexWhere((s) => s.id == widget.state.activeSectionId);
    final courseId = activeSecIdx != -1 ? widget.state.sections[activeSecIdx].courseId : 'math201';

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'Create New Course Section',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Partition rosters, attendance, activities, and grades. Students can join directly using the generated section code.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: controller,
                autofocus: true,
                style: GoogleFonts.inter(fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Section Name (e.g. 308, 309)',
                  hintText: 'Enter section name',
                  labelStyle: GoogleFonts.inter(fontSize: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.inter(color: const Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = controller.text.trim();
                if (name.isNotEmpty) {
                  final sectionId = '$courseId-${name.toLowerCase()}';
                  final inviteCode = '${courseId.toUpperCase()}-$name';
                  
                  await widget.state.addSection(
                    id: sectionId,
                    name: name,
                    courseId: courseId,
                    inviteCode: inviteCode,
                  );
                  
                  setState(() {});
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Section $name created! Share invite code $inviteCode to self-enroll students.'),
                      backgroundColor: const Color(0xFF059669),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9E0B0F),
                foregroundColor: Colors.white,
              ),
              child: const Text('Add Section'),
            ),
          ],
        );
      },
    );
  }

  void _postAnnouncement() async {
    final title = _annTitleCtrl.text.trim();
    final content = _annContentCtrl.text.trim();
    if (title.isEmpty || content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter an announcement title and message.'),
          backgroundColor: Color(0xFFE11D48),
        ),
      );
      return;
    }
    final wasAllSections = _annPostToAll;
    final sectionsCount = widget.state.activeSubjectSections.length;
    final activeSecIdx =
        widget.state.sections.indexWhere((s) => s.id == widget.state.activeSectionId);
    final courseId =
        activeSecIdx != -1 ? widget.state.sections[activeSecIdx].courseId : 'math201';
    final ann = Announcement(
      id: 'ann-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      content: content,
      createdAt: DateTime.now().toIso8601String(),
      category: _annCategory,
      sectionId: widget.state.activeSectionId,
      courseId: courseId,
    );
    final sectionIds =
        _annSelectedSections.isEmpty ? {widget.state.activeSectionId} : _annSelectedSections;
    await widget.state.addAnnouncement(ann,
        allSections: wasAllSections, sectionIds: sectionIds);
    if (!mounted) return;
    setState(() {
      _annTitleCtrl.clear();
      _annContentCtrl.clear();
      _annCategory = 'General';
      _annPostToAll = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(wasAllSections
            ? 'Announcement "${ann.title}" published to all $sectionsCount sections!'
            : 'Announcement "${ann.title}" published!'),
        backgroundColor: const Color(0xFF059669),
      ),
    );
  }

  Widget _headerChip(String label, Color bg, Color fg, {bool dot = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
                fontSize: 10.5, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }

  Widget _codeChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(fontSize: 10.5, color: const Color(0xFF475569)),
      ),
    );
  }

  Widget _workspaceTab(IconData icon, String label, int? count) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text(
              '$count',
              style: GoogleFonts.jetBrainsMono(
                  fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF627188)),
            ),
          ],
        ],
      ),
    );
  }

  /// Wraps the selected text in [marker] so it renders highlighted.
  void _wrapSelection(TextEditingController controller, String marker) {
    final sel = controller.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final text = controller.text;
    controller.value = TextEditingValue(
      text: '${text.substring(0, sel.start)}$marker'
          '${text.substring(sel.start, sel.end)}$marker${text.substring(sel.end)}',
      selection: TextSelection.collapsed(offset: sel.end + marker.length * 2),
    );
  }

  Future<void> _openAnnouncementUrl(String raw) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.tryParse(raw.trim());
    var opened = false;
    try {
      opened = uri != null &&
          uri.hasScheme &&
          await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open: $raw')));
    }
  }

  Future<void> _showEditAnnouncementDialog(Announcement ann) async {
    final titleCtrl = TextEditingController(text: ann.title);
    final contentCtrl = TextEditingController(text: ann.content);
    var category = ann.category;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDlg) => AlertDialog(
          title: Text('Edit Announcement',
              style: GoogleFonts.plusJakartaSans(fontSize: 17, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Title')),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contentCtrl,
                    maxLines: 5,
                    decoration: const InputDecoration(
                        labelText: 'Content',
                        helperText: 'Wrap text in ==double equals== to highlight it.'),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setDlg(() => _wrapSelection(contentCtrl, '==')),
                      icon: const Icon(Icons.format_color_fill, size: 16),
                      label: const Text('Highlight selection'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in _annCategories)
                        ChoiceChip(
                          label: Text(c),
                          selected: category == c,
                          showCheckmark: false,
                          selectedColor: const Color(0xFFFEF2F2),
                          side: BorderSide(
                              color: category == c
                                  ? const Color(0xFF9E0B0F)
                                  : const Color(0xFFE2E8F0)),
                          labelStyle: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: category == c
                                ? const Color(0xFF9E0B0F)
                                : const Color(0xFF475569),
                          ),
                          onSelected: (_) => setDlg(() => category = c),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    final content = contentCtrl.text.trim();
    titleCtrl.dispose();
    contentCtrl.dispose();
    if (save != true || title.isEmpty || content.isEmpty) return;
    await widget.state.updateAnnouncement(Announcement(
      id: ann.id,
      title: title,
      content: content,
      createdAt: ann.createdAt,
      category: category,
      sectionId: ann.sectionId,
      courseId: ann.courseId,
    ));
    if (!mounted) return;
    setState(() {});
  }

  Widget _buildAnnouncementForm() {
    final subjectSections = widget.state.activeSubjectSections;
    if (!_annInitialized) {
      _annSelectedSections.add(widget.state.activeSectionId);
      _annInitialized = true;
    }
    Widget fieldLabel(String text) => Text(
          text,
          style: GoogleFonts.inter(
              fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Post Section Announcement',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 16, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
              ),
              Text(
                'Posting to ${_activeSection.name}',
                style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF627188)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          fieldLabel('Announcement Title'),
          const SizedBox(height: 6),
          TextField(
            controller: _annTitleCtrl,
            decoration: const InputDecoration(
                hintText: 'e.g., Midterm Lab Practical Guidelines & Room Assignment'),
          ),
          const SizedBox(height: 12),
          fieldLabel('Category'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _annCategories)
                ChoiceChip(
                  label: Text(c),
                  selected: _annCategory == c,
                  showCheckmark: false,
                  selectedColor: const Color(0xFFFEF2F2),
                  side: BorderSide(
                      color: _annCategory == c
                          ? const Color(0xFF9E0B0F)
                          : const Color(0xFFE2E8F0)),
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _annCategory == c ? const Color(0xFF9E0B0F) : const Color(0xFF475569),
                  ),
                  onSelected: (_) => setState(() => _annCategory = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          fieldLabel('Content'),
          const SizedBox(height: 6),
          TextField(
            controller: _annContentCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
                hintText: 'Write instructions, reminders, or updates for this section...',
                helperText: 'Wrap text in ==double equals== to highlight it.'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _wrapSelection(_annContentCtrl, '==')),
              icon: const Icon(Icons.format_color_fill, size: 16),
              label: const Text('Highlight selection'),
            ),
          ),
          if (subjectSections.length > 1) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _annPostToAll,
              onChanged: (v) => setState(() => _annPostToAll = v ?? false),
              title: Text('Post to all sections (${subjectSections.length})',
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500)),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: const Color(0xFF9E0B0F),
              dense: true,
            ),
            if (!_annPostToAll) ...[
              Text('Post to:',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final sec in subjectSections)
                    FilterChip(
                      label: Text(sec.name, style: GoogleFonts.inter(fontSize: 12)),
                      selected: _annSelectedSections.contains(sec.id),
                      onSelected: (on) => setState(() => on
                          ? _annSelectedSections.add(sec.id)
                          : _annSelectedSections.remove(sec.id)),
                      selectedColor: const Color(0xFFFEF2F2),
                      checkmarkColor: const Color(0xFF9E0B0F),
                    ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _postAnnouncement,
                icon: const Icon(Icons.send_outlined, size: 15),
                label: const Text('Post'),
              ),
            ],
          ),
        ],
      ),
    );
  }
  Widget _buildHeaderSectionSelector() {
    final isStudent = widget.state.currentRole == 'student';
    final sections = widget.state.activeCourseSections;
    final String activeId = isStudent
        ? (widget.state.currentStudent?.sectionId ?? '')
        : (sections.any((s) => s.id == widget.state.activeSectionId)
            ? widget.state.activeSectionId
            : (sections.isNotEmpty ? sections.first.id : ''));

    final activeSection = sections.firstWhere(
      (s) => s.id == activeId,
      orElse: () => sections.isNotEmpty
          ? sections.first
          : const Section(id: '', name: '301', courseId: 'math201', inviteCode: 'MATH-201-301'),
    );

    // Compute a safe activeId that's guaranteed to be in the items list
    final safeActiveId = sections.any((s) => s.id == activeId)
        ? activeId
        : (sections.isNotEmpty ? sections.first.id : '');

    String labelFor(Section sec) {
      final n = widget.state.studentCountForSection(sec.id);
      return '${sec.name} (${n == 1 ? '1 student' : '$n students'})';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isStudent || sections.isEmpty)
            Text(
              labelFor(activeSection),
              style: GoogleFonts.jetBrainsMono(
                  fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            )
          else
            DropdownButton<String>(
              value: safeActiveId,
              underline: const SizedBox(),
              icon: const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF475569)),
              style: GoogleFonts.jetBrainsMono(
                  fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
              items: sections
                  .map((sec) =>
                      DropdownMenuItem<String>(value: sec.id, child: Text(labelFor(sec))))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    widget.state.setActiveSection(val);
                  });
                }
              },
            ),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final isStudent = widget.state.currentRole == 'student';

    // Safely lock student's active section in state if mismatched
    if (isStudent && widget.state.currentStudent != null) {
      final studentSecId = widget.state.currentStudent!.sectionId;
      if (widget.state.activeSectionId != studentSecId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          widget.state.setActiveSection(studentSecId);
        });
      }
    }

    final activeSection = _activeSection;
    final activeCourse = _activeCourse;

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        _headerChip(activeCourse.semester.toUpperCase(),
                            const Color(0xFFFEF2F2), const Color(0xFF9E0B0F)),
                        _headerChip(activeCourse.schoolYear, const Color(0xFFF1F5F9),
                            const Color(0xFF475569)),
                        _headerChip('Active Workspace', const Color(0xFFECFDF5),
                            const Color(0xFF065F46),
                            dot: true),
                      ],
                    ),
                    if (isStudent)
                      ElevatedButton.icon(
                        onPressed: () => widget.onNavigate('student-grade-summary'),
                        icon: const Icon(Icons.assessment, size: 16),
                        label: const Text('My Grade Book'),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => widget.onNavigate('attendance'),
                            icon: const Icon(Icons.fact_check_outlined, size: 16),
                            label: const Text('Attendance'),
                          ),
                          ElevatedButton.icon(
                            onPressed: () => widget.onNavigate('gradebook'),
                            icon: const Icon(Icons.table_chart_outlined, size: 16),
                            label: const Text('Grade Sheet'),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  activeCourse.subject,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Active Section:',
                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                    ),
                    _buildHeaderSectionSelector(),
                  ],
                ),
                if (activeCourse.schedule.isNotEmpty ||
                    (!isStudent && activeSection.inviteCode.isNotEmpty)) ...[
                  const SizedBox(height: 12),
                  if (activeCourse.schedule.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.schedule_outlined,
                            size: 14, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            activeCourse.schedule,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.jetBrainsMono(
                                fontSize: 11.5, color: const Color(0xFF64748B)),
                          ),
                        ),
                      ],
                    ),
                  if (activeCourse.schedule.isNotEmpty &&
                      !isStudent &&
                      activeSection.inviteCode.isNotEmpty)
                    const SizedBox(height: 6),
                  if (!isStudent && activeSection.inviteCode.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.vpn_key_outlined, size: 13, color: Color(0xFF94A3B8)),
                        const SizedBox(width: 6),
                        Text(
                          activeSection.inviteCode,
                          style: GoogleFonts.jetBrainsMono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF9E0B0F)),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(
                                ClipboardData(text: activeSection.inviteCode));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Copied section invite code "${activeSection.inviteCode}" to clipboard!'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          },
                          child: const Icon(Icons.copy, size: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Custom Workspace Tabs
          Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              labelColor: const Color(0xFF9E0B0F),
              unselectedLabelColor: const Color(0xFF64748B),
              labelStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 14),
              unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 14),
              indicatorColor: const Color(0xFF9E0B0F),
              indicatorWeight: 2,
              tabs: [
                _workspaceTab(
                    Icons.campaign_outlined, 'Announcements', widget.state.announcements.length),
                _workspaceTab(Icons.menu_book_outlined, 'Lessons', widget.state.lessons.length),
                _workspaceTab(Icons.quiz_outlined, 'Activities',
                    widget.state.activities.where((a) => !a.id.startsWith('att_')).length),
                _workspaceTab(Icons.fact_check_outlined, 'Attendance', null),
                _workspaceTab(Icons.people_outline, 'Students', null),
                _workspaceTab(Icons.table_chart_outlined, 'Grades', null),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Tab views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildLessonsTab(),
                _buildActivitiesTab(),
                _buildAttendanceTab(),
                _buildStudentsTab(),
                _buildGradesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------- ACTIVITIES TAB ---

  Widget _buildActivitiesTab() {
    final activities = widget.state.activities
        .where((a) => !a.id.startsWith('att_'))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    if (activities.isEmpty) {
      return _tabEmptyState(
        icon: Icons.assignment_outlined,
        title: 'No activities for this section',
        message: 'Create a quiz, assignment, project or exam to start collecting scores.',
        actionLabel: 'Create Activity',
        onAction: () => widget.onNavigate('activities'),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: activities.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final act = activities[index];
        final due = DateTime.tryParse(act.date);
        final overdue = due != null && DateTime.now().isAfter(due);
        final scored = widget.state.scores
            .where((s) => s.activityId == act.id && (s.rawScore > 0 || s.answers.isNotEmpty))
            .length;
        final roster = widget.state.students.length;

        return InkWell(
          onTap: () {
            widget.state.pendingActivityId = act.id;
            widget.onNavigate('activities');
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            act.title,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (!act.isLive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: act.isScheduled
                                  ? const Color(0xFFDBEAFE)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              act.isScheduled ? 'SCHEDULED' : 'DRAFT',
                              style: GoogleFonts.inter(
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                color: act.isScheduled
                                    ? const Color(0xFF1E40AF)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${act.categoryName} · HPS ${act.hps.toInt()} · '
                      '${act.period == GradingPeriod.finalPeriod ? 'Final Term' : 'Midterm'}'
                      '${due == null ? '' : ' · due ${due.month}/${due.day}/${due.year}'}',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$scored / $roster graded',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: scored >= roster && roster > 0
                          ? const Color(0xFF047857)
                          : const Color(0xFF334155),
                    ),
                  ),
                  if (overdue && scored < roster)
                    Text(
                      'Past due',
                      style: GoogleFonts.inter(
                          fontSize: 11, color: const Color(0xFFDC2626)),
                    ),
                ],
              ),
            ],
          ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------- STUDENTS TAB ---

  Widget _buildStudentsTab() {
    final students = widget.state.students;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _studentsHeader(students),
        const SizedBox(height: 16),
        if (students.isEmpty)
          Expanded(
            child: _tabEmptyState(
              icon: Icons.people_outline,
              title: 'No students enrolled',
              message: 'Share the section join code "${_activeSection.inviteCode}" '
                  'so students can enrol themselves, or import the official GRC class list.',
              actionLabel: 'Copy join code',
              onAction: () {
                Clipboard.setData(ClipboardData(text: _activeSection.inviteCode));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Join code copied to clipboard.'),
                  backgroundColor: Color(0xFF059669),
                ));
              },
            ),
          )
        else
          Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: students.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final s = students[index];
              final term = GradeCalculationService.calculateTerm(
                studentId: s.studentId,
                sectionId: widget.state.activeSectionId,
                period: GradingPeriod.midterm,
                categories: widget.state.categories,
                activities: widget.state.activities,
                scores: widget.state.scores,
              );

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: const Color(0xFFF1F5F9),
                      child: Text(
                        s.name.isNotEmpty ? s.name.substring(0, 1).toUpperCase() : '?',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF9E0B0F),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${s.studentId}${s.email.isEmpty ? '' : ' · ${s.email}'}',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 11.5, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        term.effectiveWeight <= 0
                            ? 'Not yet graded'
                            : 'Midterm ${term.percentage.toStringAsFixed(1)}%'
                                '${term.isComplete ? '' : '*'}',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _studentsHeader(List<Student> students) {
    final section = _activeSection;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.vpn_key_outlined, size: 16, color: Color(0xFF9E0B0F)),
          Text(
            'Section ${section.name} · LEC ',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
          ),
          SelectableText(
            section.inviteCode,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          if (section.labInviteCode.isNotEmpty) ...[
            Text(
              '· LAB ',
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
            ),
            SelectableText(
              section.labInviteCode,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF0F172A),
              ),
            ),
          ],
          Text(
            '${students.length} enrolled',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF9E0B0F),
            ),
          ),
          Text(
            section.joinLocked ? 'Join code locked' : 'Join code open',
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: section.joinLocked ? const Color(0xFF92400E) : const Color(0xFF065F46),
            ),
          ),
          OutlinedButton(
            onPressed: () => widget.state.setSectionJoinLocked(section.id, !section.joinLocked),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            child: Text(section.joinLocked ? 'Unlock' : 'Lock',
                style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
          OutlinedButton.icon(
            onPressed: _showRosterImport,
            icon: const Icon(Icons.upload_file_outlined, size: 15),
            label: const Text('Import roster'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              foregroundColor: const Color(0xFF9E0B0F),
              side: const BorderSide(color: Color(0xFFFECDD3)),
            ),
          ),
        ],
      ),
    );
  }

  /// Paste-in import of the official GRC class list (`Student ID, Last Name, First Name`).
  void _showRosterImport() {
    final controller = TextEditingController();
    final section = _activeSection;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import official roster',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paste rows from the GRC class list — Student ID, Last Name, First Name. '
                'A leading row-number column and the header line are ignored.',
                style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 8,
                style: GoogleFonts.jetBrainsMono(fontSize: 12),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '2024-0001, DELA CRUZ, JUAN\n2024-0002, SANTOS, MARIA',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final result = await widget.state.importOfficialRosterText(
                sectionId: section.id,
                rawText: controller.text,
              );
              if (!mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(
                    'Roster imported — ${result.added} new, ${result.updated} updated, ${result.skipped} skipped.'),
                backgroundColor: const Color(0xFF059669),
              ));
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF9E0B0F),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Import'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Widget _tabEmptyState({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: const Color(0xFFCBD5E1)),
            const SizedBox(height: 14),
            Text(title,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF334155))),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B))),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: onAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF9E0B0F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
                child: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final isStudent = widget.state.currentRole == 'student';
    final isTeacher = widget.state.currentRole == 'teacher';
    final announcements = widget.state.announcements;

    return LayoutBuilder(
      builder: (context, constraints) {
        bool isWide = constraints.maxWidth > 850;

        final leftAnnouncements = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTeacher) ...[
              _buildAnnouncementForm(),
              const SizedBox(height: 16),
            ],
            if (announcements.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.campaign_outlined, size: 48, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 12),
                    Text(
                      'No announcements yet',
                      style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isTeacher ? 'Post the first announcement above.' : 'Stay tuned for updates from your professor.',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              )
            else
              ...announcements.map((ann) {
                final cat = ann.category;
                final catColor = cat.contains('Exam')
                    ? const Color(0xFFD97706)
                    : cat.contains('Lab')
                        ? const Color(0xFF059669)
                        : cat == 'Final Project'
                            ? const Color(0xFFD97706)
                            : cat == 'Midterm Milestone'
                                ? const Color(0xFF4F46E5)
                                : const Color(0xFF9E0B0F);
                final dt = DateTime.tryParse(ann.createdAt);
                final secName = widget.state.sections
                    .firstWhere((s) => s.id == ann.sectionId, orElse: () => _activeSection)
                    .name;
                final timeStr = dt == null
                    ? ann.createdAt
                    : '${formatDateTime(dt).replaceFirst(' at ', ' • ')} • Section $secName';

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: _buildAnnouncementItem(
                    ann.category,
                    timeStr,
                    ann.title,
                    ann.content,
                    catColor,
                    onEdit: isTeacher ? () => _showEditAnnouncementDialog(ann) : null,
                    onDelete: isTeacher
                        ? () async {
                            await widget.state.deleteAnnouncement(ann.id);
                            setState(() {});
                          }
                        : null,
                  ),
                );
              }).toList(),
            ],
          );
        final rightStats = Column(
          children: [
            _buildWorkspaceStatsCard(),
            const SizedBox(height: 16),
            if (!isStudent) ...[
              _buildSectionsRosterLedgerCard(),
            ],
          ],
        );

        Widget content;
        if (isWide) {
          content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: leftAnnouncements,
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 1,
                child: rightStats,
              ),
            ],
          );
        } else {
          content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leftAnnouncements,
              const SizedBox(height: 24),
              rightStats,
            ],
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: content,
        );
      },
    );
  }

  Widget _buildAnnouncementItem(String badge, String time, String title, String body,
      Color badgeColor,
      {VoidCallback? onDelete, VoidCallback? onEdit}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(time,
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 11, color: const Color(0xFF94A3B8))),
                  if (onEdit != null) ...[
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: onEdit,
                      child: const Icon(Icons.edit_outlined,
                          size: 16, color: Color(0xFF94A3B8)),
                    ),
                  ],
                  if (onDelete != null) ...[
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: onDelete,
                      child: const Icon(Icons.delete_outline,
                          size: 16, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          LinkifiedText(
            text: body,
            onOpenUrl: _openAnnouncementUrl,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              color: const Color(0xFF475569),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildWorkspaceStatsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Section Quick Stats',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              _headerChip(_activeSection.name, const Color(0xFFF1F5F9),
                  const Color(0xFF475569)),
            ],
          ),
          const SizedBox(height: 16),
          _buildStatTile(Icons.menu_book_outlined, const Color(0xFFFEF2F2),
              const Color(0xFF9E0B0F), 'Syllabus Modules', '${_activeCourse.modules.length}'),
          const Divider(height: 20, color: Color(0xFFF1F5F9)),
          _buildStatTile(Icons.people_outline, const Color(0xFFECFDF5),
              const Color(0xFF065F46), 'Active Section Roster', '${widget.state.students.length}'),
          const Divider(height: 20, color: Color(0xFFF1F5F9)),
          _buildStatTile(
              Icons.fact_check_outlined,
              const Color(0xFFFFFBEB),
              const Color(0xFF92400E),
              'Graded Section Items',
              '${widget.state.activities.where((a) => !a.id.startsWith('att_')).length}'),
        ],
      ),
    );
  }
  Widget _buildSectionsRosterLedgerCard() {
    final isStudent = widget.state.currentRole == 'student';
    final sections = widget.state.activeCourseSections;
    final subject = _activeCourse.subject;
    final code =
        subject.contains(':') ? subject.split(':').first.trim() : _activeCourse.inviteCode;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Course Sections & Codes',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$code • ${sections.length} sections',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF627188)),
                    ),
                  ],
                ),
              ),
              if (!isStudent)
                OutlinedButton.icon(
                  onPressed: _showAddSectionDialog,
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Add'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 32),
                    textStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ...sections.map((sec) {
            final int count = widget.state.studentCountForSection(sec.id);
            final bool isActive = widget.state.activeSectionId == sec.id;

            return InkWell(
              onTap: isStudent
                  ? null // Disable section switching for students
                  : () {
                      setState(() {
                        widget.state.setActiveSection(sec.id);
                      });
                    },
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isActive ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isActive ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0),
                    width: isActive ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                sec.name,
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: isActive
                                      ? const Color(0xFF0F172A)
                                      : const Color(0xFF475569),
                                ),
                              ),
                              if (isActive) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'ACTIVE',
                                    style: GoogleFonts.inter(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (sec.inviteCode.isNotEmpty || sec.labInviteCode.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (sec.inviteCode.isNotEmpty)
                                  _codeChip('LEC: ${sec.inviteCode}'),
                                if (sec.labInviteCode.isNotEmpty)
                                  _codeChip('LAB: ${sec.labInviteCode}'),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      '$count enrolled',
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 11.5, color: const Color(0xFF627188)),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
  Widget _buildStatTile(
      IconData icon, Color tileBg, Color tileFg, String label, String value) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tileBg, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: tileFg),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label,
              style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569))),
        ),
        Text(
          value,
          style: GoogleFonts.jetBrainsMono(
              fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
        ),
      ],
    );
  }
  void _showLessonDialog({Lesson? existingLesson}) {
    final isEdit = existingLesson != null;
    final TextEditingController titleController = TextEditingController(text: existingLesson?.title ?? '');
    final TextEditingController descController = TextEditingController(text: existingLesson?.description ?? '');
    final TextEditingController durationController = TextEditingController(text: existingLesson?.duration ?? 'Week 1');
    
    List<String> attachedFiles = List.from(existingLesson?.resources ?? []);
    // Default related activity selection (supports multiple linked activities).
    final Set<String> selectedActivityIds = (existingLesson?.linkedActivityIds ?? const <String>[])
        .where((id) =>
            !id.startsWith('att_') &&
            widget.state.activities.any((a) => a.id == id))
        .toSet();
    final selectableActivities =
        widget.state.activities.where((a) => !a.id.startsWith('att_')).toList();
    bool published = existingLesson?.isPublished ?? true;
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
              title: Text(
                isEdit ? 'Edit Lesson Outline' : 'Add Lesson Outline',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 600,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: titleController,
                        style: GoogleFonts.inter(fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Lesson Title',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descController,
                        maxLines: 2,
                        style: GoogleFonts.inter(fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: durationController,
                              style: GoogleFonts.inter(fontSize: 14),
                              decoration: InputDecoration(
                                labelText: 'Duration / Week (e.g. Week 1)',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Related Activities (select one or more)',
                          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (selectableActivities.isEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('No classwork activities yet.',
                              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final a in selectableActivities)
                              FilterChip(
                                label: Text(a.title, style: GoogleFonts.inter(fontSize: 12)),
                                selected: selectedActivityIds.contains(a.id),
                                onSelected: (on) => setDialogState(() {
                                  if (on) {
                                    selectedActivityIds.add(a.id);
                                  } else {
                                    selectedActivityIds.remove(a.id);
                                  }
                                }),
                                selectedColor: const Color(0xFFFEF2F2),
                                checkmarkColor: const Color(0xFF9E0B0F),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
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
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: GoogleFonts.inter(color: const Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty) return;

                    final activeSecIdx = widget.state.sections.indexWhere((s) => s.id == widget.state.activeSectionId);
                    final courseId = activeSecIdx != -1 ? widget.state.sections[activeSecIdx].courseId : 'math201';

                    final links = attachedFiles;

                    final linkedIds = selectedActivityIds.toList();
                    final newLesson = Lesson(
                      id: isEdit ? existingLesson.id : 'l-${DateTime.now().millisecondsSinceEpoch}',
                      title: title,
                      description: descController.text.trim(),
                      duration: durationController.text.trim(),
                      resources: links,
                      isCompleted: existingLesson?.isCompleted ?? false,
                      isPublished: published,
                      learningObjectives: '',
                      relatedActivityId: linkedIds.isNotEmpty ? linkedIds.first : '',
                      relatedActivityIds: linkedIds,
                      sectionId: widget.state.activeSectionId,
                      courseId: courseId,
                    );

                    final ok = isEdit
                        ? await widget.state.updateLesson(newLesson)
                        : await widget.state.addLesson(
                            newLesson,
                            allSections: postToAllSections,
                            sectionIds: selectedSectionIds,
                          );
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Failed to save lesson. Please try again.'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    setState(() {});
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Lesson "${newLesson.title}" saved successfully!'),
                        backgroundColor: const Color(0xFF059669),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF9E0B0F),
                    foregroundColor: Colors.white,
                  ),
                  child: Text(isEdit ? 'Save Changes' : 'Create Lesson'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildLessonCard(Lesson lesson, bool isTeacher) {
    final linkedIds = lesson.linkedActivityIds.toSet();
    final linkedActivities = widget.state.activities
        .where((a) => linkedIds.contains(a.id) && !a.id.startsWith('att_'))
        .toList();

    String activityScoreText(Activity activity) {
      if (isTeacher || widget.state.currentStudent == null) return '';
      final scoreMatch = widget.state.scores.firstWhere(
        (sc) => sc.studentId == widget.state.currentStudent!.studentId && sc.activityId == activity.id,
        orElse: () => const GradeRecord(studentId: '', activityId: '', rawScore: -1),
      );
      if (scoreMatch.rawScore == -1) return '';
      return ' | Score: ${scoreMatch.rawScore.toInt()}/${activity.hps.toInt()}';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 6,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: ExpansionTile(
        key: PageStorageKey<String>(lesson.id),
        leading: isTeacher
            ? Icon(Icons.school, color: lesson.isCompleted ? const Color(0xFF059669) : const Color(0xFF9E0B0F))
            : Checkbox(
                value: lesson.isCompleted,
                activeColor: const Color(0xFF9E0B0F),
                onChanged: (val) async {
                  if (val != null) {
                    await widget.state.updateLesson(lesson.copyWith(isCompleted: val));
                    setState(() {});
                  }
                },
              ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                lesson.duration,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0369A1),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                lesson.title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            lesson.description.isNotEmpty ? lesson.description : 'Click to view learning materials and resource files.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
          ),
        ),
        trailing: isTeacher
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, size: 18, color: Color(0xFF9E0B0F)),
                    onPressed: () => _showLessonDialog(existingLesson: lesson),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Lesson Outline'),
                          content: const Text('Are you sure you want to delete this lesson topic permanently?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await widget.state.deleteLesson(lesson.id);
                        setState(() {});
                      }
                    },
                  ),
                ],
              )
            : null,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 24.0, right: 24.0, bottom: 24.0, top: 8.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),
                const SizedBox(height: 12),

                // Description
                if (lesson.description.isNotEmpty) ...[
                  Text(
                    'Topic Description',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lesson.description,
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), height: 1.4),
                  ),
                  const SizedBox(height: 16),
                ],

                // Learning Objectives
                if (lesson.learningObjectives.isNotEmpty) ...[
                  Text(
                    'Learning Objectives',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: lesson.learningObjectives
                          .split('\n')
                          .map((objective) => Padding(
                                padding: const EdgeInsets.only(bottom: 4.0),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)),
                                    Expanded(
                                      child: Text(
                                        objective.trim(),
                                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                                      ),
                                    ),
                                  ],
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Related Assessment Quiz/Assignment badges
                if (linkedActivities.isNotEmpty) ...[
                  Text(
                    'Course Assessment Connection',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  for (final activity in linkedActivities)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        onTap: () {
                          _tabController.animateTo(2); // Swaps to Grades & Activities tab
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.assignment, size: 18, color: Color(0xFF4F46E5)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${activity.title} (HPS: ${activity.hps.toInt()})'
                                  '${activityScoreText(activity)}',
                                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B)),
                                ),
                              ),
                              const Icon(Icons.arrow_forward_ios, size: 12, color: Color(0xFF94A3B8)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                ],

                // Attachments or slide resources
                if (lesson.resources.isNotEmpty) ...[
                  Text(
                    'Learning Materials & Resources',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF334155)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: lesson.resources.map((url) {
                      final name = url.split('/').last;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: InkWell(
                          onTap: () async {
                            final String urlString = url.trim();
                            if (urlString.isEmpty) return;
                            
                            Uri? uri;
                            if (urlString.startsWith('http://') || urlString.startsWith('https://')) {
                              uri = Uri.tryParse(urlString);
                            } else {
                              uri = Uri.tryParse(urlString);
                            }

                            if (uri != null && uri.hasScheme) {
                              try {
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                                } else {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Could not open resource: $url')),
                                    );
                                  }
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Error opening resource: $e')),
                                  );
                                }
                              }
                            } else {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Opening mock/local resource: $url'),
                                    backgroundColor: const Color(0xFF059669),
                                  ),
                                );
                              }
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.attach_file, size: 14, color: Color(0xFF475569)),
                              const SizedBox(width: 4),
                              Text(
                                name,
                                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildLessonsTab() {
    final isTeacher = widget.state.currentRole == 'teacher';
    final lessons = widget.state.lessons;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Syllabus & Lesson Outline',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Organized modules and weekly lessons linked to assessments.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
              if (isTeacher)
                ElevatedButton.icon(
                  onPressed: () => _showLessonDialog(),
                  icon: const Icon(Icons.add_task, size: 16),
                  label: const Text('Add Lesson Outline'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF9E0B0F),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          if (lessons.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.menu_book, size: 64, color: Color(0xFFCBD5E1)),
                  const SizedBox(height: 16),
                  Text(
                    'No Lesson Outlines Posted',
                    style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF475569)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isTeacher
                        ? 'Click the button above to seed your first interactive lesson topic.'
                        : 'Your teacher has not uploaded any lesson outline schedules yet.',
                    style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF94A3B8)),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: lessons.length,
              itemBuilder: (context, index) {
                final lesson = lessons[index];
                return _buildLessonCard(lesson, isTeacher);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildGradesTab() {
    final isTeacher = widget.state.currentRole == 'teacher';
    final studentId = widget.state.currentStudent?.studentId ?? '2026-0001';
    final activities = widget.state.activities;

    if (isTeacher) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Assessment Matrix for ${_activeCourse.subject}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Manage assessments, highest possible scores (HPS) and student submissions checking.',
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: () => widget.onNavigate('activities'),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('+ Create Activity'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF9E0B0F),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => widget.onNavigate('submission-checking'),
                icon: const Icon(Icons.checklist, size: 16),
                label: const Text('Evaluate Submissions'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF475569),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Student View of Grades and Activities Tab
    final midtermPercent = GradeCalculationService.calculateTermTotal(
      studentId: studentId,
      sectionId: widget.state.activeSectionId,
      period: GradingPeriod.midterm,
      categories: widget.state.categories,
      activities: widget.state.activities,
      scores: widget.state.scores,
    );

    final finalPercent = GradeCalculationService.calculateTermTotal(
      studentId: studentId,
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

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Standing Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF9E0B0F), Color(0xFF0F172A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MY SEMESTER STANDING',
                      style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFFFEF2F2)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${grandFinalPercent.toStringAsFixed(1)}%',
                      style: GoogleFonts.plusJakartaSans(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    Text(
                      'Equivalent Grade: ${equivRecord.numeric.toStringAsFixed(2)} (${equivRecord.remarks})',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFFFEF2F2)),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Midterm standing: ${midtermPercent.toStringAsFixed(1)}%',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFFEF2F2)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Final standing: ${finalPercent.toStringAsFixed(1)}%',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFFEF2F2)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'Section Gradebook Ledger',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 12),

          // Activities Roster
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activities.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final activity = activities[index];
                final scoreMatch = widget.state.scores.firstWhere(
                  (sc) => sc.studentId == studentId && sc.activityId == activity.id,
                  orElse: () => const GradeRecord(studentId: '', activityId: '', rawScore: -1),
                );

                final hasScore = scoreMatch.rawScore != -1;
                final double scorePercent = hasScore ? (scoreMatch.rawScore / activity.hps) * 100.0 : 0.0;

                return Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activity.title,
                            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Category: ${activity.categoryName} | Grading Period: ${activity.period == GradingPeriod.midterm ? 'Midterm' : 'Finals'}',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            hasScore ? '${scoreMatch.rawScore.toInt()} / ${activity.hps.toInt()}' : 'Pending / Not Submitted',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: hasScore ? const Color(0xFF059669) : const Color(0xFF94A3B8),
                            ),
                          ),
                          if (hasScore) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${scorePercent.toStringAsFixed(1)}%',
                              style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceTab() {
    final isTeacher = widget.state.currentRole == 'teacher';
    final studentId = widget.state.currentStudent?.studentId ?? '2026-0001';
    final sessions = widget.state.attendanceSessions;

    if (isTeacher) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Attendance Sessions Logs',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Create daily attendance sheets that map into active grading categories.',
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => widget.onNavigate('attendance'),
            icon: const Icon(Icons.border_color, size: 16),
            label: const Text('Update Attendance Grid'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF9E0B0F),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      );
    }

    // Student Attendance Ledger View!
    int presentCount = 0;
    int lateCount = 0;
    int absentCount = 0;
    int excusedCount = 0;

    for (var s in sessions) {
      final status = s.records[studentId];
      if (status == AttendanceStatus.present) presentCount++;
      if (status == AttendanceStatus.late) lateCount++;
      if (status == AttendanceStatus.absent) absentCount++;
      if (status == AttendanceStatus.excused) excusedCount++;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stats Row
          Row(
            children: [
              Expanded(child: _buildAttendanceStatPill('Present', presentCount, const Color(0xFF059669))),
              const SizedBox(width: 8),
              Expanded(child: _buildAttendanceStatPill('Late', lateCount, Colors.orange)),
              const SizedBox(width: 8),
              Expanded(child: _buildAttendanceStatPill('Absent', absentCount, Colors.red)),
              const SizedBox(width: 8),
              Expanded(child: _buildAttendanceStatPill('Excused', excusedCount, Colors.blue)),
            ],
          ),
          const SizedBox(height: 24),

          Text(
            'Attendance Sessions History',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
          ),
          const SizedBox(height: 12),

          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sessions.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final session = sessions[index];
                final status = session.records[studentId];

                String statusText = 'Not Logged';
                Color pillColor = Colors.grey;
                if (status == AttendanceStatus.present) {
                  statusText = 'PRESENT';
                  pillColor = const Color(0xFF059669);
                } else if (status == AttendanceStatus.late) {
                  statusText = 'LATE';
                  pillColor = Colors.orange;
                } else if (status == AttendanceStatus.absent) {
                  statusText = 'ABSENT';
                  pillColor = Colors.red;
                } else if (status == AttendanceStatus.excused) {
                  statusText = 'EXCUSED';
                  pillColor = Colors.blue;
                }

                return Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.title,
                            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Session Date: ${session.date}',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: pillColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pillColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          statusText,
                          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: pillColor),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceStatPill(String title, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Text(
            count.toString(),
            style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
