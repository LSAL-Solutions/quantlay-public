import 'dart:convert';

import '../../platform/preferences_service.dart';

import 'package:flutter/foundation.dart';

import 'guild_content.dart';

enum GuildIntent {
  help('I can help'),
  want('I want this'),
  use('I’d use this'),
  propose('Propose an idea'),
  research('Research'),
  code('Code'),
  data('Offer data'),
  review('Testing & review'),
  design('Design');

  const GuildIntent(this.label);
  final String label;
}

/// The future account boundary receives this context, never an instruction to
/// submit automatically. No credentials, contribution service, or payment API
/// is called by this device-only implementation.
@immutable
class GuildDraft {
  const GuildDraft({
    required this.objectId,
    required this.objectVersion,
    required this.category,
    this.intent = GuildIntent.help,
    this.text = '',
    this.researchTopic,
    this.sport,
    this.returnOffset = 0,
  });
  final String objectId, objectVersion, text;
  final GuildCategory category;
  final GuildIntent intent;
  final String? researchTopic, sport;
  final double returnOffset;

  GuildDraft copyWith({
    GuildIntent? intent,
    String? text,
    String? researchTopic,
    double? returnOffset,
  }) => GuildDraft(
    objectId: objectId,
    objectVersion: objectVersion,
    category: category,
    intent: intent ?? this.intent,
    text: text ?? this.text,
    researchTopic: researchTopic ?? this.researchTopic,
    sport: sport,
    returnOffset: returnOffset ?? this.returnOffset,
  );

  Map<String, Object?> toJson() => {
    'objectId': objectId,
    'objectVersion': objectVersion,
    'category': category.name,
    'intent': intent.name,
    'text': text,
    'researchTopic': researchTopic,
    'sport': sport,
    'returnOffset': returnOffset,
    'returnDestination': 'guild',
    'requiresSubmissionConfirmation': true,
  };

  static GuildDraft fromJson(Map<String, dynamic> json) {
    final project = guildProject(json['objectId'] as String);
    if (project == null || json['objectVersion'] != project.version) {
      throw const FormatException('Unrecognised Guild object or version.');
    }
    final intent = GuildIntent.values.byName(json['intent'] as String);
    final topic = json['researchTopic'] as String?;
    if (topic != null && !guildResearchTopics.containsKey(topic)) {
      throw const FormatException('Unrecognised research topic.');
    }
    final text = json['text'] as String;
    if (text.length > 6000) throw const FormatException('Draft is too long.');
    final offset = (json['returnOffset'] as num?)?.toDouble() ?? 0;
    return GuildDraft(
      objectId: project.id,
      objectVersion: project.version,
      category: project.category,
      intent: intent,
      text: text,
      researchTopic: topic,
      sport: project.sport,
      returnOffset: offset.isFinite && offset >= 0 ? offset : 0,
    );
  }
}

abstract interface class GuildDraftStore {
  String? read();
  bool write(String value);
}

class LocalGuildDraftStore implements GuildDraftStore {
  const LocalGuildDraftStore({
    this.preferences = const LocalPreferencesService(),
  });
  final PreferencesService preferences;
  static const key = 'quantlay.guild.drafts.v1';
  @override
  String? read() => preferences.read(key);
  @override
  bool write(String value) => preferences.write(key, value);
}

class GuildController extends ChangeNotifier {
  GuildController({GuildDraftStore? store})
    : store = store ?? LocalGuildDraftStore() {
    try {
      final raw = this.store.read();
      if (raw != null) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        if (json['version'] != 1) throw const FormatException();
        final loaded = <String, GuildDraft>{};
        for (final value in json['drafts'] as List) {
          final draft = GuildDraft.fromJson(value as Map<String, dynamic>);
          loaded[draft.objectId] = draft;
        }
        _drafts.addAll(loaded);
        _persisted.addAll(loaded);
        _saved.addAll(loaded.keys);
      }
    } catch (_) {
      _unreadableStore = true;
      storageMessage =
          'Some saved drafts could not be read. New edits stay '
          'in this visit until you save or copy them.';
    }
  }

  final GuildDraftStore store;
  GuildCategory category = GuildCategory.building;
  double overviewOffset = 0;
  String? storageMessage;
  final _drafts = <String, GuildDraft>{};
  final _saved = <String>{};
  final _persisted = <String, GuildDraft>{};
  final _researchTopics = <String, String>{};
  bool _unreadableStore = false;
  List<GuildDraft> get drafts => List.unmodifiable(_drafts.values);
  bool saved(String id) => _saved.contains(id);

  String researchTopicFor(GuildProject project) =>
      _researchTopics[project.id] ??
      _drafts[project.id]?.researchTopic ??
      'Validation';

  void selectResearchTopic(GuildProject project, String topic) {
    if (project.category != GuildCategory.research ||
        !guildResearchTopics.containsKey(topic)) {
      return;
    }
    _researchTopics[project.id] = topic;
    final draft = _drafts[project.id];
    if (draft != null) {
      edit(draft.copyWith(researchTopic: topic));
    } else {
      notifyListeners();
    }
  }

  GuildDraft draftFor(GuildProject project) =>
      _drafts[project.id] ??
      GuildDraft(
        objectId: project.id,
        objectVersion: project.version,
        category: project.category,
        sport: project.sport,
        researchTopic: project.category == GuildCategory.research
            ? researchTopicFor(project)
            : null,
        returnOffset: overviewOffset,
      );

  void edit(GuildDraft draft) {
    _drafts[draft.objectId] = draft;
    _saved.remove(draft.objectId);
    notifyListeners();
  }

  bool save(String id) {
    if (!_drafts.containsKey(id)) return false;
    if (_unreadableStore) {
      storageMessage =
          'Existing draft storage could not be read. Copy '
          'this draft to keep it; the stored data has been left intact.';
      notifyListeners();
      return false;
    }
    final toSave = {..._persisted, id: _drafts[id]!};
    try {
      final written = store.write(
        jsonEncode({
          'version': 1,
          'drafts': toSave.values.map((draft) => draft.toJson()).toList(),
        }),
      );
      if (written) {
        _persisted[id] = _drafts[id]!;
        _saved.add(id);
        storageMessage = null;
        notifyListeners();
        return true;
      }
    } catch (_) {
      // Storage can be blocked or full; never claim that a write succeeded.
    }
    storageMessage =
        'This browser could not save the draft. Your text is '
        'still here; copy it before leaving.';
    notifyListeners();
    return false;
  }

  String export(String id) {
    final draft = _drafts[id];
    if (draft == null) return '';
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'quantlay-guild-draft-v1',
      'status': 'local-draft-not-submitted',
      ...draft.toJson(),
    });
  }
}
