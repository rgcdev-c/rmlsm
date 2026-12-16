import 'dart:typed_data';
import 'package:excel/excel.dart';

import 'export_platform_stub.dart'
    if (dart.library.js_interop) 'export_platform_web.dart' as platform;

/// Produces spreadsheet and print-ready output from gradebook data.
///
/// Everything is generated locally in the browser — no data is uploaded to
/// produce an export.
class ExportService {
  /// False on desktop builds, where browser download/print APIs are unavailable.
  static bool get isSupported => platform.isSupported;

  /// Writes [rows] as a CSV file the user downloads. Row 0 is treated as the
  /// header. Returns false if the browser refused the download.
  static bool exportCsv({
    required String fileName,
    required List<List<String>> rows,
  }) {
    final buffer = StringBuffer();
    for (final row in rows) {
      buffer.writeln(row.map(escapeCsv).join(','));
    }
    return platform.downloadTextFile(
      fileName.endsWith('.csv') ? fileName : '$fileName.csv',
      buffer.toString(),
      'text/csv;charset=utf-8',
    );
  }

  /// Opens a clean print document (A4 styled) and triggers the print dialog.
  /// Falls back to downloading the same document as an .html file when the
  /// browser blocks the popup, so the teacher never loses the output.
  static bool printDocument({
    required String title,
    required String bodyHtml,
    String? fallbackFileName,
  }) {
    if (platform.printHtmlDocument(title, bodyHtml)) return true;
    return platform.downloadTextFile(
      fallbackFileName ?? 'gradecraft-report.html',
      '<!doctype html><html><head><meta charset="utf-8"><title>$title</title></head>'
          '<body>$bodyHtml</body></html>',
      'text/html;charset=utf-8',
    );
  }

  /// Downloads an arbitrary text document (used for the HTML report export).
  static bool downloadText({
    required String fileName,
    required String content,
    String mimeType = 'text/plain;charset=utf-8',
  }) {
    return platform.downloadTextFile(fileName, content, mimeType);
  }

  /// Builds a multi-sheet `.xlsx` workbook matching `GRADESHEET TEMPLATE.xlsx` tabs.
  /// Numeric cells are typed as numbers so Excel formulas can reference them directly.
  static Uint8List? buildExcelWorkbookBytes(Map<String, List<List<String>>> sheets) {
    if (sheets.isEmpty) return null;
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    for (final entry in sheets.entries) {
      final sheet = excel[entry.key];
      for (final row in entry.value) {
        sheet.appendRow(row.map<CellValue?>((cell) {
          final trimmed = cell.trim();
          final asInt = int.tryParse(trimmed);
          // Keep 5-digit Sched IDs and hyphenated Student IDs as text.
          if (asInt != null && trimmed.length < 5 && !trimmed.startsWith('0')) {
            return IntCellValue(asInt);
          }
          final asDouble = double.tryParse(trimmed);
          if (asDouble != null && trimmed.contains('.')) {
            return DoubleCellValue(asDouble);
          }
          return TextCellValue(cell);
        }).toList());
      }
    }
    if (defaultSheet != null && !sheets.containsKey(defaultSheet)) {
      excel.delete(defaultSheet);
    }
    final encoded = excel.encode();
    return encoded == null ? null : Uint8List.fromList(encoded);
  }

  /// Exports [sheets] as a downloadable `.xlsx` workbook in the browser.
  static bool exportExcelWorkbook({
    required String fileName,
    required Map<String, List<List<String>>> sheets,
  }) {
    final bytes = buildExcelWorkbookBytes(sheets);
    if (bytes == null) return false;
    final name = fileName.endsWith('.xlsx') ? fileName : '$fileName.xlsx';
    return platform.downloadBinaryFile(
      name,
      bytes,
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  static String? readLocalValue(String key) => platform.readLocalStorage(key);

  static void writeLocalValue(String key, String value) =>
      platform.writeLocalStorage(key, value);

  static void removeLocalValue(String key) => platform.removeLocalStorage(key);

  /// Quotes a CSV field when it contains a delimiter, quote or newline.
  static String escapeCsv(String value) {
    if (value.contains(RegExp(r'[",\r\n]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  /// Escapes text destined for the generated print document.
  static String escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  /// Builds a `<table class="grid">` from a header row and body rows.
  /// [centerFrom] is the first column index rendered centre-aligned.
  static String buildHtmlTable({
    required List<String> headers,
    required List<List<String>> rows,
    int centerFrom = 2,
  }) {
    final b = StringBuffer('<table class="grid"><thead><tr>');
    for (final h in headers) {
      b.write('<th>${escapeHtml(h)}</th>');
    }
    b.write('</tr></thead><tbody>');
    for (final row in rows) {
      b.write('<tr>');
      for (var i = 0; i < row.length; i++) {
        final cls = i >= centerFrom || i == 0 ? ' class="c"' : '';
        b.write('<td$cls>${escapeHtml(row[i])}</td>');
      }
      b.write('</tr>');
    }
    b.write('</tbody></table>');
    return b.toString();
  }

  /// Timestamped filename stem, e.g. `gradebook-midterm-2026-08-16`.
  static String stampedName(String stem) {
    final now = DateTime.now();
    final d = '${now.year}-${_two(now.month)}-${_two(now.day)}';
    return '$stem-$d';
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}
