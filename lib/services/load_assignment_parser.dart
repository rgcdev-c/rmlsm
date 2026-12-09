import 'dart:typed_data';
import 'package:excel/excel.dart';

/// One subject + section extracted from a teacher's Excel load assignment.
class ParsedLoadSection {
  final String subjectCode;
  final String subjectTitle;
  final String sectionName;
  final String lecSchedId;
  final String labSchedId;
  final String lecSchedule;
  final String labSchedule;

  const ParsedLoadSection({
    required this.subjectCode,
    required this.subjectTitle,
    required this.sectionName,
    this.lecSchedId = '',
    this.labSchedId = '',
    this.lecSchedule = '',
    this.labSchedule = '',
  });

  String get displaySubject =>
      subjectTitle.isNotEmpty ? '$subjectCode: $subjectTitle' : subjectCode;

  String get combinedSchedule {
    if (lecSchedule.isNotEmpty && labSchedule.isNotEmpty) {
      return 'LEC: $lecSchedule | LAB: $labSchedule';
    }
    if (labSchedule.isNotEmpty) return 'LAB: $labSchedule';
    if (lecSchedule.isNotEmpty) return 'LEC: $lecSchedule';
    return '';
  }

  /// Primary invite code stored on `Section.inviteCode` (LEC if present, else LAB).
  String get primarySchedId => lecSchedId.isNotEmpty ? lecSchedId : labSchedId;
}

class _RawBlock {
  final String rawCode;
  final String section;
  final String schedId;
  final String dayAbbr;
  final String timeRange;
  final bool hasLabHint;
  final bool hasOnlineHint;

  _RawBlock({
    required this.rawCode,
    required this.section,
    required this.schedId,
    required this.dayAbbr,
    required this.timeRange,
    required this.hasLabHint,
    required this.hasOnlineHint,
  });
}

class _LegendEntry {
  final String code;
  final String description;
  final String initials;

  _LegendEntry({required this.code, required this.description, required this.initials});
}

/// Parses a GRC Temporary Load Assignment `.xlsx` timetable (or a flat
/// Subject/Section/Sched ID table) into paired LEC & LAB [ParsedLoadSection]s.
class LoadAssignmentParser {
  static const _dayMap = {
    'monday': 'M',
    'tuesday': 'T',
    'wednesday': 'W',
    'thursday': 'Th',
    'friday': 'F',
    'saturday': 'S',
    'sunday': 'Su',
  };

  static final _schedIdRe = RegExp(r'^\d{5}$');
  static final _sectionRe = RegExp(r'^[A-Z]{2,5}\s?\d{2,4}[A-Z]?$');
  static final _timeRe = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?(?:\s*(AM|PM))?$', caseSensitive: false);

  static List<ParsedLoadSection> parseBytes(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    for (final name in excel.tables.keys) {
      final sheet = excel.tables[name];
      if (sheet == null || sheet.rows.isEmpty) continue;

      final grid = _parseTimetableSheet(sheet);
      if (grid.isNotEmpty) return grid;

      final flat = _parseFlatSheet(sheet);
      if (flat.isNotEmpty) return flat;
    }
    return const [];
  }

  static String _cellStr(Data? cell) {
    final v = cell?.value;
    if (v == null) return '';
    if (v is TimeCellValue) {
      return '${v.hour}:${v.minute.toString().padLeft(2, '0')}';
    }
    if (v is DateTimeCellValue) {
      return '${v.hour}:${v.minute.toString().padLeft(2, '0')}';
    }
    if (v is IntCellValue) return v.value.toString();
    if (v is DoubleCellValue) {
      final d = v.value;
      // Excel stores bare times as a fraction of a 24-hour day (0 < d < 1).
      if (d > 0 && d < 1) {
        final totalMin = (d * 24 * 60).round();
        final h = totalMin ~/ 60;
        final m = totalMin % 60;
        return '$h:${m.toString().padLeft(2, '0')}';
      }
      return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
    }
    return v.toString().trim();
  }

  static List<ParsedLoadSection> _parseTimetableSheet(Sheet sheet) {
    final rows = sheet.rows;

    // 1. Locate the header row containing day names (Monday..Saturday).
    int headerRow = -1;
    final dayCols = <int, String>{};
    for (var r = 0; r < rows.length; r++) {
      final found = <int, String>{};
      for (var c = 0; c < rows[r].length; c++) {
        final txt = _cellStr(rows[r][c]).toLowerCase();
        if (_dayMap.containsKey(txt)) {
          found[c] = _dayMap[txt]!;
        }
      }
      if (found.length >= 3) {
        headerRow = r;
        dayCols.addAll(found);
        break;
      }
    }
    if (headerRow == -1) return const [];

    // 2. Locate the start/end time columns to the left of the first day column.
    final firstDayCol = dayCols.keys.reduce((a, b) => a < b ? a : b);
    final rowTimes = <int, ({String start, String end})>{};
    bool pastNoon = false;
    int lastStartHour = 0;

    for (var r = headerRow + 1; r < rows.length; r++) {
      final times = <String>[];
      for (var c = 0; c < firstDayCol && c < rows[r].length; c++) {
        final s = _cellStr(rows[r][c]);
        if (_timeRe.hasMatch(s)) times.add(s);
      }
      if (times.isEmpty) continue;
      final startNorm = _formatTime(times.first, pastNoon: pastNoon);
      final startHour = _parseHour(times.first);
      if (startHour == 12 || (lastStartHour >= 7 && startHour < lastStartHour)) {
        pastNoon = true;
      }
      lastStartHour = startHour;
      final startFormatted = _formatTime(times.first, pastNoon: pastNoon);
      final endRaw = times.length > 1 ? times[1] : times.first;
      final endHour = _parseHour(endRaw);
      final endPastNoon = pastNoon || endHour == 12 || (startHour < 12 && endHour < startHour);
      final endFormatted = _formatTime(endRaw, pastNoon: endPastNoon);
      rowTimes[r] = (start: startFormatted.isNotEmpty ? startFormatted : startNorm, end: endFormatted);
    }

    // 3. Index merged cell vertical spans: (startRow, col) -> endRow.
    final spanEndRow = <(int, int), int>{};
    for (final span in sheet.spannedItems) {
      final parts = span.split(':');
      if (parts.length != 2) continue;
      final start = CellIndex.indexByString(parts[0]);
      final end = CellIndex.indexByString(parts[1]);
      spanEndRow[(start.rowIndex, start.columnIndex)] = end.rowIndex;
    }

    // 4. Parse bottom CODE | DESCRIPTION legend table if present.
    final legend = _parseLegend(rows);

    // 5. Extract each class block from the day columns.
    final blocks = <_RawBlock>[];
    for (var r = headerRow + 1; r < rows.length; r++) {
      if (!rowTimes.containsKey(r)) continue;
      for (final entry in dayCols.entries) {
        final c = entry.key;
        if (c >= rows[r].length) continue;
        final text = _cellStr(rows[r][c]);
        if (text.isEmpty) continue;

        final block = _parseCellBlock(
          text: text,
          dayAbbr: entry.value,
          startRow: r,
          endRow: spanEndRow[(r, c)] ?? r,
          rowTimes: rowTimes,
        );
        if (block != null) blocks.add(block);
      }
    }
    if (blocks.isEmpty) return const [];

    // 6. Determine which codes are LAB variants (e.g. AMCL when AMC exists, or any block with LAB room hint).
    final allCodes = blocks.map((b) => b.rawCode).toSet();
    final labRoomCodes = blocks.where((b) => b.hasLabHint).map((b) => b.rawCode).toSet();
    final grouped = <String, _MutablePair>{};

    for (final b in blocks) {
      final bool looksLikeLabCode = b.rawCode.endsWith('L') &&
          b.rawCode.length > 2 &&
          (allCodes.contains(b.rawCode.substring(0, b.rawCode.length - 1)) ||
              labRoomCodes.contains(b.rawCode));
      // If a block is explicitly ONLINE without a LAB room, treat it as LEC even if typed with trailing 'L'.
      final bool isLab = looksLikeLabCode && !(b.hasOnlineHint && !b.hasLabHint);
      final baseCode = looksLikeLabCode
          ? b.rawCode.substring(0, b.rawCode.length - 1)
          : b.rawCode;

      final matched = _matchLegend(baseCode, legend);
      final subjectCode = matched?.code ?? baseCode;
      final subjectTitle = matched?.description ?? '';
      final key = '${subjectCode.toUpperCase()}|${b.section.toUpperCase()}';

      final pair = grouped.putIfAbsent(
        key,
        () => _MutablePair(
          subjectCode: subjectCode,
          subjectTitle: subjectTitle,
          sectionName: b.section,
        ),
      );

      final slot = b.timeRange.isNotEmpty ? '${b.dayAbbr} ${b.timeRange}' : '';
      if (isLab) {
        if (b.schedId.isNotEmpty) pair.labSchedId = b.schedId;
        if (slot.isNotEmpty) {
          pair.labSchedule = pair.labSchedule.isEmpty ? slot : '${pair.labSchedule}, $slot';
        }
      } else {
        if (b.schedId.isNotEmpty) pair.lecSchedId = b.schedId;
        if (slot.isNotEmpty) {
          pair.lecSchedule = pair.lecSchedule.isEmpty ? slot : '${pair.lecSchedule}, $slot';
        }
      }
    }

    final result = grouped.values.map((p) => p.toSection()).toList()
      ..sort((a, b) {
        final bySubj = a.subjectCode.compareTo(b.subjectCode);
        return bySubj != 0 ? bySubj : a.sectionName.compareTo(b.sectionName);
      });
    return result;
  }

  static _RawBlock? _parseCellBlock({
    required String text,
    required String dayAbbr,
    required int startRow,
    required int endRow,
    required Map<int, ({String start, String end})> rowTimes,
  }) {
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) return null;

    final rawCode = lines.first.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (rawCode.isEmpty || _schedIdRe.hasMatch(rawCode)) return null;

    String schedId = '';
    String section = '';
    bool hasLabHint = false;
    bool hasOnlineHint = false;

    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      final upper = line.toUpperCase();
      if (schedId.isEmpty && _schedIdRe.hasMatch(line)) {
        schedId = line;
      } else if (section.isEmpty &&
          _sectionRe.hasMatch(upper) &&
          !upper.startsWith('LAB') &&
          !upper.startsWith('ROOM') &&
          !upper.startsWith('RM')) {
        section = upper.replaceAll(' ', '');
      }
      if (upper.startsWith('LAB')) hasLabHint = true;
      if (upper.contains('ONLINE')) hasOnlineHint = true;
    }

    if (section.isEmpty && schedId.isEmpty) return null;
    if (section.isEmpty) section = schedId;

    final startSlot = rowTimes[startRow];
    final endSlot = rowTimes[endRow] ?? startSlot;
    final timeRange = (startSlot != null && endSlot != null)
        ? '${startSlot.start} - ${endSlot.end}'
        : '';

    return _RawBlock(
      rawCode: rawCode,
      section: section,
      schedId: schedId,
      dayAbbr: dayAbbr,
      timeRange: timeRange,
      hasLabHint: hasLabHint,
      hasOnlineHint: hasOnlineHint,
    );
  }

  static List<_LegendEntry> _parseLegend(List<List<Data?>> rows) {
    int legendHeader = -1;
    int codeCol = -1;
    int descCol = -1;

    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final s = _cellStr(rows[r][c]).toUpperCase();
        if (s == 'CODE') codeCol = c;
        if (s == 'DESCRIPTION') descCol = c;
      }
      if (codeCol != -1 && descCol != -1) {
        legendHeader = r;
        break;
      }
      codeCol = -1;
      descCol = -1;
    }
    if (legendHeader == -1) return const [];

    final entries = <_LegendEntry>[];
    for (var r = legendHeader + 1; r < rows.length; r++) {
      if (codeCol >= rows[r].length || descCol >= rows[r].length) continue;
      final code = _cellStr(rows[r][codeCol]).toUpperCase();
      final desc = _cellStr(rows[r][descCol]);
      if (code.isEmpty && desc.isEmpty) break;
      if (code.isEmpty || code.contains('TOTAL')) continue;

      final cleanDesc = desc
          .replaceAll(RegExp(r'\s*LEC\s*&\s*LAB\s*$', caseSensitive: false), '')
          .trim();
      final words = cleanDesc
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty && !const {'AND', 'OF', 'THE', 'IN', 'FOR', '&'}.contains(w.toUpperCase()))
          .toList();
      final initials = words.map((w) => w[0].toUpperCase()).join();
      entries.add(_LegendEntry(code: code, description: cleanDesc, initials: initials));
    }
    return entries;
  }

  static _LegendEntry? _matchLegend(String baseCode, List<_LegendEntry> legend) {
    final upper = baseCode.toUpperCase();
    for (final e in legend) {
      if (e.code == upper) return e;
    }
    for (final e in legend) {
      if (e.initials == upper) return e;
    }
    for (final e in legend) {
      if (e.code.startsWith(upper) || upper.startsWith(e.code)) return e;
    }
    return null;
  }

  /// Fallback for a flat table with columns: Subject | Section | LEC Sched ID | LAB Sched ID | Schedule.
  static List<ParsedLoadSection> _parseFlatSheet(Sheet sheet) {
    final rows = sheet.rows;
    if (rows.length < 2) return const [];
    final headers = rows.first.map((c) => _cellStr(c).toLowerCase()).toList();
    final subjCol = headers.indexWhere((h) => h.contains('subject') || h.contains('course'));
    final secCol = headers.indexWhere((h) => h.contains('section'));
    final lecCol = headers.indexWhere((h) => h.contains('lec') && h.contains('id'));
    final labCol = headers.indexWhere((h) => h.contains('lab') && h.contains('id'));
    final schedCol = headers.indexWhere((h) => h == 'schedule' || h.contains('time'));

    if (subjCol == -1 || secCol == -1) return const [];

    final out = <ParsedLoadSection>[];
    for (var r = 1; r < rows.length; r++) {
      final row = rows[r];
      String at(int idx) => (idx >= 0 && idx < row.length) ? _cellStr(row[idx]) : '';
      final subj = at(subjCol);
      final sec = at(secCol);
      if (subj.isEmpty || sec.isEmpty) continue;
      out.add(ParsedLoadSection(
        subjectCode: subj.split(':').first.trim(),
        subjectTitle: subj.contains(':') ? subj.split(':').sublist(1).join(':').trim() : '',
        sectionName: sec,
        lecSchedId: at(lecCol),
        labSchedId: at(labCol),
        lecSchedule: at(schedCol),
      ));
    }
    return out;
  }

  static int _parseHour(String raw) {
    final m = _timeRe.firstMatch(raw.trim());
    if (m == null) return 0;
    return int.tryParse(m.group(1)!) ?? 0;
  }

  static String _formatTime(String raw, {required bool pastNoon}) {
    final m = _timeRe.firstMatch(raw.trim());
    if (m == null) return raw.trim();
    final h = int.tryParse(m.group(1)!) ?? 0;
    final min = m.group(2)!;
    final explicit = m.group(3)?.toUpperCase();
    final suffix = explicit ?? ((pastNoon || h == 12 || h <= 6) ? 'PM' : 'AM');
    return '$h:$min $suffix';
  }
}

class _MutablePair {
  final String subjectCode;
  final String subjectTitle;
  final String sectionName;
  String lecSchedId = '';
  String labSchedId = '';
  String lecSchedule = '';
  String labSchedule = '';

  _MutablePair({
    required this.subjectCode,
    required this.subjectTitle,
    required this.sectionName,
  });

  ParsedLoadSection toSection() => ParsedLoadSection(
        subjectCode: subjectCode,
        subjectTitle: subjectTitle,
        sectionName: sectionName,
        lecSchedId: lecSchedId,
        labSchedId: labSchedId,
        lecSchedule: lecSchedule,
        labSchedule: labSchedule,
      );
}
