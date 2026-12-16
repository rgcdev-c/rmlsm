import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';
import '../services/grade_calculation_service.dart';
import '../services/export_service.dart';

/// Formal, printable report of grades for the active course section.
///
/// Every field on the sheet comes from the course record — nothing here is
/// hardcoded, so the printed document matches whichever course is open.
class PrintableReportView extends StatefulWidget {
  final AppStateController state;

  const PrintableReportView({Key? key, required this.state}) : super(key: key);

  @override
  State<PrintableReportView> createState() => _PrintableReportViewState();
}

class _PrintableReportViewState extends State<PrintableReportView> {
  bool _isLab = false;

  AppStateController get state => widget.state;

  bool get _hasLab => state.activeCourse.schedule.contains('LAB:');
  bool get _useLab => _hasLab && _isLab;

  /// Students and grading template of the sheet being printed. LEC and LAB Sched
  /// IDs are independent official sheets, so neither inherits the other's rows.
  List<Student> get _sheetStudents =>
      _hasLab ? state.studentsForSheet(isLab: _useLab) : state.students;

  List<GradingCategory> get _sheetCategories =>
      state.templateForSubject(state.activeCourse.subject, isLab: _useLab);

  List<Activity> get _sheetActivities => !_hasLab
      ? state.activities
      : state.activities
          .where((a) =>
              (a.id.startsWith('att_') && a.id.startsWith('att_lab_') == _useLab) ||
              a.isLabActivity == _useLab)
          .toList();

  static const _headers = [
    'NO',
    'STUDENT ID',
    'STUDENT NAME',
    'MIDTERM GRADE',
    'FINAL TERM',
    'FINAL GRADE',
    'EQUIV',
    'REMARKS',
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final course = state.activeCourse;
        final section = state.activeSection;
        final rows = _buildRows();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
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
                          'Export-ready formal academic sheet, formatted for A4 printing.',
                          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Printable Report of Grades',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                            letterSpacing: -0.5,
                          ),
                        ),
                        if (_hasLab) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final lab in const [false, true])
                                ChoiceChip(
                                  label: Text(lab ? 'LAB Sheet' : 'LEC Sheet'),
                                  selected: _useLab == lab,
                                  onSelected: (_) => setState(() => _isLab = lab),
                                  selectedColor: const Color(0xFF9E0B0F),
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                                  labelStyle: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _useLab == lab
                                        ? Colors.white
                                        : const Color(0xFF475569),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _exportCsv(context, rows),
                    icon: const Icon(Icons.download, size: 16),
                    label: const Text('Export CSV'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      foregroundColor: const Color(0xFF0F172A),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => _print(context, rows),
                    icon: const Icon(Icons.print_outlined, size: 16),
                    label: const Text('Print / Export PDF'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      backgroundColor: const Color(0xFF9E0B0F),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Center(
                child: Container(
                  width: 820,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 15,
                        offset: const Offset(0, 10),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(48.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Column(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/grc_ccs_logo.png',
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'GLOBAL RECIPROCAL COLLEGES • COLLEGE OF COMPUTER STUDIES',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF475569),
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                course.subject.toUpperCase(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF9E0B0F),
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'OFFICIAL REPORT OF GRADES',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Divider(thickness: 1.5, color: Color(0xFF0F172A)),
                        const SizedBox(height: 24),
                        Table(
                          columnWidths: const {
                            0: FlexColumnWidth(1),
                            1: FlexColumnWidth(2),
                            2: FlexColumnWidth(1),
                            3: FlexColumnWidth(2),
                          },
                          children: [
                            TableRow(children: [
                              _label('Subject:'),
                              _value(course.subject),
                              _label('Semester:'),
                              _value(course.semester),
                            ]),
                            TableRow(children: [
                              _label('Section:'),
                              _value(section.name),
                              _label('School Year:'),
                              _value(course.schoolYear),
                            ]),
                            TableRow(children: [
                              _label('Schedule:'),
                              _value(course.schedule),
                              _label('Instructor:'),
                              _value(state.currentTeacher.name),
                            ]),
                            TableRow(children: [
                              _label('Sched ID:'),
                              _value(_useLab
                                  ? section.labInviteCode
                                  : section.inviteCode),
                              _label('Sheet:'),
                              _value(_hasLab
                                  ? (_useLab ? 'LAB Sheet' : 'LEC Sheet')
                                  : 'Combined'),
                            ]),
                          ],
                        ),
                        const SizedBox(height: 32),
                        if (rows.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Text(
                                'No students are enrolled in this section yet.',
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: const Color(0xFF64748B)),
                              ),
                            ),
                          )
                        else
                          Table(
                            border: TableBorder.all(color: const Color(0xFF0F172A), width: 0.8),
                            columnWidths: const {
                              0: FlexColumnWidth(0.7),
                              1: FlexColumnWidth(1.6),
                              2: FlexColumnWidth(2.6),
                              3: FlexColumnWidth(1.6),
                              4: FlexColumnWidth(1.4),
                              5: FlexColumnWidth(1.4),
                              6: FlexColumnWidth(1.0),
                              7: FlexColumnWidth(1.3),
                            },
                            children: [
                              TableRow(
                                decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                                children: _headers.map(_header).toList(),
                              ),
                              ...rows.map((r) => TableRow(
                                    children: [
                                      for (var i = 0; i < r.length; i++)
                                        _cell(r[i], center: i != 2),
                                    ],
                                  )),
                            ],
                          ),
                        const SizedBox(height: 48),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _signature(state.currentTeacher.name, 'Subject Instructor'),
                            _signature(
                                state.departmentHeadNameFor(
                                    sectionId: state.activeSectionId, isLab: _useLab),
                                'Department Head'),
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
      },
    );
  }

  // ------------------------------------------------------------------ DATA ---

  List<List<String>> _buildRows() {
    final rows = <List<String>>[];
    var index = 1;

    for (final stud in _sheetStudents) {
      final midterm = GradeCalculationService.calculateTerm(
        studentId: stud.studentId,
        sectionId: state.activeSectionId,
        period: GradingPeriod.midterm,
        categories: _sheetCategories,
        activities: _sheetActivities,
        scores: state.scores,
      );
      final finalTerm = GradeCalculationService.calculateTerm(
        studentId: stud.studentId,
        sectionId: state.activeSectionId,
        period: GradingPeriod.finalPeriod,
        categories: _sheetCategories,
        activities: _sheetActivities,
        scores: state.scores,
      );
      final grandFinal = GradeCalculationService.calculateGrandFinalGrade(
        midtermTotal: midterm.percentage,
        finalTotal: finalTerm.percentage,
      );
      final equiv =
          GradeCalculationService.getEquivalentGrade(grandFinal, state.equivalentRules);
      // INC / UD / OD / FDA override the computed numeric grade on this sheet.
      final override =
          state.studentGradeOverride(state.activeSectionId, stud.studentId, isLab: _useLab);

      final complete = midterm.isComplete && finalTerm.isComplete;

      rows.add([
        index.toString(),
        stud.studentId,
        stud.name,
        '${midterm.percentage.toStringAsFixed(2)}%',
        '${finalTerm.percentage.toStringAsFixed(2)}%',
        override ?? '${grandFinal.toStringAsFixed(2)}%${complete ? '' : '*'}',
        override ?? equiv.numeric.toStringAsFixed(2),
        override != null ? specialGradeRemarks(override) : equiv.remarks,
      ]);
      index++;
    }
    return rows;
  }

  // --------------------------------------------------------------- ACTIONS ---

  void _exportCsv(BuildContext context, List<List<String>> rows) {
    if (rows.isEmpty) {
      _toast(context, 'Nothing to export — this section has no students yet.', error: true);
      return;
    }
    final name = ExportService.stampedName(
        'report-of-grades-${state.activeSubjectCode}-${state.activeSection.name}'
            .replaceAll(RegExp(r'\s+'), ''));
    final ok = ExportService.exportCsv(fileName: name, rows: [_headers, ...rows]);
    if (ok) {
      state.addAuditItem(
        'REPORT EXPORTED',
        'Exported the report of grades for ${rows.length} students as CSV.',
        state.currentTeacher.name,
        newValue: '$name.csv',
        sourceLabel: 'Report of Grades',
      );
      _toast(context, 'Exported $name.csv');
    } else {
      _toast(context, 'Export is only available when running in a browser.', error: true);
    }
  }

  void _print(BuildContext context, List<List<String>> rows) {
    if (rows.isEmpty) {
      _toast(context, 'Nothing to print — this section has no students yet.', error: true);
      return;
    }
    final course = state.activeCourse;
    final e = ExportService.escapeHtml;

    final body = StringBuffer()
      ..write('<div class="letterhead">'
          '<div class="dept">GLOBAL RECIPROCAL COLLEGES • COLLEGE OF COMPUTER STUDIES</div>'
          '<div class="inst">${e(course.subject.toUpperCase())}</div>'
          '<div class="doc">OFFICIAL REPORT OF GRADES</div>'
          '</div><hr>')
      ..write('<table class="meta">'
          '<tr><td class="label">Subject:</td><td class="value">${e(course.subject)}</td>'
          '<td class="label">Semester:</td><td class="value">${e(course.semester)}</td></tr>'
          '<tr><td class="label">Section:</td><td class="value">${e(state.activeSection.name)}</td>'
          '<td class="label">School Year:</td><td class="value">${e(course.schoolYear)}</td></tr>'
          '<tr><td class="label">Schedule:</td><td class="value">${e(course.schedule)}</td>'
          '<td class="label">Instructor:</td><td class="value">${e(state.currentTeacher.name)}</td></tr>'
          '<tr><td class="label">Sched ID:</td>'
          '<td class="value">${e(_useLab ? state.activeSection.labInviteCode : state.activeSection.inviteCode)}</td>'
          '<td class="label">Sheet:</td><td class="value">'
          '${_hasLab ? (_useLab ? 'LAB Sheet' : 'LEC Sheet') : 'Combined'}</td></tr>'
          '</table>')
      ..write(ExportService.buildHtmlTable(headers: _headers, rows: rows, centerFrom: 3))
      ..write('<div class="sigs">'
          '<div class="sig"><div class="rule"></div>'
          '<div class="name">${e(state.currentTeacher.name)}</div>'
          '<div class="role">Subject Instructor</div></div>'
          '<div class="sig"><div class="rule"></div>'
          '<div class="name">${e(state.departmentHeadNameFor(sectionId: state.activeSectionId, isLab: _useLab))}</div>'
          '<div class="role">Department Head</div></div>'
          '</div>')
      ..write('<p class="footnote">Grades marked * are computed from the work graded so far.</p>');

    final ok = ExportService.printDocument(
      title: 'Report of Grades — ${course.subject}',
      bodyHtml: body.toString(),
      fallbackFileName: '${ExportService.stampedName('report-of-grades')}.html',
    );

    if (ok) {
      state.addAuditItem(
        'REPORT PRINTED',
        'Generated the printable report of grades for ${rows.length} students.',
        state.currentTeacher.name,
        sourceLabel: 'Report of Grades',
      );
      _toast(context, 'Print document opened.');
    } else {
      _toast(context, 'Printing is only available when running in a browser.', error: true);
    }
  }

  void _toast(BuildContext context, String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE11D48) : const Color(0xFF059669),
    ));
  }

  // ---------------------------------------------------------------- WIDGETS ---

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Text(text,
            style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF475569))),
      );

  Widget _value(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Text(text.isEmpty ? '—' : text,
            style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
      );

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.all(6.0),
        child: Text(text,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
                fontSize: 9, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
      );

  Widget _cell(String text, {bool center = false}) => Padding(
        padding: const EdgeInsets.all(6.0),
        child: Text(text,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: center
                ? GoogleFonts.jetBrainsMono(
                    fontSize: 10, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A))
                : GoogleFonts.inter(
                    fontSize: 10, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A))),
      );

  Widget _signature(String name, String role) => SizedBox(
        width: 240,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(name.isEmpty ? ' ' : name,
                style: GoogleFonts.inter(
                    fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
            Container(width: 200, height: 1, color: const Color(0xFF0F172A)),
            const SizedBox(height: 4),
            Text(role,
                style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B))),
          ],
        ),
      );
}
