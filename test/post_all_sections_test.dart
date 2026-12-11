import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
import 'package:gradecraft/services/load_assignment_parser.dart';
import 'package:gradecraft/state/app_state.dart';

void main() {
  test('addLesson and addAnnouncement with allSections: true post to every section in active course', () async {
    final state = AppStateController();
    await state.addSection(id: 'sec-1', name: '301', courseId: 'c1', inviteCode: '11111');
    await state.addSection(id: 'sec-2', name: '302', courseId: 'c1', inviteCode: '22222');
    await state.addSection(id: 'sec-other', name: '401', courseId: 'c2', inviteCode: '33333');
    state.setActiveSection('sec-1');

    await state.addLesson(
      const Lesson(
        id: 'l-1',
        title: 'Week 1',
        description: 'Intro',
        duration: 'Week 1',
        resources: [],
        sectionId: 'sec-1',
        courseId: 'c1',
      ),
      allSections: true,
    );

    await state.addAnnouncement(
      const Announcement(
        id: 'ann-1',
        title: 'Quiz Tomorrow',
        content: 'Study Ch 1',
        createdAt: '2026-12-10T00:00:00Z',
        sectionId: 'sec-1',
        courseId: 'c1',
      ),
      allSections: true,
    );

    expect(state.lessons.map((l) => l.id).toList(), ['l-1_sec-1']);
    expect(state.announcements.map((a) => a.id).toList(), ['ann-1_sec-1']);

    state.setActiveSection('sec-2');
    expect(state.lessons.map((l) => l.id).toList(), ['l-1_sec-2']);
    expect(state.announcements.map((a) => a.id).toList(), ['ann-1_sec-2']);

    state.setActiveSection('sec-other');
    expect(state.lessons, isEmpty);
    expect(state.announcements, isEmpty);
  });

  test('allSections: true also spans per-section courses sharing the same subject', () async {
    final state = AppStateController();
    await state.importLoadAssignmentSections(const [
      ParsedLoadSection(subjectCode: 'APPDEV', subjectTitle: 'App Dev', sectionName: 'IT301', lecSchedId: '10001'),
      ParsedLoadSection(subjectCode: 'APPDEV', subjectTitle: 'App Dev', sectionName: 'IT302', lecSchedId: '10002'),
      ParsedLoadSection(subjectCode: 'NET101', subjectTitle: 'Networking', sectionName: 'IT301', lecSchedId: '20001'),
    ]);

    final appDevSecs = state.sections.where((s) => s.name == 'IT301' || s.name == 'IT302').toList();
    final it301 = appDevSecs.firstWhere((s) => s.inviteCode == '10001');
    final it302 = appDevSecs.firstWhere((s) => s.inviteCode == '10002');
    final netSec = state.sections.firstWhere((s) => s.inviteCode == '20001');

    state.setActiveSection(it301.id);
    expect(state.activeSubjectSections.map((s) => s.id).toSet(), {it301.id, it302.id});

    await state.addLesson(
      Lesson(
        id: 'l-2',
        title: 'Module 1',
        description: 'Flutter',
        duration: 'Week 1',
        resources: const [],
        sectionId: it301.id,
        courseId: it301.courseId,
      ),
      allSections: true,
    );

    expect(state.lessons.map((l) => l.id).toList(), ['l-2_${it301.id}']);
    state.setActiveSection(it302.id);
    expect(state.lessons.map((l) => l.id).toList(), ['l-2_${it302.id}']);

    state.setActiveSection(netSec.id);
    expect(state.lessons, isEmpty);
  });

  test('sectionIds posts only to the chosen sections', () async {
    final state = AppStateController();
    await state.importLoadAssignmentSections(const [
      ParsedLoadSection(subjectCode: 'APPDEV', subjectTitle: 'App Dev', sectionName: 'IT301', lecSchedId: '10001'),
      ParsedLoadSection(subjectCode: 'APPDEV', subjectTitle: 'App Dev', sectionName: 'IT302', lecSchedId: '10002'),
      ParsedLoadSection(subjectCode: 'APPDEV', subjectTitle: 'App Dev', sectionName: 'IT303', lecSchedId: '10003'),
    ]);
    final it301 = state.sections.firstWhere((s) => s.inviteCode == '10001');
    final it302 = state.sections.firstWhere((s) => s.inviteCode == '10002');
    final it303 = state.sections.firstWhere((s) => s.inviteCode == '10003');
    state.setActiveSection(it301.id);

    await state.addLesson(
      Lesson(
        id: 'l-3',
        title: 'Week 2',
        description: 'Only 301 and 303',
        duration: 'Week 2',
        resources: const [],
        sectionId: it301.id,
        courseId: it301.courseId,
      ),
      sectionIds: {it301.id, it303.id},
    );

    expect(state.lessons.map((l) => l.id).toList(), ['l-3_${it301.id}']);
    state.setActiveSection(it302.id);
    expect(state.lessons, isEmpty);
    state.setActiveSection(it303.id);
    expect(state.lessons.map((l) => l.id).toList(), ['l-3_${it303.id}']);
  });
}
