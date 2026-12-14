import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/syllabus_model.dart';
import '../services/export_service.dart';
import '../state/app_state.dart';
import '../utils/date_format.dart';

class SyllabusView extends StatefulWidget {
  final AppStateController state;
  final Function(String) onNavigate;

  const SyllabusView({
    Key? key,
    required this.state,
    required this.onNavigate,
  }) : super(key: key);

  @override
  State<SyllabusView> createState() => _SyllabusViewState();
}

class _SyllabusViewState extends State<SyllabusView> {
  static const _crimson = Color(0xFF9E0B0F);
  static const _crimsonSoft = Color(0xFFFEF2F2);
  static const _teal = Color(0xFF0F766E);
  static const _tealSoft = Color(0xFFF0FDFA);
  static const _onSurface = Color(0xFF0F172A);
  static const _muted = Color(0xFF475569);
  static const _subtle = Color(0xFF627188);
  static const _border = Color(0xFFE2E8F0);
  static const _bg = Color(0xFFF8FAFC);

  String _loadedSubjectCode = '';
  int? _viewingVersionNumber;
  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;

  // Scalar controllers
  final _courseTitleCtrl = TextEditingController();
  final _courseCodeCtrl = TextEditingController();
  final _semesterYearCtrl = TextEditingController();
  final _courseCreditCtrl = TextEditingController();
  final _contactWeeksCtrl = TextEditingController();
  final _contactHoursCtrl = TextEditingController();
  final _prereqCtrl = TextEditingController();
  final _professorCtrl = TextEditingController();
  final _enrolledCtrl = TextEditingController();
  final _schedDayCtrl = TextEditingController();
  final _schedTimeCtrl = TextEditingController();
  final _schedRoomCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _objCtrl = TextEditingController();
  final _preparedByCtrl = TextEditingController();
  final _recommendingCtrl = TextEditingController();
  final _approvedByCtrl = TextEditingController();
  final _textbooksCtrl = TextEditingController();
  final _supplementaryCtrl = TextEditingController();
  final _policiesCtrl = TextEditingController();
  late final List<TextEditingController> _poCtrls =
      List.generate(6, (_) => TextEditingController());

  // Dynamic table lists (kept in state so add/remove is instant)
  List<Map<String, String>> _cloMappings = [];
  List<Map<String, String>> _courseOutline = [];
  List<Map<String, String>> _summativeAlignments = [];
  List<Map<String, String>> _requiredOutputs = [];
  List<Map<String, String>> _learningPlan = [];
  List<Map<String, String>> _courseRequirements = [];
  List<Map<String, String>> _rubric = [];

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _syncSubjectIfNeeded(fromInit: true);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    for (final c in [
      _courseTitleCtrl,
      _courseCodeCtrl,
      _semesterYearCtrl,
      _courseCreditCtrl,
      _contactWeeksCtrl,
      _contactHoursCtrl,
      _prereqCtrl,
      _professorCtrl,
      _enrolledCtrl,
      _schedDayCtrl,
      _schedTimeCtrl,
      _schedRoomCtrl,
      _descCtrl,
      _objCtrl,
      _preparedByCtrl,
      _recommendingCtrl,
      _approvedByCtrl,
      _textbooksCtrl,
      _supplementaryCtrl,
      _policiesCtrl,
      ..._poCtrls,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    _syncSubjectIfNeeded();
  }

  dynamic _resolvedCourse() {
    if (widget.state.activeCourseId.isNotEmpty) {
      final byId = widget.state.allCourses.where((c) => c.id == widget.state.activeCourseId);
      if (byId.isNotEmpty) return byId.first;
    }
    return widget.state.activeCourse;
  }

  String _activeSubjectCode() {
    final c = _resolvedCourse();
    if (c.id.isEmpty) return '';
    final sep = c.subject.indexOf(':');
    if (sep > 0) return c.subject.substring(0, sep).trim().toUpperCase();
    return (c.inviteCode.isNotEmpty ? c.inviteCode : c.id).trim().toUpperCase();
  }

  String _activeSubjectTitle() {
    final c = _resolvedCourse();
    final sep = c.subject.indexOf(':');
    return sep > 0 ? c.subject.substring(sep + 1).trim() : c.subject;
  }

  CourseSyllabus _defaultTemplateForActiveCourse() {
    final c = _resolvedCourse();
    final code = _activeSubjectCode();
    final title = _activeSubjectTitle();
    final sections = widget.state.sections.where((s) => s.courseId == c.id);
    final enrolled = widget.state.studentCountForSections(sections.map((s) => s.id));
    final hasLab = c.schedule.contains('LAB:');
    return CourseSyllabus.templateFor(
      courseCode: code,
      courseTitle: title,
      semesterYear: widget.state.currentTermLabel,
      courseCredit: '(3) units',
      contactHours: hasLab ? '2 hrs LEC / 3 hrs LAB' : '3 hrs LEC',
      prerequisite: 'None',
      professor: widget.state.isProgramHead ? '' : widget.state.currentTeacher.name,
      enrolledStudents: enrolled > 0 ? '$enrolled' : '',
      scheduleTime: c.schedule,
    );
  }

  Future<void> _syncSubjectIfNeeded({bool fromInit = false}) async {
    final code = _activeSubjectCode();
    if (code.isEmpty || code == _loadedSubjectCode) return;
    _loadedSubjectCode = code;
    _viewingVersionNumber = null;
    _dirty = false;

    final cached = widget.state.latestSyllabusFor(code);
    _applyToEditors(cached?.data ?? _defaultTemplateForActiveCourse(),
        versionNumber: cached?.versionNumber);

    if (fromInit) {
      _loading = true;
    } else if (mounted) {
      setState(() => _loading = true);
    }
    final versions = await widget.state.loadSyllabusVersions(code);
    if (!mounted || code != _loadedSubjectCode) return;
    if (!_dirty) {
      final latest = versions.isNotEmpty ? versions.first : null;
      _applyToEditors(latest?.data ?? _defaultTemplateForActiveCourse(),
          versionNumber: latest?.versionNumber);
    }
    setState(() => _loading = false);
  }

  void _applyToEditors(CourseSyllabus s, {int? versionNumber, bool markDirty = false}) {
    _viewingVersionNumber = versionNumber;
    _dirty = markDirty;
    _courseTitleCtrl.text = s.courseTitle;
    _courseCodeCtrl.text = s.courseCode;
    _semesterYearCtrl.text = s.semesterYear;
    _courseCreditCtrl.text = s.courseCredit;
    _contactWeeksCtrl.text = s.contactWeeks;
    _contactHoursCtrl.text = s.contactHours;
    _prereqCtrl.text = s.prerequisite;
    _professorCtrl.text = s.professor;
    _enrolledCtrl.text = s.enrolledStudents;
    _schedDayCtrl.text = s.scheduleDay;
    _schedTimeCtrl.text = s.scheduleTime;
    _schedRoomCtrl.text = s.scheduleRoom;
    _descCtrl.text = s.courseDescription;
    _objCtrl.text = s.courseObjectives;
    _preparedByCtrl.text = s.preparedBy;
    _recommendingCtrl.text = s.recommendingApproval;
    _approvedByCtrl.text = s.approvedBy;
    _textbooksCtrl.text = s.requiredTextbooks;
    _supplementaryCtrl.text = s.supplementaryResources;
    _policiesCtrl.text = s.classroomPolicies;
    for (var i = 0; i < 6; i++) {
      _poCtrls[i].text = i < s.programOutcomes.length ? s.programOutcomes[i] : '';
    }
    _cloMappings = s.cloMappings.map((r) => Map<String, String>.from(r)).toList();
    _courseOutline = s.courseOutline.map((r) => Map<String, String>.from(r)).toList();
    _summativeAlignments = s.summativeAlignments.map((r) => Map<String, String>.from(r)).toList();
    _requiredOutputs = s.requiredOutputs.map((r) => Map<String, String>.from(r)).toList();
    _learningPlan = s.learningPlan.map((r) => Map<String, String>.from(r)).toList();
    _courseRequirements = s.courseRequirements.map((r) => Map<String, String>.from(r)).toList();
    _rubric = s.rubric.map((r) => Map<String, String>.from(r)).toList();
  }

  CourseSyllabus _collectFromEditors() {
    return CourseSyllabus(
      courseTitle: _courseTitleCtrl.text.trim(),
      courseCode: _courseCodeCtrl.text.trim().toUpperCase(),
      semesterYear: _semesterYearCtrl.text.trim(),
      courseCredit: _courseCreditCtrl.text.trim(),
      contactWeeks: _contactWeeksCtrl.text.trim(),
      contactHours: _contactHoursCtrl.text.trim(),
      prerequisite: _prereqCtrl.text.trim(),
      professor: _professorCtrl.text.trim(),
      enrolledStudents: _enrolledCtrl.text.trim(),
      scheduleDay: _schedDayCtrl.text.trim(),
      scheduleTime: _schedTimeCtrl.text.trim(),
      scheduleRoom: _schedRoomCtrl.text.trim(),
      courseDescription: _descCtrl.text.trim(),
      courseObjectives: _objCtrl.text.trim(),
      programOutcomes: _poCtrls.map((c) => c.text.trim()).toList(),
      preparedBy: _preparedByCtrl.text.trim(),
      recommendingApproval: _recommendingCtrl.text.trim(),
      approvedBy: _approvedByCtrl.text.trim(),
      cloMappings: _cloMappings.map((r) => Map<String, String>.from(r)).toList(),
      courseOutline: _courseOutline.map((r) => Map<String, String>.from(r)).toList(),
      summativeAlignments: _summativeAlignments.map((r) => Map<String, String>.from(r)).toList(),
      requiredOutputs: _requiredOutputs.map((r) => Map<String, String>.from(r)).toList(),
      learningPlan: _learningPlan.map((r) => Map<String, String>.from(r)).toList(),
      requiredTextbooks: _textbooksCtrl.text.trim(),
      supplementaryResources: _supplementaryCtrl.text.trim(),
      courseRequirements: _courseRequirements.map((r) => Map<String, String>.from(r)).toList(),
      classroomPolicies: _policiesCtrl.text.trim(),
      rubric: _rubric.map((r) => Map<String, String>.from(r)).toList(),
    );
  }

  Future<void> _promptSaveNewVersion() async {
    final code = _activeSubjectCode();
    if (code.isEmpty) return;
    final noteCtrl = TextEditingController();
    final isPh = widget.state.isProgramHead;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          isPh ? 'Save New Syllabus Version' : 'Save Teacher Syllabus Update',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Every save creates a new tracked version below so both the Program Head and assigned teachers can see what changed.',
                style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                autofocus: true,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Update summary / change note',
                  hintText: isPh
                      ? 'e.g. Initial 2nd Sem AY 2026-2027 master syllabus'
                      : 'e.g. Updated Week 6–9 references and lab outputs',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogCtx, true),
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text('Save Version'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _crimson,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      final saved = await widget.state.saveSyllabusVersion(
        subjectCode: code,
        courseId: widget.state.activeCourseId,
        data: _collectFromEditors(),
        changeNote: note.isEmpty
            ? (isPh ? 'Updated master syllabus' : 'Added teacher syllabus update')
            : note,
      );
      if (!mounted) return;
      setState(() {
        _viewingVersionNumber = saved.versionNumber;
        _dirty = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved $code syllabus ${saved.versionLabel}.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save syllabus: $e'),
          backgroundColor: const Color(0xFFE11D48),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _printSyllabus() {
    final s = _collectFromEditors();
    final e = ExportService.escapeHtml;
    String nl(String raw) => e(raw).replaceAll('\n', '<br>');

    final poHtml = [
      for (var i = 0; i < 6; i++)
        '<p><strong>PO ${i + 1}.</strong> ${e(i < s.programOutcomes.length ? s.programOutcomes[i] : '')}</p>'
    ].join();

    final cloRows = s.cloMappings
        .map((r) => '<tr>'
            '<td>${e(r['clo'] ?? '')}</td>'
            '<td class="c">${e(r['po1'] ?? '')}</td>'
            '<td class="c">${e(r['po2'] ?? '')}</td>'
            '<td class="c">${e(r['po3'] ?? '')}</td>'
            '<td class="c">${e(r['po4'] ?? '')}</td>'
            '<td class="c">${e(r['po5'] ?? '')}</td>'
            '<td class="c">${e(r['po6'] ?? '')}</td>'
            '</tr>')
        .join();

    final outlineRows = s.courseOutline
        .map((r) => '<tr><td>${e(r['timeframe'] ?? '')}</td><td>${nl(r['content'] ?? '')}</td></tr>')
        .join();

    final summativeRows = s.summativeAlignments
        .map((r) => '<tr><td>${nl(r['outcome'] ?? '')}</td><td>${nl(r['assessmentTask'] ?? '')}</td></tr>')
        .join();

    final outputRows = s.requiredOutputs
        .map((r) => '<tr><td>${e(r['output'] ?? '')}</td><td>${nl(r['description'] ?? '')}</td><td>${e(r['cloAlignment'] ?? '')}</td></tr>')
        .join();

    String periodRows(String period, String examLabel, String examWeek) {
      final rows = s.learningPlan
          .where((r) => (r['period'] ?? 'Prelim').toLowerCase() == period.toLowerCase())
          .map((r) => '<tr>'
              '<td>${nl(r['dlo'] ?? '')}</td>'
              '<td>${nl(r['content'] ?? '')}</td>'
              '<td>${nl(r['references'] ?? '')}</td>'
              '<td>${nl(r['activities'] ?? '')}</td>'
              '<td>${nl(r['assessment'] ?? '')}</td>'
              '<td>${nl(r['resources'] ?? '')}</td>'
              '<td>${e(r['timetable'] ?? '')}</td>'
              '</tr>')
          .join();
      return '$rows<tr class="band"><td colspan="6" class="c"><strong>$examLabel</strong></td><td class="c"><strong>$examWeek</strong></td></tr>';
    }

    final reqRows = s.courseRequirements
        .map((r) => '<tr><td><strong>${e(r['period'] ?? '')}</strong></td><td>${nl(r['activities'] ?? '')}</td><td>${e(r['cloAlignment'] ?? '')}</td></tr>')
        .join();

    final rubricRows = s.rubric
        .map((r) => '<tr>'
            '<td>${e(r['criterion'] ?? '')}</td>'
            '<td>${nl(r['excellent'] ?? '')}</td>'
            '<td>${nl(r['good'] ?? '')}</td>'
            '<td>${nl(r['fair'] ?? '')}</td>'
            '<td>${nl(r['needsImprovement'] ?? '')}</td>'
            '</tr>')
        .join();

    final body = '''
<style>
  @page { size: A4 landscape; margin: 10mm; }
  * { -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  body { font-family: "Times New Roman", Georgia, serif; font-size: 10.5px; color: #000; }
  .grc-head { text-align:center; margin-bottom:10px; }
  .grc-head h2 { margin:0; font-size:16px; color:#9E0B0F; letter-spacing:0.3px; }
  .grc-head p { margin:2px 0; font-size:10.5px; color:#111; }
  .syl-tbl { width:100%; border-collapse:collapse; margin:6px 0 12px; font-size:10px; table-layout:fixed; }
  .syl-tbl th, .syl-tbl td { border:1px solid #000; padding:5px 7px; vertical-align:top; text-align:left; word-wrap:break-word; }
  .syl-tbl th, .band, .band td { background:#F5CBA7 !important; color:#000 !important; font-weight:700; }
  .c { text-align:center !important; }
  .spaced { letter-spacing: 3px; text-transform: uppercase; text-align: center !important; }
  .sec-title { font-size:11px; font-weight:700; margin:10px 0 4px; color:#000; }
  .page-break { page-break-before: always; break-before: page; }
  .avoid-break { page-break-inside: avoid; break-inside: avoid; }
  .grade-wrap { display:flex; gap:20px; align-items:flex-start; margin-top:12px; }
  .grade-box { flex:1; border:1px solid #000; background:#F5CBA7 !important; padding:12px 16px; font-size:10.5px; }
  .grade-box table { width:100%; border-collapse:collapse; margin-top:6px; }
  .grade-box td { border:none; padding:2px 4px; }
  .scale-box { flex:1; }
  .sig-row { display:flex; justify-content:space-between; margin-top:34px; font-size:10.5px; }
  .sig-col { width:30%; }
  .sig-col .sig-name { font-weight:700; margin-top:26px; }
  .sig-col .sig-role { font-style:italic; }
</style>

<!-- PAGE 1: Header + Course Info + Identity / Description / Objectives / Signatories / POs -->
<div class="grc-head">
  <h2>Global Reciprocal Colleges</h2>
  <p>454 Rizal Ave Ext Cor 9th Ave, Grace Park, Caloocan</p>
  <p style="margin-top:4px;"><strong>COLLEGE OF COMPUTER STUDIES</strong></p>
</div>
<table class="syl-tbl">
  <tr>
    <td colspan="2" style="width:50%;"><strong>Course Title:</strong> ${e(s.courseTitle)}</td>
    <td colspan="2" style="width:26%;"><strong>Course Credit:</strong> ${e(s.courseCredit)}</td>
    <td rowspan="2" style="width:14%;"><strong>Number of enrolled Students</strong></td>
    <td rowspan="2" class="c" style="width:10%; vertical-align:middle;"><strong>${e(s.enrolledStudents)}</strong></td>
  </tr>
  <tr>
    <td colspan="2"><strong>Course Code:</strong> ${e(s.courseCode)}</td>
    <td colspan="2"><strong>Contact Week:</strong> ${e(s.contactWeeks)}</td>
  </tr>
  <tr>
    <td colspan="2"><strong>${e(s.semesterYear)}</strong></td>
    <td colspan="4"><strong>Contact Hours:</strong> ${e(s.contactHours)}</td>
  </tr>
  <tr>
    <td colspan="2"><strong>Course Prerequisite:</strong> ${e(s.prerequisite)}</td>
    <th class="c">Class Schedule</th>
    <th class="c">Day</th>
    <th class="c">Time</th>
    <th class="c">Room</th>
  </tr>
  <tr>
    <td colspan="2"><strong>Professor:</strong> ${e(s.professor)}</td>
    <td class="c">${e(s.courseCode)}</td>
    <td class="c">${e(s.scheduleDay)}</td>
    <td class="c">${e(s.scheduleTime)}</td>
    <td class="c">${e(s.scheduleRoom)}</td>
  </tr>
</table>

<table class="syl-tbl">
  <tr>
    <td style="width:24%;">
      <p><strong>Mission</strong></p>
      <p>${e(CourseSyllabus.defaultMission)}</p>
      <p><strong>Vision</strong></p>
      <p>${e(CourseSyllabus.defaultVision)}</p>
      <p><strong>Core Values</strong></p>
      <p>${e(CourseSyllabus.defaultCoreValues)}</p>
      <p><strong>Philosophy</strong></p>
      <p>${e(CourseSyllabus.defaultPhilosophy)}</p>
    </td>
    <td style="width:50%; padding:0;">
      <div class="band spaced" style="padding:5px; border-bottom:1px solid #000;">COURSE DESCRIPTION</div>
      <div style="padding:8px 10px; min-height:70px;">${nl(s.courseDescription)}</div>
      <div class="band spaced" style="padding:5px; border-top:1px solid #000; border-bottom:1px solid #000;">COURSE OBJECTIVES</div>
      <div style="padding:8px 10px; min-height:70px;">${nl(s.courseObjectives)}</div>
      <div class="band spaced" style="padding:5px; border-top:1px solid #000; border-bottom:1px solid #000;">SIGNATORIES</div>
      <div style="padding:14px 12px; display:flex; justify-content:space-between;">
        <div style="width:48%;">
          <div>Recommending Approval:</div>
          <div style="margin-top:34px; font-style:italic;">${e(s.recommendingApproval)}</div>
        </div>
        <div style="width:48%;">
          <div>APPROVED:</div>
          <div style="margin-top:26px; font-weight:700;">${e(s.approvedBy)}</div>
          <div style="font-style:italic;">OIC- Dean, Academic Affairs</div>
        </div>
      </div>
    </td>
    <td style="width:26%;">
      <p><strong>Program Outcomes</strong></p>
      $poHtml
    </td>
  </tr>
</table>

<!-- PAGE 2: CLO-PO Mapping & Course Outline -->
<div class="page-break"></div>
<div class="sec-title">COURSE OUTCOME–PROGRAM OBJECTIVE MAPPING</div>
<table class="syl-tbl">
  <tr>
    <th style="width:64%;">Course Learning Outcomes (CLOs)</th>
    <th class="c" style="width:6%;">PO1</th>
    <th class="c" style="width:6%;">PO2</th>
    <th class="c" style="width:6%;">PO3</th>
    <th class="c" style="width:6%;">PO4</th>
    <th class="c" style="width:6%;">PO5</th>
    <th class="c" style="width:6%;">PO6</th>
  </tr>
  $cloRows
</table>

<div class="sec-title" style="margin-top:16px;">COURSE OUTLINE AND TIMEFRAME</div>
<table class="syl-tbl">
  <tr>
    <th class="c" style="width:24%;">COURSE OUTLINE AND TIMEFRAME</th>
    <th class="c" style="width:76%;">COURSE CONTENT/SUBJECT MATTER</th>
  </tr>
  $outlineRows
</table>

<!-- PAGE 3: Summative Alignment, Required Outputs & Learning Plan -->
<div class="page-break"></div>
<div class="sec-title">Alignment of Course Outcomes with Summative Assessment Tasks</div>
<table class="syl-tbl">
  <tr>
    <th class="c" style="width:65%;">Course Objectives (Outcome)</th>
    <th class="c" style="width:35%;">Summative Assessment Task</th>
  </tr>
  $summativeRows
</table>

<div class="sec-title" style="margin-top:14px;">Required Learning Outputs</div>
<table class="syl-tbl">
  <tr>
    <th style="width:20%;">Output</th>
    <th style="width:62%;">Description</th>
    <th style="width:18%;">CLO Alignment</th>
  </tr>
  $outputRows
</table>

<div class="sec-title" style="margin-top:16px; text-align:center;">LEARNING PLAN</div>
<table class="syl-tbl">
  <tr>
    <th style="width:15%;">Desired Learning Outcome</th>
    <th style="width:19%;">Course Content/ Subject Matter</th>
    <th style="width:14%;">Textbooks/References</th>
    <th style="width:16%;">Teaching and Learning Activities</th>
    <th style="width:14%;">Assessment of Tasks</th>
    <th style="width:12%;">Resource Materials</th>
    <th style="width:10%;">Time Table</th>
  </tr>
  ${periodRows('Prelim', 'PRELIMINARY EXAMINATION', 'Week 5')}
  ${periodRows('Midterm', 'MIDTERM EXAMINATION', 'Week 10')}
  ${periodRows('Finals', 'FINAL EXAMINATION', 'Week 18')}
</table>

<!-- PAGE 4: References, Course Requirements & Classroom Policies -->
<div class="page-break"></div>
<table class="syl-tbl">
  <tr>
    <td>
      <p><strong>REFERENCES:</strong></p>
      <p style="margin-left:16px;"><strong>Required Textbooks</strong><br><span style="font-size:9.5px;">(Insert current references, 2020-2026)</span><br>${nl(s.requiredTextbooks)}</p>
      <p style="margin-left:16px;"><strong>Supplementary Resources</strong><br>${nl(s.supplementaryResources)}</p>
    </td>
  </tr>
  <tr>
    <td>
      <p><strong>Course Requirements:</strong></p>
      <table class="syl-tbl" style="margin:6px 0 12px;">
        <tr>
          <th style="width:16%;">Period</th>
          <th style="width:66%;">Required Activities and Outputs</th>
          <th style="width:18%;">CLO Alignment</th>
        </tr>
        $reqRows
      </table>
      <p><strong>CLASSROOM POLICIES:</strong></p>
      <p style="line-height:1.45;">${nl(s.classroomPolicies)}</p>
    </td>
  </tr>
</table>

<!-- PAGE 5: Course Assessment Rubric, Grading System, Scale Rating & Final Signatories -->
<div class="page-break"></div>
<div class="sec-title">COURSE ASSESSMENT RUBRIC</div>
<table class="syl-tbl">
  <tr>
    <th style="width:20%;">Criterion</th>
    <th style="width:20%;">Excellent 16–20</th>
    <th style="width:20%;">Good 11–15</th>
    <th style="width:20%;">Fair 6–10</th>
    <th style="width:20%;">Needs Improvement 0–5</th>
  </tr>
  $rubricRows
</table>

<div class="grade-wrap avoid-break">
  <div class="grade-box">
    <p style="margin:0 0 6px;"><strong>Grading System</strong></p>
    <p style="margin:0 0 10px;">All programs of GRC shall observe the institutional grading system to ensure uniformity in giving our students numerical grades.</p>
    <p style="margin:0 0 4px;"><strong>Prelim and Midterm</strong></p>
    <table>
      <tr><td><strong>Class Standing</strong></td><td class="c"><strong>65%</strong></td></tr>
      <tr><td style="padding-left:18px;">Attendance</td><td class="c">5%</td></tr>
      <tr><td style="padding-left:18px;">Recitation</td><td class="c">10%</td></tr>
      <tr><td style="padding-left:18px;">Quizzes</td><td class="c">30%</td></tr>
      <tr><td style="padding-left:18px;">Assignment/Output</td><td class="c">20%</td></tr>
      <tr><td><strong>Major Exam</strong></td><td class="c"><strong>35%</strong></td></tr>
      <tr><td style="padding-left:18px;">Prelim</td><td class="c">10%</td></tr>
      <tr><td style="padding-left:18px;">Midterm</td><td class="c">25%</td></tr>
      <tr><td style="padding-left:18px;"><strong>TOTAL</strong></td><td class="c"><strong>100%</strong></td></tr>
    </table>
    <p style="margin:10px 0 4px;"><strong>Finals</strong></p>
    <table>
      <tr><td><strong>Class Standing</strong></td><td class="c"><strong>65%</strong></td></tr>
      <tr><td style="padding-left:18px;">Attendance</td><td class="c">5%</td></tr>
      <tr><td style="padding-left:18px;">Recitation</td><td class="c">10%</td></tr>
      <tr><td style="padding-left:18px;">Quizzes</td><td class="c">30%</td></tr>
      <tr><td style="padding-left:18px;">Assignment/Output</td><td class="c">20%</td></tr>
      <tr><td><strong>Major Exam</strong></td><td class="c"><strong>35%</strong></td></tr>
      <tr><td style="padding-left:18px;">Final Exam</td><td class="c">35%</td></tr>
      <tr><td style="padding-left:18px;"><strong>TOTAL</strong></td><td class="c"><strong>100%</strong></td></tr>
    </table>
  </div>
  <div class="scale-box">
    <table class="syl-tbl" style="margin:0;">
      <tr><th class="c">% Scale Rating</th><th class="c">Numerical Rating</th><th class="c">Remarks</th></tr>
      <tr><td class="c">97 – 100</td><td class="c">1.00</td><td class="c">Highly Excellent</td></tr>
      <tr><td class="c">94 – 96</td><td class="c">1.25</td><td class="c">Excellent</td></tr>
      <tr><td class="c">91 – 93</td><td class="c">1.50</td><td class="c">Very Superior</td></tr>
      <tr><td class="c">88 – 90</td><td class="c">1.75</td><td class="c">Superior</td></tr>
      <tr><td class="c">85 – 87</td><td class="c">2.00</td><td class="c">Very Good</td></tr>
      <tr><td class="c">82 – 84</td><td class="c">2.25</td><td class="c">Good</td></tr>
      <tr><td class="c">79 – 81</td><td class="c">2.50</td><td class="c">Satisfactory</td></tr>
      <tr><td class="c">76 – 78</td><td class="c">2.75</td><td class="c">Fair</td></tr>
      <tr><td class="c">75</td><td class="c">3.00</td><td class="c">Passed</td></tr>
      <tr><td class="c">Below 75</td><td class="c">5.00</td><td class="c">Failed</td></tr>
      <tr><td class="c">-</td><td class="c">INC</td><td class="c">Incomplete</td></tr>
      <tr><td class="c">-</td><td class="c">UD</td><td class="c">Unofficially Dropped</td></tr>
      <tr><td class="c">-</td><td class="c">OD</td><td class="c">Officially Dropped</td></tr>
    </table>
  </div>
</div>

<div class="sig-row avoid-break">
  <div class="sig-col">
    <div>Prepared by:</div>
    <div class="sig-name">${e(s.preparedBy.isEmpty ? s.professor : s.preparedBy)}</div>
    <div class="sig-role">Professor</div>
  </div>
  <div class="sig-col">
    <div>Recommending Approval:</div>
    <div class="sig-name">&nbsp;</div>
    <div class="sig-role">${e(s.recommendingApproval)}</div>
  </div>
  <div class="sig-col">
    <div>APPROVED:</div>
    <div class="sig-name">${e(s.approvedBy)}</div>
    <div class="sig-role">OIC- Dean, Academic Affairs</div>
  </div>
</div>
''';

    final ok = ExportService.printDocument(
      title: 'Course Syllabus — ${s.courseCode} ${s.courseTitle}',
      bodyHtml: body,
      fallbackFileName: '${ExportService.stampedName('syllabus-${s.courseCode.toLowerCase()}')}.html',
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Printing is only available when running in a browser.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _activeSubjectCode();
    final isMobile = MediaQuery.sizeOf(context).width < 640;

    if (code.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Select a course or master subject first to view and edit its syllabus.',
            style: GoogleFonts.inter(fontSize: 14, color: _muted),
          ),
        ),
      );
    }

    final versions = widget.state.syllabusVersionsFor(code);
    final isPh = widget.state.isProgramHead;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 14 : 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Action Header
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isPh) ...[
                            InkWell(
                              onTap: () => widget.onNavigate('curriculum'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.arrow_back, size: 15, color: _crimson),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Back to Subjects',
                                    style: GoogleFonts.inter(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: _crimson,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          _badge(code, _crimsonSoft, _crimson),
                          const SizedBox(width: 6),
                          _badge(
                            _viewingVersionNumber == null
                                ? 'Draft (Unsaved)'
                                : 'v$_viewingVersionNumber${_dirty ? ' · Unsaved edits' : ''}',
                            _dirty ? const Color(0xFFFFFBEB) : _tealSoft,
                            _dirty ? const Color(0xFF92400E) : _teal,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Course Syllabus — ${_activeSubjectTitle()}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: isMobile ? 20 : 25,
                          fontWeight: FontWeight.w700,
                          color: _onSurface,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isPh
                            ? 'Program Head Master Syllabus · GRC College of Computer Studies Template'
                            : 'View official syllabus & add versioned teacher updates · GRC CCS Template',
                        style: GoogleFonts.inter(fontSize: 13, color: _muted),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (isPh)
                        OutlinedButton.icon(
                          onPressed: () => widget.onNavigate('activities'),
                          icon: const Icon(Icons.quiz_outlined, size: 16),
                          label: const Text('Quizzes & Activities'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _onSurface,
                            side: const BorderSide(color: _border),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _printSyllabus,
                        icon: const Icon(Icons.print_outlined, size: 16),
                        label: const Text('Print A4 Syllabus'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _onSurface,
                          side: const BorderSide(color: _border),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _promptSaveNewVersion,
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: Text(_saving ? 'Saving…' : 'Save New Version'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _crimson,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (_loading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(color: _crimson, backgroundColor: _border),
              ],
              const SizedBox(height: 20),

              // 1. Course Information & Signatories
              _sectionCard(
                title: '1. Course Information & Signatories',
                subtitle: 'Global Reciprocal Colleges · College of Computer Studies header fields',
                child: Column(
                  children: [
                    _twoCol(isMobile, [
                      _textField('Course Title', _courseTitleCtrl),
                      _textField('Course Code', _courseCodeCtrl, mono: true),
                    ]),
                    const SizedBox(height: 12),
                    _threeCol(isMobile, [
                      _textField('Semester & Academic Year', _semesterYearCtrl),
                      _textField('Course Credit', _courseCreditCtrl, hint: '(3) units'),
                      _textField('Contact Week', _contactWeeksCtrl, hint: '(18) weeks'),
                    ]),
                    const SizedBox(height: 12),
                    _threeCol(isMobile, [
                      _textField('Contact Hours', _contactHoursCtrl, hint: 'e.g. 2 hrs LEC / 3 hrs LAB'),
                      _textField('Course Prerequisite', _prereqCtrl, hint: 'None'),
                      _textField('Number of Enrolled Students', _enrolledCtrl, mono: true),
                    ]),
                    const SizedBox(height: 12),
                    _threeCol(isMobile, [
                      _textField('Professor', _professorCtrl),
                      _textField('Class Schedule (Day & Time)', _schedTimeCtrl),
                      _textField('Room / Modality', _schedRoomCtrl, hint: 'e.g. Lab 3 / Online'),
                    ]),
                    const SizedBox(height: 14),
                    const Divider(color: _border),
                    const SizedBox(height: 12),
                    _threeCol(isMobile, [
                      _textField('Prepared by (Professor)', _preparedByCtrl),
                      _textField('Recommending Approval (Program Head)', _recommendingCtrl),
                      _textField('Approved by (OIC-Dean, Academic Affairs)', _approvedByCtrl),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. Course Description, Objectives & Program Outcomes
              _sectionCard(
                title: '2. Course Description, Objectives & Program Outcomes',
                subtitle: 'Core course summary and PO1–PO6 definitions',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _textField('Course Description', _descCtrl, maxLines: 3),
                    const SizedBox(height: 12),
                    _textField('Course Objectives', _objCtrl, maxLines: 3),
                    const SizedBox(height: 14),
                    Text(
                      'Program Outcomes (PO1 – PO6)',
                      style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: _onSurface),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < 6; i += 2) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _twoCol(isMobile, [
                        _textField('PO ${i + 1}', _poCtrls[i]),
                        _textField('PO ${i + 2}', _poCtrls[i + 1]),
                      ]),
                    ],
                    const SizedBox(height: 12),
                    Material(
                      color: Colors.transparent,
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          'GRC Institutional Identity (Mission, Vision, Core Values, Philosophy)',
                          style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: _muted),
                        ),
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: _border),
                            ),
                            child: Text(
                              'Mission: ${CourseSyllabus.defaultMission}\n\n'
                              'Vision: ${CourseSyllabus.defaultVision}\n\n'
                              'Core Values: ${CourseSyllabus.defaultCoreValues}\n\n'
                              'Philosophy: ${CourseSyllabus.defaultPhilosophy}',
                              style: GoogleFonts.inter(fontSize: 12, color: _muted, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. CLO–PO Mapping & Course Outline
              _sectionCard(
                title: '3. CLO–PO Mapping & Course Outline',
                subtitle: 'Map Course Learning Outcomes to PO1–PO6 and define timeframe topics',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tableHeader('Course Outcome – Program Objective Mapping (CLOs)', () {
                      setState(() {
                        _cloMappings.add({
                          'clo': 'CLO ${_cloMappings.length + 1}. ',
                          'po1': '',
                          'po2': '',
                          'po3': '',
                          'po4': '',
                          'po5': '',
                          'po6': '',
                        });
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _cloMappings.length; i++)
                      _buildCloRow(i),
                    const SizedBox(height: 16),
                    const Divider(color: _border),
                    const SizedBox(height: 12),
                    _tableHeader('Course Outline and Timeframe', () {
                      setState(() {
                        _courseOutline.add({'timeframe': '', 'content': ''});
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _courseOutline.length; i++)
                      _buildPairRow(
                        list: _courseOutline,
                        index: i,
                        keyA: 'timeframe',
                        labelA: 'Timeframe (e.g. Weeks 1–4)',
                        keyB: 'content',
                        labelB: 'Course Content / Subject Matter',
                        flexA: 1,
                        flexB: 3,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Summative Assessment Alignment & Required Learning Outputs
              _sectionCard(
                title: '4. Summative Assessment Alignment & Required Outputs',
                subtitle: 'Align course objectives with summative tasks and required deliverables',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _tableHeader('Alignment of Course Outcomes with Summative Assessment Tasks', () {
                      setState(() {
                        _summativeAlignments.add({
                          'outcome': '${_summativeAlignments.length + 1}. ',
                          'assessmentTask': '',
                        });
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _summativeAlignments.length; i++)
                      _buildPairRow(
                        list: _summativeAlignments,
                        index: i,
                        keyA: 'outcome',
                        labelA: 'Course Objective (Outcome)',
                        keyB: 'assessmentTask',
                        labelB: 'Summative Assessment Task',
                        flexA: 2,
                        flexB: 2,
                      ),
                    const SizedBox(height: 16),
                    const Divider(color: _border),
                    const SizedBox(height: 12),
                    _tableHeader('Required Learning Outputs', () {
                      setState(() {
                        _requiredOutputs.add({'output': '', 'description': '', 'cloAlignment': ''});
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _requiredOutputs.length; i++)
                      _buildTripleRow(
                        list: _requiredOutputs,
                        index: i,
                        k1: 'output',
                        l1: 'Output',
                        k2: 'description',
                        l2: 'Description',
                        k3: 'cloAlignment',
                        l3: 'CLO Alignment',
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Learning Plan (18 Weeks)
              _sectionCard(
                title: '5. Learning Plan (Prelim Week 5 · Midterm Week 10 · Final Week 18)',
                subtitle: 'Weekly outcomes, subject matter, references, activities, assessments, and timetable',
                trailing: TextButton.icon(
                  onPressed: () => setState(() {
                    _learningPlan.add({
                      'period': 'Prelim',
                      'dlo': '',
                      'content': '',
                      'references': '',
                      'activities': '',
                      'assessment': '',
                      'resources': '',
                      'timetable': '',
                    });
                    _dirty = true;
                  }),
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('Add Learning Plan Row'),
                  style: TextButton.styleFrom(foregroundColor: _crimson),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _learningPlan.length; i++) _buildLearningPlanCard(i, isMobile),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 6. References, Course Requirements, Policies & Assessment Rubric
              _sectionCard(
                title: '6. References, Course Requirements, Classroom Policies & Rubric',
                subtitle: 'Textbooks (2020–2026), term requirements, GRC policies, and rubric criteria',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _twoCol(isMobile, [
                      _textField('Required Textbooks (2020–2026)', _textbooksCtrl, maxLines: 4),
                      _textField('Supplementary Resources', _supplementaryCtrl, maxLines: 4),
                    ]),
                    const SizedBox(height: 14),
                    _tableHeader('Course Requirements (Prelim / Midterm / Final)', () {
                      setState(() {
                        _courseRequirements.add({'period': '', 'activities': '', 'cloAlignment': ''});
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _courseRequirements.length; i++)
                      _buildTripleRow(
                        list: _courseRequirements,
                        index: i,
                        k1: 'period',
                        l1: 'Period',
                        k2: 'activities',
                        l2: 'Required Activities and Outputs',
                        k3: 'cloAlignment',
                        l3: 'CLO Alignment',
                      ),
                    const SizedBox(height: 14),
                    _textField('Classroom Policies', _policiesCtrl, maxLines: 5),
                    const SizedBox(height: 16),
                    const Divider(color: _border),
                    const SizedBox(height: 12),
                    _tableHeader('Course Assessment Rubric (Excellent 16–20 · Good 11–15 · Fair 6–10 · Needs Improvement 0–5)', () {
                      setState(() {
                        _rubric.add({
                          'criterion': '',
                          'excellent': '',
                          'good': '',
                          'fair': '',
                          'needsImprovement': '',
                        });
                        _dirty = true;
                      });
                    }),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _rubric.length; i++) _buildRubricRow(i, isMobile),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Text(
                        'GRC Institutional Grading System (included automatically on print): '
                        'Prelim/Midterm — Class Standing 65% (Attendance 5%, Recitation 10%, Quizzes 30%, Assignment/Output 20%) + Major Exam 35% (Prelim 10%, Midterm 25%). '
                        'Finals — Class Standing 65% + Final Exam 35%. '
                        'Scale: 97–100 (1.00) down to 75 (3.00 Passed), Below 75 (5.00 Failed), INC / UD / OD.',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF1E40AF), height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 7. Version History Tracker (always visible below the syllabus!)
              _sectionCard(
                title: 'Syllabus Version History (${versions.length})',
                subtitle: 'Track every Program Head master revision and Teacher update for $code',
                child: versions.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'No saved versions yet for $code. Fill in the template above and click "Save New Version" to create v1.',
                          style: GoogleFonts.inter(fontSize: 13, color: _subtle),
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < versions.length; i++) ...[
                            if (i > 0) const Divider(height: 16, color: _border),
                            _buildVersionRow(versions[i], isLatest: i == 0),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVersionRow(SyllabusVersion v, {required bool isLatest}) {
    final isViewing = _viewingVersionNumber == v.versionNumber;
    final roleLabel = v.updatedByRole == 'program_head'
        ? 'Program Head'
        : (v.updatedByRole == 'super_admin' ? 'Super Admin' : 'Teacher');
    final isPh = v.updatedByRole == 'program_head' || v.updatedByRole == 'super_admin';

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _badge(v.versionLabel, isLatest ? _crimson : const Color(0xFFF1F5F9),
                    isLatest ? Colors.white : _onSurface),
                _badge(roleLabel, isPh ? _crimsonSoft : _tealSoft, isPh ? _crimson : _teal),
                if (isLatest)
                  _badge('Latest', const Color(0xFFECFDF5), const Color(0xFF065F46)),
                if (isViewing)
                  _badge('Viewing', const Color(0xFFEFF6FF), const Color(0xFF1E40AF)),
                Text(
                  v.updatedBy.isEmpty ? 'Faculty' : v.updatedBy,
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: _onSurface),
                ),
                Text(
                  '· ${formatDateTime(v.createdAt.toLocal())}',
                  style: GoogleFonts.inter(fontSize: 11.5, color: _subtle),
                ),
              ],
            ),
            if (v.changeNote.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                v.changeNote,
                style: GoogleFonts.inter(fontSize: 12.5, color: _muted),
              ),
            ],
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isViewing)
              OutlinedButton(
                onPressed: () => setState(() => _applyToEditors(v.data, versionNumber: v.versionNumber)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                  side: const BorderSide(color: _border),
                ),
                child: Text('View', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            if (!isLatest) ...[
              const SizedBox(width: 6),
              TextButton(
                onPressed: () {
                  setState(() => _applyToEditors(v.data, versionNumber: v.versionNumber, markDirty: true));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Loaded ${v.versionLabel} into the editor. Click "Save New Version" to restore it.'),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  foregroundColor: _crimson,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: Text('Restore', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildCloRow(int index) {
    final row = _cloMappings[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: _inlineMapField(row, 'clo', 'CLO ${index + 1}. Description'),
          ),
          for (var p = 1; p <= 6; p++) ...[
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              child: _inlineMapField(row, 'po$p', 'PO$p', center: true),
            ),
          ],
          IconButton(
            tooltip: 'Remove row',
            icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFE11D48)),
            onPressed: () => setState(() {
              _cloMappings.removeAt(index);
              _dirty = true;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildPairRow({
    required List<Map<String, String>> list,
    required int index,
    required String keyA,
    required String labelA,
    required String keyB,
    required String labelB,
    required int flexA,
    required int flexB,
  }) {
    final row = list[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: flexA, child: _inlineMapField(row, keyA, labelA)),
          const SizedBox(width: 8),
          Expanded(flex: flexB, child: _inlineMapField(row, keyB, labelB, maxLines: 2)),
          IconButton(
            tooltip: 'Remove row',
            icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFE11D48)),
            onPressed: () => setState(() {
              list.removeAt(index);
              _dirty = true;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildTripleRow({
    required List<Map<String, String>> list,
    required int index,
    required String k1,
    required String l1,
    required String k2,
    required String l2,
    required String k3,
    required String l3,
  }) {
    final row = list[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: _inlineMapField(row, k1, l1)),
          const SizedBox(width: 8),
          Expanded(flex: 4, child: _inlineMapField(row, k2, l2, maxLines: 2)),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: _inlineMapField(row, k3, l3)),
          IconButton(
            tooltip: 'Remove row',
            icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFE11D48)),
            onPressed: () => setState(() {
              list.removeAt(index);
              _dirty = true;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildLearningPlanCard(int index, bool isMobile) {
    final row = _learningPlan[index];
    final period = row['period'] ?? 'Prelim';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              DropdownButton<String>(
                value: ['Prelim', 'Midterm', 'Finals'].contains(period) ? period : 'Prelim',
                isDense: true,
                style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600, color: _crimson),
                items: const [
                  DropdownMenuItem(value: 'Prelim', child: Text('Prelim (Weeks 1–5)')),
                  DropdownMenuItem(value: 'Midterm', child: Text('Midterm (Weeks 6–10)')),
                  DropdownMenuItem(value: 'Finals', child: Text('Finals (Weeks 11–18)')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    row['period'] = v;
                    _dirty = true;
                  });
                },
              ),
              const SizedBox(width: 12),
              Expanded(child: _inlineMapField(row, 'timetable', 'Time Table (e.g. Weeks 1–2)')),
              IconButton(
                tooltip: 'Remove row',
                icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFE11D48)),
                onPressed: () => setState(() {
                  _learningPlan.removeAt(index);
                  _dirty = true;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _twoCol(isMobile, [
            _inlineMapField(row, 'dlo', 'Desired Learning Outcome', maxLines: 2),
            _inlineMapField(row, 'content', 'Course Content / Subject Matter', maxLines: 2),
          ]),
          const SizedBox(height: 8),
          _twoCol(isMobile, [
            _inlineMapField(row, 'activities', 'Teaching & Learning Activities', maxLines: 2),
            _inlineMapField(row, 'assessment', 'Assessment of Tasks', maxLines: 2),
          ]),
          const SizedBox(height: 8),
          _twoCol(isMobile, [
            _inlineMapField(row, 'references', 'Textbooks / References'),
            _inlineMapField(row, 'resources', 'Resource Materials'),
          ]),
        ],
      ),
    );
  }

  Widget _buildRubricRow(int index, bool isMobile) {
    final row = _rubric[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _inlineMapField(row, 'criterion', 'Criterion')),
              IconButton(
                tooltip: 'Remove row',
                icon: const Icon(Icons.delete_outline, size: 17, color: Color(0xFFE11D48)),
                onPressed: () => setState(() {
                  _rubric.removeAt(index);
                  _dirty = true;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _twoCol(isMobile, [
            _inlineMapField(row, 'excellent', 'Excellent (16–20)'),
            _inlineMapField(row, 'good', 'Good (11–15)'),
          ]),
          const SizedBox(height: 8),
          _twoCol(isMobile, [
            _inlineMapField(row, 'fair', 'Fair (6–10)'),
            _inlineMapField(row, 'needsImprovement', 'Needs Improvement (0–5)'),
          ]),
        ],
      ),
    );
  }

  Widget _inlineMapField(
    Map<String, String> row,
    String key,
    String hint, {
    int maxLines = 1,
    bool center = false,
  }) {
    return TextFormField(
      key: ValueKey('$_loadedSubjectCode-$_viewingVersionNumber-${identityHashCode(row)}-$key'),
      initialValue: row[key] ?? '',
      maxLines: maxLines,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: GoogleFonts.inter(fontSize: 12.5, color: _onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(fontSize: 12, color: _subtle),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: _border),
        ),
      ),
      onChanged: (v) {
        row[key] = v;
        if (!_dirty) setState(() => _dirty = true);
      },
    );
  }

  Widget _tableHeader(String title, VoidCallback onAdd) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: _onSurface),
          ),
        ),
        TextButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 15),
          label: const Text('Add Row'),
          style: TextButton.styleFrom(
            foregroundColor: _crimson,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
          ),
        ),
      ],
    );
  }

  Widget _textField(
    String label,
    TextEditingController ctrl, {
    int maxLines = 1,
    String? hint,
    bool mono = false,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      onChanged: (_) {
        if (!_dirty) setState(() => _dirty = true);
      },
      style: mono
          ? GoogleFonts.jetBrainsMono(fontSize: 13, color: _onSurface)
          : GoogleFonts.inter(fontSize: 13, color: _onSurface),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: GoogleFonts.inter(fontSize: 12.5, color: _muted),
        filled: true,
        fillColor: _bg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _border),
        ),
      ),
    );
  }

  Widget _twoCol(bool isMobile, List<Widget> children) {
    if (isMobile) {
      return Column(
        children: [children[0], const SizedBox(height: 10), children[1]],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: children[0]),
        const SizedBox(width: 12),
        Expanded(child: children[1]),
      ],
    );
  }

  Widget _threeCol(bool isMobile, List<Widget> children) {
    if (isMobile) {
      return Column(
        children: [
          children[0],
          const SizedBox(height: 10),
          children[1],
          const SizedBox(height: 10),
          children[2],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: children[0]),
        const SizedBox(width: 12),
        Expanded(child: children[1]),
        const SizedBox(width: 12),
        Expanded(child: children[2]),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required String subtitle,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: _subtle)),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const Divider(height: 24, color: _border),
          child,
        ],
      ),
    );
  }

  Widget _badge(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
