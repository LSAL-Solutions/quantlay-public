import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/guild/guild_content.dart';
import 'package:quantlay/features/guild/guild_controller.dart';

class MemoryGuildStore implements GuildDraftStore {
  String? value;
  bool writable = true;
  @override
  String? read() => value;
  @override
  bool write(String next) {
    if (!writable) return false;
    value = next;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
  });

  test('device drafts preserve object, version, intent and return context without submission', () {
    final store = MemoryGuildStore();
    final c = GuildController(store: store)..overviewOffset = 812;
    final project = guildProject('closer-look')!;
    c.edit(
      c
          .draftFor(project)
          .copyWith(
            intent: GuildIntent.review,
            text: 'Compare against a held-out period.',
            researchTopic: 'Validation',
          ),
    );
    expect(c.save(project.id), isTrue);
    final restored = GuildController(store: store);
    final draft = restored.draftFor(project);
    expect(draft.objectVersion, project.version);
    expect(draft.intent, GuildIntent.review);
    expect(draft.researchTopic, 'Validation');
    expect(draft.returnOffset, 812);
    expect(draft.text, 'Compare against a held-out period.');
    final exported = jsonDecode(restored.export(project.id));
    expect(exported['status'], 'local-draft-not-submitted');
    expect(exported['requiresSubmissionConfirmation'], isTrue);
    expect(exported['returnDestination'], 'guild');
    c.dispose();
    restored.dispose();
  });

  test('saving one object never commits another unfinished contribution', () {
    final store = MemoryGuildStore();
    final c = GuildController(store: store);
    for (final p in guildProjects.take(2)) {
      c.edit(c.draftFor(p).copyWith(text: p.id));
    }
    c.save(guildProjects.first.id);
    final restored = GuildController(store: store);
    expect(restored.drafts.map((d) => d.objectId), [guildProjects.first.id]);
    expect(c.saved(guildProjects[1].id), isFalse);
    expect(c.drafts, hasLength(2));
    c.dispose();
    restored.dispose();
  });

  test(
    'blocked and unrecognised storage never claims a save or overwrites data',
    () {
      final store = MemoryGuildStore()..writable = false;
      final c = GuildController(store: store);
      c.edit(
        c.draftFor(guildProjects.first).copyWith(text: 'Keep this offer.'),
      );
      expect(c.save(guildProjects.first.id), isFalse);
      expect(c.saved(guildProjects.first.id), isFalse);
      expect(c.export(guildProjects.first.id), contains('Keep this offer.'));
      c.dispose();
      store.writable = true;
      store.value = '{"version":99,"drafts":[]}';
      final unreadable = GuildController(store: store);
      unreadable.edit(
        unreadable.draftFor(guildProjects.first).copyWith(text: 'New draft'),
      );
      expect(unreadable.save(guildProjects.first.id), isFalse);
      expect(store.value, '{"version":99,"drafts":[]}');
      unreadable.dispose();
    },
  );
}
