import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/services/load_assignment_parser.dart';
import 'package:gradecraft/state/app_state.dart';

Uint8List _buildSampleLoadWorkbook() {
  final excel = Excel.createExcel();
  final sheet = excel[excel.getDefaultSheet()!];

  // Header row (row 0)
  final headers = ['Start', 'End', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  for (var c = 0; c < headers.length; c++) {
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
        TextCellValue(headers[c]);
  }

  // Time slots (rows 1..8)
  final slots = [
    ('7:30', '8:00'),
    ('8:00', '8:30'),
    ('8:30', '9:00'),
    ('9:00', '9:30'),
    ('9:30', '10:00'),
    ('10:00', '10:30'),
    ('12:00', '12:30'),
    ('12:30', '1:00'),
  ];
  for (var i = 0; i < slots.length; i++) {
    final r = i + 1;
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r)).value =
        TextCellValue(slots[i].$1);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r)).value =
        TextCellValue(slots[i].$2);
  }

  // Monday 7:30 - 10:30 AMCL IT301 43165 LAB 3 (merged rows 1..6)
  sheet.merge(
    CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1),
    CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 6),
    customValue: TextCellValue('AMCL\nIT301\n43165\nLAB 3\nMR. CACHO'),
  );

  // Friday 12:00 - 1:00 AMC 43167 IT301 ONLINE (merged rows 7..8, sched ID before section!)
  sheet.merge(
    CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 7),
    CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: 8),
    customValue: TextCellValue('AMC\n43167\nIT301\nONLINE\nMR. CACHO'),
  );

  // Saturday 12:00 - 1:00 SPI IT304 43259 ROOM 5G (LEC-only subject)
  sheet.merge(
    CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: 7),
    CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: 8),
    customValue: TextCellValue('SPI\nIT304\n43259\nROOM 5G\nMR. CACHO'),
  );

  // Bottom legend table (rows 10..12)
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 10)).value =
      TextCellValue('CODE');
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 10)).value =
      TextCellValue('DESCRIPTION');
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 11)).value =
      TextCellValue('ADVMOB');
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 11)).value =
      TextCellValue('Advance Mobile Computing LEC & LAB');
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 12)).value =
      TextCellValue('SPI');
  sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 12)).value =
      TextCellValue('Social and Professional Issues');

  return Uint8List.fromList(excel.encode()!);
}

void main() {
  test('parses GRC load assignment timetable and pairs LEC + LAB by section', () {
    final parsed = LoadAssignmentParser.parseBytes(_buildSampleLoadWorkbook());
    expect(parsed.length, 2);

    final advmob = parsed.firstWhere((e) => e.subjectCode == 'ADVMOB');
    expect(advmob.subjectTitle, 'Advance Mobile Computing');
    expect(advmob.sectionName, 'IT301');
    expect(advmob.lecSchedId, '43167');
    expect(advmob.labSchedId, '43165');
    expect(advmob.combinedSchedule, contains('LEC: F 12:00 PM - 1:00 PM'));
    expect(advmob.combinedSchedule, contains('LAB: M 7:30 AM - 10:30 AM'));

    final spi = parsed.firstWhere((e) => e.subjectCode == 'SPI');
    expect(spi.sectionName, 'IT304');
    expect(spi.lecSchedId, '43259');
    expect(spi.labSchedId, isEmpty);
  });

  test('imports sections and tracks LEC-only, LAB-only, and combined enrollment', () async {
    final state = AppStateController();
    final parsed = LoadAssignmentParser.parseBytes(_buildSampleLoadWorkbook());
    final res = await state.importLoadAssignmentSections(parsed);
    expect(res.created, 2);
    expect(res.updated, 0);

    final it301 = state.sections.firstWhere((s) => s.name == 'IT301');
    expect(it301.inviteCode, '43167');
    expect(it301.labInviteCode, '43165');

    // Student 1 joins LEC only first.
    final errLec = await state.joinSectionByCode('43167', studentIdOverride: '2026-0001');
    expect(errLec, isNull);
    expect(state.isStudentEnrolledInSheet('2026-0001', it301.id, isLab: false), isTrue);
    expect(state.isStudentEnrolledInSheet('2026-0001', it301.id, isLab: true), isFalse);

    // Same student enters the LAB Sched ID -> gets BOTH in the same section.
    final errLab = await state.joinSectionByCode('43165', studentIdOverride: '2026-0001');
    expect(errLab, isNull);
    expect(state.isStudentEnrolledInSheet('2026-0001', it301.id, isLab: false), isTrue);
    expect(state.isStudentEnrolledInSheet('2026-0001', it301.id, isLab: true), isTrue);

    // Student 2 enrolls in LAB only.
    final errLabOnly = await state.joinSectionByCode('43165', studentIdOverride: '2026-0002');
    expect(errLabOnly, isNull);
    expect(state.isStudentEnrolledInSheet('2026-0002', it301.id, isLab: false), isFalse);
    expect(state.isStudentEnrolledInSheet('2026-0002', it301.id, isLab: true), isTrue);
  });

  test('handles Excel TimeCellValue, HH:MM:SS, and ONLINE typo with trailing L', () {
    final excel = Excel.createExcel();
    final sheet = excel[excel.getDefaultSheet()!];
    final headers = ['Time', '', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    for (var c = 0; c < headers.length; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
          TextCellValue(headers[c]);
    }
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1)).value =
        TimeCellValue(hour: 10, minute: 0, second: 0);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1)).value =
        TimeCellValue(hour: 10, minute: 30, second: 0);
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2)).value =
        TextCellValue('10:30:00');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 2)).value =
        TextCellValue('11:00:00');

    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 2)).value =
        TextCellValue('AMCL\nIT302\n43191\nLAB 3\nMR. CACHO');
    sheet.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 1)).value =
        TextCellValue('AMCL\n43193\nIT302\nONLINE\nMR. CACHO');

    final parsed = LoadAssignmentParser.parseBytes(Uint8List.fromList(excel.encode()!));
    expect(parsed.length, 1);
    expect(parsed.first.sectionName, 'IT302');
    expect(parsed.first.lecSchedId, '43193');
    expect(parsed.first.labSchedId, '43191');
  });
}
