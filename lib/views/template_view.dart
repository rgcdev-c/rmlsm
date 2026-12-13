import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';

/// Stitch locked-surface fill for institution-fixed weights (Attendance & Term Exams).
const _kFixedFill = Color(0xFFEFF6FF);

/// GRC Crimson used for subtotal rows.
const _kTotalText = Color(0xFF9E0B0F);

const _kGridLine = Color(0xFFE2E8F0);
const _kHeaderFill = Color(0xFFF1F5F9);

/// Row order of the GF sheet's Class Standing and MTG blocks. Anything the
/// teacher adds later (Projects, Portfolio…) falls in after ASSIGNMENT.
const List<String> _kSheetOrder = [
  'Quizzes',
  'Recitations',
  'Attendance',
  'Assignments',
  'Projects',
  'Prelim Exam',
  'Midterm Exam',
  'Final Exam',
];

/// How the sheet prints each category. Only the label differs — the stored
/// category names still drive the gradebook and every activity's linkage.
const Map<String, String> _kSheetLabels = {
  'Quizzes': 'QUIZ',
  'Recitations': 'RECITATION',
  'Assignments': 'ASSIGNMENT',
  'Attendance': 'ATTENDANCE',
  'Projects': 'PROJECT',
  'Prelim Exam': 'PRELIM',
  'Midterm Exam': 'MIDTERM',
  'Final Exam': 'FINAL EXAM',
};

/// Editable draft of one grading category.
class _DraftCategory {
  final String originalName;
  String name;
  final GradingPeriod period;
  double percent;

  _DraftCategory({
    required this.name,
    required this.period,
    required this.percent,
    String? originalName,
  }) : originalName = originalName ?? name;

  bool get isExam => isExamCategory(originalName);

  /// True for the blue cells: Attendance and the term examinations.
  bool get isFixed => isFixedWeightCategory(originalName);

  String get key => '$originalName|${period.name}';
}

/// Editable draft of one transmutation band.
class _DraftRule {
  double min;
  double max;
  double numeric;
  String remarks;

  _DraftRule({
    required this.min,
    required this.max,
    required this.numeric,
    required this.remarks,
  });

  EquivalentGradeRule toRule() => EquivalentGradeRule(
        minPercentage: min,
        maxPercentage: max,
        numericGrade: numeric,
        remarks: remarks,
      );
}

class TemplateView extends StatefulWidget {
  final AppStateController state;

  const TemplateView({Key? key, required this.state}) : super(key: key);

  @override
  State<TemplateView> createState() => _TemplateViewState();
}

class _TemplateViewState extends State<TemplateView> {
  final List<_DraftCategory> _drafts = [];
  final List<_DraftRule> _rules = [];
  final Map<String, TextEditingController> _weightCtrls = {};
  final Map<String, TextEditingController> _nameCtrls = {};

  GradingSettings _settings = kDefaultGradingSettings;

  /// Fingerprint of the template these drafts were taken from, so a later
  /// database refresh can be told apart from the state we already hold.
  String _loadedSignature = '';

  /// Set once the teacher touches anything, so an incoming refresh never
  /// overwrites unsaved edits.
  bool _dirty = false;

  /// False = LEC Grade Sheet, True = LAB Grade Sheet.
  bool _isLabTemplate = false;

  /// Selected subject when a teacher customizes weights per subject (null = global default).
  String? _selectedSubject;

  static const _periods = [GradingPeriod.midterm, GradingPeriod.finalPeriod];

  List<String> _teacherSubjects() {
    if (widget.state.activePersona != 'teacher') return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final c in widget.state.courses) {
      if (c.isArchived) continue;
      if (seen.add(c.subject.toLowerCase())) out.add(c.subject);
    }
    return out;
  }

  String? _resolvedSubject() {
    final subjects = _teacherSubjects();
    if (subjects.isEmpty) return null;
    if (_selectedSubject != null && subjects.contains(_selectedSubject)) {
      return _selectedSubject;
    }
    final active = widget.state.activeCourse.subject;
    if (subjects.contains(active)) return active;
    return subjects.first;
  }

  @override
  void initState() {
    super.initState();
    _loadFromState();
    // The Supabase refresh usually lands after this screen is first built, so
    // the drafts have to be re-taken when the template finally arrives.
    widget.state.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    for (final c in _weightCtrls.values) {
      c.dispose();
    }
    for (final c in _nameCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// True once startup has settled without a database behind it.
  bool get _offline => widget.state.isBootstrapped && !widget.state.isDatabaseConnected;

  /// Everything this screen edits, flattened into a comparable string.
  String _signature() {
    final subj = _resolvedSubject();
    final activeCats = subj != null
        ? widget.state.templateForSubject(subj, isLab: _isLabTemplate)
        : (_isLabTemplate ? widget.state.labCategories : widget.state.categories);
    final cats = activeCats
        .map((c) => '${c.name}|${c.period.name}|${c.weight}')
        .toList()
      ..sort();
    final rules = widget.state.equivalentRules
        .map((r) => '${r.minPercentage}|${r.maxPercentage}|${r.numericGrade}|${r.remarks}')
        .toList();
    final s = widget.state.gradingSettings;
    // Startup reaching its conclusion counts as a change too: it decides whether
    // an empty template means "still loading" or "fall back to the standard one".
    return '${subj ?? 'global'}#${_isLabTemplate ? 'lab' : 'lec'}#${cats.join(',')}#${rules.join(',')}#${s.transmutationBase}|${s.midtermShare}'
        '#${widget.state.isBootstrapped}|${widget.state.isDatabaseConnected}';
  }

  void _onStateChanged() {
    if (!mounted || _dirty || _signature() == _loadedSignature) return;
    // The notification can arrive mid-frame; re-take the drafts once it ends.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dirty || _signature() == _loadedSignature) return;
      setState(_loadFromState);
    });
  }

  void _loadFromState() {
    _settings = widget.state.gradingSettings;

    // Running without a database connection, the saved template is never going
    // to arrive — fall back to the standard one so the sheet is still usable.
    final subj = _resolvedSubject();
    _selectedSubject = subj;
    final List<GradingCategory> source;
    if (subj != null) {
      final subjCats = widget.state.templateForSubject(subj, isLab: _isLabTemplate);
      source = subjCats.isEmpty
          ? (_isLabTemplate ? kDefaultLabGradingCategories : kDefaultGradingCategories)
          : subjCats;
    } else {
      source = _isLabTemplate
          ? (widget.state.labCategories.isEmpty
              ? kDefaultLabGradingCategories
              : widget.state.labCategories)
          : (widget.state.categories.isEmpty && _offline
              ? kDefaultGradingCategories
              : widget.state.categories);
    }

    _drafts
      ..clear()
      ..addAll(source.map((c) => _DraftCategory(
            name: c.name,
            period: c.period == GradingPeriod.prelim ? GradingPeriod.midterm : c.period,
            percent: c.weight * 100.0,
          )));

    _rules
      ..clear()
      ..addAll(widget.state.equivalentRules.map((r) => _DraftRule(
            min: r.minPercentage,
            max: r.maxPercentage,
            numeric: r.numericGrade,
            remarks: r.remarks,
          )));

    for (final d in _drafts) {
      _ctrl(d).text = _fmt(d.percent);
      _nameCtrl(d).text = _labelOf(d.name);
    }

    _loadedSignature = _signature();
    _dirty = false;
  }

  TextEditingController _ctrl(_DraftCategory d) =>
      _weightCtrls.putIfAbsent(d.key, () => TextEditingController(text: _fmt(d.percent)));

  TextEditingController _nameCtrl(_DraftCategory d) =>
      _nameCtrls.putIfAbsent(d.key, () => TextEditingController(text: _labelOf(d.name)));

  // ------------------------------------------------------------- SHEET MATH ---

  /// Where a category sits on the sheet. Unknown (teacher-defined) categories
  /// sort after the built-in class-standing rows.
  static double _orderOf(String name) {
    final i = _kSheetOrder.indexWhere((n) => n.toLowerCase() == name.toLowerCase());
    return i == -1 ? 4.5 : i.toDouble();
  }

  static String _labelOf(String name) {
    for (final entry in _kSheetLabels.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return name.toUpperCase();
  }

  List<_DraftCategory> _sorted(Iterable<_DraftCategory> src) {
    final list = src.toList();
    list.sort((a, b) {
      final byOrder = _orderOf(a.originalName).compareTo(_orderOf(b.originalName));
      return byOrder != 0 ? byOrder : a.originalName.compareTo(b.originalName);
    });
    return list;
  }

  /// Class-standing rows of one period: everything that is not an examination.
  List<_DraftCategory> _classStanding(GradingPeriod p) =>
      _sorted(_drafts.where((d) => d.period == p && !d.isExam));

  /// Examination rows of one period (the MTG / FTG block).
  List<_DraftCategory> _exams(GradingPeriod p) =>
      _sorted(_drafts.where((d) => d.period == p && d.isExam));

  double _sum(Iterable<_DraftCategory> cats) =>
      cats.fold(0.0, (total, d) => total + d.percent);

  double _csTotal(GradingPeriod p) => _sum(_classStanding(p));

  double _examTotal(GradingPeriod p) => _sum(_exams(p));

  /// TOTAL CS must fill whatever the examinations leave behind — 100 − 35 = 65
  /// with the standard template.
  double _csTarget(GradingPeriod p) => 100.0 - _examTotal(p);

  double _totalFor(GradingPeriod p) => _csTotal(p) + _examTotal(p);

  bool _csBalanced(GradingPeriod p) => (_csTotal(p) - _csTarget(p)).abs() <= 0.01;

  /// Only the white rows take input: the blue cells — Attendance and the term
  /// examinations — are set by the institution.
  bool _isEditable(_DraftCategory d) => !d.isFixed;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String _periodName(GradingPeriod p) =>
      p == GradingPeriod.midterm ? 'Midterm' : 'Final Term';

  static String _periodTitle(GradingPeriod p) => p == GradingPeriod.midterm
      ? 'MIDTERM GRADING PERIOD'
      : 'FINAL GRADING PERIOD';

  static String _examBlockName(GradingPeriod p) =>
      p == GradingPeriod.midterm ? 'MTG' : 'FTG';

  // ---------------------------------------------------------------- ACTIONS ---

  void _save() async {
    for (final p in _periods) {
      final csTotal = _csTotal(p);
      final target = _csTarget(p);

      if (target < 0) {
        _toast(
          '${_periodName(p)} examinations already total ${_fmt(_examTotal(p))}%. '
          'Reduce them below 100% before setting class standing.',
          error: true,
        );
        return;
      }

      if (!_csBalanced(p)) {
        _toast(
          '${_periodName(p)} TOTAL CS is ${_fmt(csTotal)}% — it must be exactly '
          '${_fmt(target)}%. Adjust the class-standing categories to match.',
          error: true,
        );
        return;
      }

      final total = _totalFor(p);
      if ((total - 100.0).abs() > 0.01) {
        _toast(
          '${_periodName(p)} grand total is ${_fmt(total)}%. Each period must '
          'total exactly 100% before saving.',
          error: true,
        );
        return;
      }
    }

    for (final p in _periods) {
      final seenNames = <String>{};
      for (final d in _drafts.where((x) => x.period == p)) {
        final trimmed = d.name.trim();
        if (trimmed.isEmpty) {
          _toast('${_periodName(p)} has a category with an empty name.', error: true);
          return;
        }
        if (!d.isFixed && (isExamCategory(trimmed) || isFixedWeightCategory(trimmed))) {
          _toast('"$trimmed" is reserved for a fixed category.', error: true);
          return;
        }
        if (!seenNames.add(trimmed.toLowerCase())) {
          _toast('Duplicate category "$trimmed" in ${_periodName(p)}.', error: true);
          return;
        }
      }
    }

    final invalid = _rules.where((r) => r.max < r.min).toList();
    if (invalid.isNotEmpty) {
      _toast('Every grade band needs a maximum at or above its minimum.', error: true);
      return;
    }

    final subj = _resolvedSubject();
    for (final d in _drafts) {
      final trimmed = d.name.trim();
      if (trimmed.toLowerCase() != d.originalName.toLowerCase()) {
        widget.state.renameGradingCategory(
          d.originalName,
          trimmed,
          d.period,
          subject: subj,
          isLab: _isLabTemplate,
        );
      }
    }

    final updatedCats = _drafts
        .map((d) => GradingCategory(name: d.name.trim(), weight: d.percent / 100.0, period: d.period))
        .toList();
    if (subj != null) {
      widget.state.saveSubjectGradingTemplate(subj, updatedCats, isLab: _isLabTemplate);
    } else if (_isLabTemplate) {
      widget.state.saveLabGradingTemplate(updatedCats);
    } else {
      widget.state.saveGradingTemplate(updatedCats);
    }

    await widget.state.saveGradingSettings(_settings);
    await widget.state.saveEquivalentRules(_rules.map((r) => r.toRule()).toList());

    if (!mounted) return;
    // The drafts are now the saved truth, so re-sync originalName and allow future refreshes.
    setState(_loadFromState);
    final sheetName = _isLabTemplate ? 'LAB' : 'LEC';
    _toast(
      subj != null
          ? '$sheetName grading setup saved for "$subj".'
          : '$sheetName grading setup saved. The gradebook and reports now use these rules.',
    );
  }

  void _restoreDefaults() {
    setState(() {
      _dirty = true;
      _settings = kDefaultGradingSettings;
      final defaults = _isLabTemplate ? kDefaultLabGradingCategories : kDefaultGradingCategories;
      _drafts
        ..clear()
        ..addAll(defaults.map((c) => _DraftCategory(
              name: c.name,
              period: c.period,
              percent: c.weight * 100.0,
            )));
      _rules
        ..clear()
        ..addAll(kDefaultEquivalentGradeRules.map((r) => _DraftRule(
              min: r.minPercentage,
              max: r.maxPercentage,
              numeric: r.numericGrade,
              remarks: r.remarks,
            )));
      for (final d in _drafts) {
        _ctrl(d).text = _fmt(d.percent);
        _nameCtrl(d).text = _labelOf(d.name);
      }
    });
    _toast('Restored the standard template. Press Save & Apply to commit.');
  }

  void _showAddCategoryDialog(GradingPeriod period) {
    final nameCtrl = TextEditingController();
    final weightCtrl = TextEditingController(text: '0');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add Class-Standing Category — ${_periodName(period)}',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Custom categories (Projects, Portfolio, Fieldwork…) are weighted and '
                'computed exactly like the built-in ones. Their weight comes out of '
                'the ${_fmt(_csTarget(period))}% TOTAL CS pool, so the other '
                'class-standing rows must give way.',
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Category name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: weightCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Weight (%)', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF9E0B0F)),
            onPressed: () {
              final name = nameCtrl.text.trim();
              final w = double.tryParse(weightCtrl.text);
              if (name.isEmpty || w == null || w < 0 || w > 100) {
                _toast('Enter a name and a weight between 0 and 100.', error: true);
                return;
              }
              if (isExamCategory(name)) {
                _toast('"$name" is an examination category, not class standing.',
                    error: true);
                return;
              }
              if (_drafts.any(
                  (d) => d.period == period && d.name.toLowerCase() == name.toLowerCase())) {
                _toast('"$name" already exists in this period.', error: true);
                return;
              }
              setState(() {
                final d = _DraftCategory(name: name, period: period, percent: w);
                _drafts.add(d);
                _ctrl(d).text = _fmt(w);
                _nameCtrl(d).text = _labelOf(name);
                _dirty = true;
              });
              Navigator.pop(context);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _removeCategory(_DraftCategory d) {
    setState(() {
      _drafts.removeWhere((x) => x.key == d.key);
      _weightCtrls.remove(d.key)?.dispose();
      _nameCtrls.remove(d.key)?.dispose();
      _dirty = true;
    });
    // Removal is committed to the database on save; do it eagerly so the
    // category cannot reappear from a background refresh.
    widget.state.deleteGradingCategory(d.originalName, d.period);
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE11D48) : const Color(0xFF059669),
    ));
  }

  // ------------------------------------------------------------------ BUILD ---

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            _buildSheetTypeToggle(),
            if (_offline) ...[
              const SizedBox(height: 16),
              _offlineBanner(),
            ],
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth > 980;
                final panels = _periods.map(_buildPeriodPanel).toList();
                if (!wide) {
                  return Column(
                    children: [
                      panels[0],
                      const SizedBox(height: 20),
                      panels[1],
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: panels[0]),
                    const SizedBox(width: 20),
                    Expanded(child: panels[1]),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            _buildFormulaPanel(),
            const SizedBox(height: 24),
            _buildTransmutationPanel(),
            const SizedBox(height: 24),
            _buildVisibilityPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetTypeToggle() {
    Widget tab(String label, bool isLab) {
      final selected = _isLabTemplate == isLab;
      return InkWell(
        onTap: () {
          if (_isLabTemplate == isLab) return;
          setState(() {
            _isLabTemplate = isLab;
            _dirty = false;
            _loadFromState();
          });
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? const Color(0xFF9E0B0F) : const Color(0xFF475569),
            ),
          ),
        ),
      );
    }

    final subjects = _teacherSubjects();
    final currentSubj = _resolvedSubject();

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (subjects.isNotEmpty)
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: currentSubj,
                isDense: true,
                icon: const Icon(Icons.expand_more, size: 18, color: Color(0xFF475569)),
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
                items: subjects
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) {
                  if (val == null || val == _selectedSubject) return;
                  setState(() {
                    _selectedSubject = val;
                    _dirty = false;
                    _loadFromState();
                  });
                },
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tab('LEC Grade Sheet', false),
              const SizedBox(width: 4),
              tab('LAB Grade Sheet', true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Define the weighted categories for each grading period and the '
                'equivalent grade scale used across the gradebook and reports.',
                style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
              ),
              const SizedBox(height: 4),
              Text(
                'Grading Template Setup',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _restoreDefaults,
          icon: const Icon(Icons.restart_alt, size: 16),
          label: const Text('Restore Defaults'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            foregroundColor: const Color(0xFF475569),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Save & Apply Template'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            backgroundColor: const Color(0xFF9E0B0F),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ],
    );
  }

  Widget _offlineBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cloud_off, size: 18, color: Color(0xFFB45309)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Not connected to the database — showing the standard template',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'The app was launched without its Supabase keys, so your saved '
                  'weights could not be read and anything saved here stays on this '
                  'device. Start it with ./run.ps1, or the bundled VS Code '
                  'configuration, to load the real template.',
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF92400E)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel({required String title, required String subtitle, required Widget child, Widget? trailing}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A))),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: const Color(0xFF64748B))),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(20), child: child),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ SHEET PANEL ---

  Widget _buildPeriodPanel(GradingPeriod period) {
    final cs = _classStanding(period);
    final exams = _exams(period);
    final csTotal = _csTotal(period);
    final examTotal = _examTotal(period);
    final target = _csTarget(period);
    final grand = csTotal + examTotal;
    final balanced = _csBalanced(period);
    final empty = cs.isEmpty && exams.isEmpty;

    return _panel(
      title: _periodTitle(period),
      subtitle: period == GradingPeriod.midterm
          ? 'Class standing plus the Prelim and Midterm examinations'
          : 'Class standing plus the Final examination',
      trailing: empty
          ? null
          : _statusChip(
              '${_fmt(grand)} / 100%',
              ok: balanced && (grand - 100.0).abs() <= 0.01,
            ),
      child: empty
          ? _emptyPeriod(period)
          : _periodBody(period, cs, exams, csTotal, examTotal, target, grand),
    );
  }

  /// A period with no rows at all: still fetching before startup settles,
  /// otherwise a template that genuinely has nothing for this period.
  Widget _emptyPeriod(GradingPeriod period) {
    if (!widget.state.isBootstrapped) {
      return Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(
            'Loading the grading template…',
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'This period has no categories. Add them here, or press Restore '
          'Defaults to rebuild the standard sheet.',
          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _showAddCategoryDialog(period),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add category'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF9E0B0F)),
          ),
        ),
      ],
    );
  }

  Widget _periodBody(
    GradingPeriod period,
    List<_DraftCategory> cs,
    List<_DraftCategory> exams,
    double csTotal,
    double examTotal,
    double target,
    double grand,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockLabel('Class Standing'),
        const SizedBox(height: 8),
        _sheetTable([
          _headerRow(),
          ...cs.map((d) => _weightRow(d)),
          _totalRow('TOTAL CS', csTotal, target: target),
        ]),
        const SizedBox(height: 8),
        _balanceHint(period, csTotal, target),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _showAddCategoryDialog(period),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add category'),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF9E0B0F)),
          ),
        ),
        const SizedBox(height: 16),
        _blockLabel(_examBlockName(period)),
        const SizedBox(height: 8),
        _sheetTable([
          ...exams.map((d) => _weightRow(d)),
          if (exams.length > 1) _totalRow('${_examBlockName(period)} TOTAL', examTotal),
        ]),
        const SizedBox(height: 16),
        _sheetTable([
          _totalRow('GRAND TOTAL', grand, target: 100.0, italic: true),
        ]),
      ],
    );
  }

  Widget _blockLabel(String text) => Text(
        text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF0F172A),
        ),
      );

  Widget _statusChip(String text, {required bool ok}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: ok ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: ok ? const Color(0xFFA7F3D0) : const Color(0xFFFECDD3)),
        ),
        child: Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
          ),
        ),
      );

  Widget _sheetTable(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(const Divider(height: 1, thickness: 1, color: _kGridLine));
      }
      children.add(rows[i]);
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: _kGridLine),
        borderRadius: BorderRadius.circular(6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  /// One line of the sheet: label cell, % cell, and the row's action slot.
  Widget _row({
    required Widget label,
    required Widget value,
    Color? fill,
    Widget? action,
  }) {
    return Container(
      color: fill,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: label,
            ),
          ),
          Container(
            width: 104,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: _kGridLine)),
            ),
            child: value,
          ),
          SizedBox(width: 36, child: action ?? const SizedBox.shrink()),
        ],
      ),
    );
  }

  Widget _headerRow() => _row(
        fill: _kHeaderFill,
        label: Text(
          'GE',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF475569),
          ),
        ),
        value: Text(
          '%',
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF475569),
          ),
        ),
      );

  Widget _weightRow(_DraftCategory d) {
    final editable = _isEditable(d);
    final removable = editable && !d.isExam;

    return _row(
      fill: d.isFixed ? _kFixedFill : null,
      label: Row(
        children: [
          Expanded(
            child: removable
                ? TextField(
                    controller: _nameCtrl(d),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF9E0B0F)),
                      ),
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                      suffixIcon: Icon(Icons.edit_outlined, size: 13, color: Color(0xFF94A3B8)),
                      suffixIconConstraints: BoxConstraints(minWidth: 20, minHeight: 20),
                    ),
                    onChanged: (v) {
                      final trimmed = v.trim();
                      // Keep the stored name (e.g. "Quizzes") unchanged when the label matches it.
                      d.name = trimmed.toLowerCase() == _labelOf(d.originalName).toLowerCase()
                          ? d.originalName
                          : trimmed;
                      _dirty = true;
                    },
                  )
                : Text(
                    _labelOf(d.name),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: d.isFixed ? const Color(0xFF1E40AF) : const Color(0xFF0F172A),
                    ),
                  ),
          ),
          // Only the blue cells carry a lock; every other row takes input.
          if (d.isFixed)
            const Tooltip(
              message: 'Fixed weight — set by the institution',
              child: Icon(Icons.lock_outline, size: 14, color: Color(0xFF1E40AF)),
            ),
        ],
      ),
      value: editable
          ? _percentField(d)
          : Text(
              '${_fmt(d.percent)}%',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: d.isFixed ? const Color(0xFF1E40AF) : const Color(0xFF0F172A),
              ),
            ),
      action: removable
          ? IconButton(
              onPressed: () => _removeCategory(d),
              icon: const Icon(Icons.delete_outline, size: 16),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              color: const Color(0xFFDC2626),
              tooltip: 'Remove ${d.name}',
            )
          : null,
    );
  }

  Widget _percentField(_DraftCategory d) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: TextField(
        controller: _ctrl(d),
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: GoogleFonts.jetBrainsMono(fontSize: 12, fontWeight: FontWeight.w600),
        decoration: const InputDecoration(
          isDense: true,
          suffixText: '%',
          suffixStyle: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          border: OutlineInputBorder(),
        ),
        onChanged: (v) {
          final parsed = v.trim().isEmpty ? 0.0 : double.tryParse(v);
          if (parsed != null && parsed >= 0 && parsed <= 100) {
            setState(() {
              d.percent = parsed;
              _dirty = true;
            });
          }
        },
      ),
    );
  }

  /// A subtotal line — red and bold, the way the sheet prints it. When a
  /// [target] is given the figure turns red-on-pink until it matches.
  Widget _totalRow(String label, double value, {double? target, bool italic = false}) {
    final ok = target == null || (value - target).abs() <= 0.01;

    return _row(
      fill: ok ? null : const Color(0xFFFFF1F2),
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          color: const Color(0xFF0F172A),
        ),
      ),
      value: Text(
        '${_fmt(value)}%',
        style: GoogleFonts.jetBrainsMono(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          color: ok ? _kTotalText : const Color(0xFFBE123C),
        ),
      ),
      action: target == null
          ? null
          : Icon(
              ok ? Icons.check_circle : Icons.error_outline,
              size: 16,
              color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
            ),
    );
  }

  /// Tells the teacher exactly how much of the class-standing pool is left.
  Widget _balanceHint(GradingPeriod period, double csTotal, double target) {
    final diff = target - csTotal;
    final ok = diff.abs() <= 0.01;
    final locked = _sum(_classStanding(period).where((d) => !_isEditable(d)));

    final message = ok
        ? 'TOTAL CS is balanced at ${_fmt(target)}% — '
            '${_fmt(target - locked)}% shared across the adjustable categories '
            'plus ${_fmt(locked)}% fixed.'
        : diff > 0
            ? 'Allocate ${_fmt(diff)}% more to reach a TOTAL CS of ${_fmt(target)}%.'
            : 'Over by ${_fmt(-diff)}% — TOTAL CS must come down to ${_fmt(target)}%.';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          ok ? Icons.check_circle_outline : Icons.info_outline,
          size: 14,
          color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: ok ? const Color(0xFF047857) : const Color(0xFFBE123C),
            ),
          ),
        ),
      ],
    );
  }

  /// The two constants baked into the spreadsheet's formulas: the "+50" in
  /// `raw/HPS*50+50`, and MTG's share of the final grade.
  Widget _buildFormulaPanel() {
    final s = _settings;
    final span = (100 - s.transmutationBase).toStringAsFixed(0);
    final base = s.transmutationBase.toStringAsFixed(0);

    return _panel(
      title: 'Computation Formula',
      subtitle: 'How raw scores become percentages, and how the two terms combine',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              s.transmutationBase == 0
                  ? 'group % = SUM(raw) / SUM(HPS) × 100'
                  : 'group % = SUM(raw) / SUM(HPS) × $span + $base',
              style: GoogleFonts.jetBrainsMono(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.transmutationBase == 0
                ? 'Straight percentage: a zero raw score is 0%.'
                : 'A zero raw score transmutes to $base%, a perfect score to 100%. '
                    'This is the arrangement used by GRADESHEET TEMPLATE.xlsx.',
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 18),
          Text(
            'Transmutation base: $base',
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          Slider(
            value: s.transmutationBase.clamp(0, 75),
            min: 0,
            max: 75,
            divisions: 15,
            label: base,
            onChanged: (v) => setState(() {
              _settings = _settings.copyWith(transmutationBase: v);
              _dirty = true;
            }),
          ),
          const SizedBox(height: 8),
          Text(
            'Final grade split: MTG ${(s.midtermShare * 100).toStringAsFixed(0)}% · '
            'FTG ${(s.finalShare * 100).toStringAsFixed(0)}%',
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          Slider(
            value: s.midtermShare.clamp(0, 1),
            min: 0,
            max: 1,
            divisions: 20,
            label: '${(s.midtermShare * 100).toStringAsFixed(0)}%',
            onChanged: (v) => setState(() {
              _settings = _settings.copyWith(midtermShare: v);
              _dirty = true;
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildTransmutationPanel() {
    return _panel(
      title: 'Equivalent Grade & Remarks Mapping',
      subtitle: 'Percentage bands transmuted into the numeric grade and remark printed on reports',
      trailing: TextButton.icon(
        onPressed: () {
          setState(() {
            _rules.insert(0, _DraftRule(min: 0, max: 0, numeric: 5.00, remarks: 'FAILED'));
            _dirty = true;
          });
        },
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add band'),
        style: TextButton.styleFrom(foregroundColor: const Color(0xFF9E0B0F)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                _ruleHeader('MIN %', 90),
                _ruleHeader('MAX %', 90),
                _ruleHeader('NUMERIC GRADE', 120),
                _ruleHeader('REMARKS', 160),
                const Spacer(),
                const SizedBox(width: 40),
              ],
            ),
          ),
          if (_rules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No bands defined — the built-in institutional scale will be used.',
                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
              ),
            ),
          for (var i = 0; i < _rules.length; i++) _buildRuleRow(i),
        ],
      ),
    );
  }

  Widget _ruleHeader(String label, double width) => SizedBox(
        width: width,
        child: Text(
          label,
          style: GoogleFonts.inter(
              fontSize: 9.5, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
        ),
      );

  Widget _buildRuleRow(int index) {
    final r = _rules[index];
    final invalid = r.max < r.min;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          _numField(
            width: 90,
            initial: r.min,
            onChanged: (v) => setState(() {
              r.min = v;
              _dirty = true;
            }),
          ),
          _numField(
            width: 90,
            initial: r.max,
            onChanged: (v) => setState(() {
              r.max = v;
              _dirty = true;
            }),
            error: invalid,
          ),
          _numField(
            width: 120,
            initial: r.numeric,
            decimals: 2,
            onChanged: (v) => setState(() {
              r.numeric = v;
              _dirty = true;
            }),
          ),
          SizedBox(
            width: 160,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextFormField(
                initialValue: r.remarks,
                style: GoogleFonts.inter(fontSize: 12),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) {
                  r.remarks = v;
                  _dirty = true;
                },
              ),
            ),
          ),
          Expanded(
            child: Text(
              invalid ? 'Maximum must be at or above the minimum' : '',
              style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFFDC2626)),
            ),
          ),
          IconButton(
            onPressed: () => setState(() {
              _rules.removeAt(index);
              _dirty = true;
            }),
            icon: const Icon(Icons.delete_outline, size: 18),
            color: const Color(0xFFDC2626),
            tooltip: 'Remove band',
          ),
        ],
      ),
    );
  }

  Widget _numField({
    required double width,
    required double initial,
    required ValueChanged<double> onChanged,
    int decimals = 1,
    bool error = false,
  }) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: TextFormField(
          initialValue: decimals == 2 ? initial.toStringAsFixed(2) : _fmt(initial),
          keyboardType: TextInputType.number,
          style: GoogleFonts.inter(fontSize: 12),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            border: const OutlineInputBorder(),
            enabledBorder: error
                ? const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFFDC2626)))
                : null,
          ),
          onChanged: (v) {
            final parsed = double.tryParse(v);
            if (parsed != null) onChanged(parsed);
          },
        ),
      ),
    );
  }

  Widget _buildVisibilityPanel() {
    final course = widget.state.activeCourse;
    final visible = widget.state.gradesVisibleFor(course.id);

    return _panel(
      title: 'Student Grade Visibility',
      subtitle: 'Controls whether students of "${course.subject}" can see their computed standing',
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeThumbColor: const Color(0xFF9E0B0F),
        value: visible,
        title: Text(
          visible ? 'Grade standing is released to students' : 'Grade standing is hidden from students',
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          'Students always see their lessons, activities and submission status. '
          'This only governs the computed grade breakdown.',
          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
        ),
        onChanged: course.id.isEmpty
            ? null
            : (v) => widget.state.setGradeVisibility(course.id, v),
      ),
    );
  }
}
