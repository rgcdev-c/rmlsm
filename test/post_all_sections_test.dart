import 'package:flutter_test/flutter_test.dart';
import 'package:gradecraft/models/gradebook_models.dart';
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
}
