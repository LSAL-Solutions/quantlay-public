import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/widgets/section_index.dart';

void main() {
  testWidgets('leaving a page cancels its queued section notification', (
    t,
  ) async {
    final sections = QPageSections();
    final key = GlobalKey();
    var notifications = 0;
    sections.addListener(() => notifications++);
    sections.register(key, 'Game');
    sections.dispose();
    sections.unregister(key);
    t.binding.scheduleFrame();
    await t.pump();
    expect(notifications, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('sections notify once per frame while the page is present', (
    t,
  ) async {
    final sections = QPageSections();
    final first = GlobalKey(), second = GlobalKey();
    var notifications = 0;
    sections.addListener(() => notifications++);
    sections.register(first, 'Game');
    sections.register(second, 'Players');
    t.binding.scheduleFrame();
    await t.pump();
    expect(notifications, 1);
    expect(sections.keys, [first, second]);
    sections.unregister(first);
    t.binding.scheduleFrame();
    await t.pump();
    expect(notifications, 2);
    expect(sections.keys, [second]);
    sections.dispose();
  });
}
