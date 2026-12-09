import 'dart:convert';

import '../../platform/preferences_service.dart';

import 'package:flutter/foundation.dart';

import '../explorer/explorer_repository.dart';
import '../markets/market_population.dart';
import 'research_build.dart';
import 'build_evaluation.dart';

typedef BuildReader = String? Function(String key);
typedef BuildWriter = bool Function(String key, String value);
typedef PopulationLoader = Future<MarketPopulation> Function(
  BuildSnapshot snapshot,
);

enum BuildOperation {
  rename,
  add,
  replace,
  remove,
  setRole,
  archive,
  addEvidence,
}

/// Both deterministic controls and a future model tool adapter use this exact
/// command boundary. Caller-supplied owner IDs never authorize an operation.
class BuildMutation {
  const BuildMutation({
    required this.buildId,
    required this.owner,
    required this.expectedRevision,
    required this.idempotencyKey,
    required this.operation,
    this.clause,
    this.clauseId,
    this.role,
    this.name,
    this.archived,
    this.evidence,
  });
  final String buildId, owner, idempotencyKey;
  final int expectedRevision;
  final BuildOperation operation;
  final BuildClause? clause;
  final String? clauseId, name;
  final BuildClauseRole? role;
  final bool? archived;
  final Map<String, dynamic>? evidence;
  String get signature => jsonEncode([
    buildId,
    owner,
    expectedRevision,
    operation.name,
    clause?.toJson(),
    clauseId,
    role?.name,
    name,
    archived,
    evidence,
  ]);
}

class BuildReceipt {
  const BuildReceipt(
    this.key,
    this.before,
    this.after,
    this.message, {
    this.changed = true,
  });
  final String key, message;
  final ResearchBuild? before;
  final ResearchBuild after;
  final bool changed;
}

class BuildConflict implements Exception {
  const BuildConflict(this.message);
  final String message;
  @override
  String toString() => message;
}

class ResearchBuildController extends ChangeNotifier {
  ResearchBuildController({
    ExplorerRepository? repository,
    PopulationLoader? loader,
    BuildReader? read,
    BuildWriter? write,
    PreferencesService? preferences,
  }) : repository = repository ?? ExplorerRepository(),
       read = read ?? (preferences ?? const LocalPreferencesService()).read,
       write = write ?? (preferences ?? const LocalPreferencesService()).write {
    final populations = MarketPopulationRepository(
      assets: this.repository.assets,
    );
    loadPopulation =
        loader ??
        (snapshot) async {
          final bundle = await this.repository.load(
            snapshot.gameId,
            expectedDigest: snapshot.digest,
          );
          if (bundle.snapshotKey != snapshot.key) {
            throw const FormatException('Saved forecast identity changed.');
          }
          return populations.load(bundle);
        };
  }
  final ExplorerRepository repository;
  final BuildReader read;
  final BuildWriter write;
  late final PopulationLoader loadPopulation;
  String owner = 'guest';
  String? activeId, persistenceError;
  bool open = false, disposed = false;
  double scrollOffset = 0;
  int _serial = 0, _epoch = 0;
  final Map<String, ResearchBuild> _builds = {};
  final Map<String, BuildEvaluation> results = {};
  final Map<String, int> evaluating = {};
  final Map<String, (String, BuildReceipt)> _receipts = {};
  List<ResearchBuild> get builds =>
      _builds.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  List<ResearchBuild> get visible => builds.where((b) => !b.archived).toList();
  ResearchBuild? get active => _builds[activeId];
  ResearchBuild? find(String id) => _builds[id];
  String get storageKey =>
      'quantlay.research-builds.v1.${Uri.encodeComponent(owner)}';
  String newId([String prefix = 'build']) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${++_serial}';

  void bindOwner(String next, {bool initial = false}) {
    if (!initial && next == owner) return;
    final guestDrafts = owner == 'guest' && next != 'guest'
        ? builds
        : <ResearchBuild>[];
    final guestActive = activeId;
    final wasOpen = open;
    ++_epoch;
    owner = next;
    _builds.clear();
    results.clear();
    evaluating.clear();
    _receipts.clear();
    activeId = null;
    open = false;
    scrollOffset = 0;
    persistenceError = null;
    try {
      final raw = read(storageKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['version'] != 1) {
          throw const FormatException('Unknown build version');
        }
        for (final value in j['builds'] as List) {
          final b = ResearchBuild.fromJson(Map<String, dynamic>.from(value));
          if (b.owner != owner || _builds.containsKey(b.id)) {
            throw const FormatException('Build owner mismatch');
          }
          _builds[b.id] = b;
        }
        activeId = _builds.containsKey(j['activeId']) ? j['activeId'] : null;
      }
    } catch (_) {
      persistenceError =
          'Saved builds could not be read. They have not been overwritten.';
    }
    // A sign-in during guest work preserves the return intent on this device.
    // Never copy private account drafts back to the guest or another account.
    if (guestDrafts.isNotEmpty && _builds.isEmpty && persistenceError == null) {
      for (final b in guestDrafts) {
        _builds[b.id] = ResearchBuild.fromJson({...b.toJson(), 'owner': owner});
      }
      activeId = guestActive;
      open = wasOpen;
      persist();
    }
    notifyListeners();
  }

  bool persist() {
    if (persistenceError?.contains('not been overwritten') == true) {
      return false;
    }
    bool ok;
    try {
      ok = write(
        storageKey,
        jsonEncode({
          'version': 1,
          'activeId': activeId,
          'builds': _builds.values.map((b) => b.toJson()).toList(),
        }),
      );
    } catch (_) {
      ok = false;
    }
    persistenceError = ok
        ? null
        : 'Not saved to this device. Keep this window open and retry.';
    return ok;
  }

  void retrySave() {
    persist();
    notifyListeners();
  }

  void show([String? id]) {
    if (id != null && _builds.containsKey(id)) activeId = id;
    open = true;
    notifyListeners();
  }

  void close() {
    if (open) {
      open = false;
      notifyListeners();
    }
  }

  void select(String id) {
    if (!_builds.containsKey(id)) return;
    activeId = id;
    scrollOffset = 0;
    persist();
    notifyListeners();
  }

  BuildReceipt create({
    String name = 'Untitled build',
    String? idempotencyKey,
  }) {
    final key = idempotencyKey ?? newId('create');
    final prior = _receipts[key];
    if (prior != null) {
      if (prior.$1 != 'create:$name') {
        throw const BuildConflict('Request ID already used.');
      }
      return prior.$2;
    }
    final now = DateTime.now().toUtc();
    final b = ResearchBuild(
      id: newId(),
      owner: owner,
      name: name.trim().isEmpty ? 'Untitled build' : name.trim(),
      revision: 1,
      createdAt: now,
      updatedAt: now,
    );
    _builds[b.id] = b;
    activeId = b.id;
    scrollOffset = 0;
    final receipt = BuildReceipt(key, null, b, 'Created ${b.name}.');
    _receipts[key] = ('create:$name', receipt);
    persist();
    notifyListeners();
    return receipt;
  }

  BuildReceipt duplicate(String id, int revision, {String? idempotencyKey}) {
    final key = idempotencyKey ?? newId('duplicate'),
        signature = 'duplicate:$id:$revision';
    final prior = _receipts[key];
    if (prior != null) {
      if (prior.$1 != signature) {
        throw const BuildConflict('Request ID already used.');
      }
      return prior.$2;
    }
    final old = _require(id, owner, revision);
    final now = DateTime.now().toUtc();
    final b = ResearchBuild(
      id: newId(),
      owner: owner,
      name: '${old.name} · copy',
      revision: 1,
      createdAt: now,
      updatedAt: now,
      clauses: old.clauses,
      evidence: old.evidence,
    );
    _builds[b.id] = b;
    activeId = b.id;
    final receipt = BuildReceipt(key, null, b, 'Created ${b.name}.');
    _receipts[key] = (signature, receipt);
    persist();
    notifyListeners();
    return receipt;
  }

  ResearchBuild _require(String id, String requestedOwner, int revision) {
    final b = _builds[id];
    if (requestedOwner != owner || b == null || b.owner != owner) {
      throw const BuildConflict('This build is not in the current workspace.');
    }
    if (revision != b.revision) {
      throw const BuildConflict(
        'This build changed. Review the current revision and try again.',
      );
    }
    return b;
  }

  BuildReceipt mutate(BuildMutation m) {
    if (m.owner != owner) {
      throw const BuildConflict('This build is not in the current workspace.');
    }
    final prior = _receipts[m.idempotencyKey];
    if (prior != null) {
      if (prior.$1 != m.signature) {
        throw const BuildConflict('Request ID already used.');
      }
      return prior.$2;
    }
    final old = _require(m.buildId, m.owner, m.expectedRevision);
    var rows = [...old.clauses];
    ResearchBuild next;
    String message = 'Updated ${old.name}.';
    switch (m.operation) {
      case BuildOperation.rename:
        final name = m.name?.trim() ?? '';
        if (name.isEmpty || name.length > 100) {
          throw const BuildConflict(
            'Use a build name between 1 and 100 characters.',
          );
        }
        next = old.copy(name: name);
      case BuildOperation.add:
        final c = m.clause;
        if (c == null || c.definition.gameId != c.snapshot.gameId) {
          throw const BuildConflict(
            'Choose an exact outcome and its saved forecast.',
          );
        }
        final existing = rows
            .where((r) => r.identity == c.identity)
            .firstOrNull;
        if (existing != null) {
          final sources = [...existing.sources];
          for (final s in c.sources) {
            if (!sources.any((v) => jsonEncode(v) == jsonEncode(s))) {
              sources.add(s);
            }
          }
          if (sources.length == existing.sources.length) {
            final receipt = BuildReceipt(
              m.idempotencyKey,
              old,
              old,
              'Already in ${old.name}.',
              changed: false,
            );
            _receipts[m.idempotencyKey] = (m.signature, receipt);
            return receipt;
          }
          rows = [
            for (final r in rows)
              if (r.id == existing.id) r.copy(sources: sources) else r,
          ];
          message = 'Source added. The same outcome is counted once.';
        } else {
          if (rows.any((r) => r.id == c.id)) {
            throw const BuildConflict('Outcome ID is already in use.');
          }
          rows.add(c);
          message = 'Added to ${old.name}.';
        }
        next = old.copy(clauses: rows);
      case BuildOperation.replace:
      case BuildOperation.remove:
      case BuildOperation.setRole:
        final target = rows.where((c) => c.id == m.clauseId).firstOrNull;
        if (target == null) {
          throw const BuildConflict(
            'That outcome has changed. Review the build.',
          );
        }
        if (m.operation == BuildOperation.remove) {
          rows.removeWhere((c) => c.id == target.id);
        } else if (m.operation == BuildOperation.setRole) {
          if (m.role == null) {
            throw const BuildConflict('Choose outcome or given condition.');
          }
          rows = [
            for (final c in rows)
              if (c.id == target.id) c.copy(role: m.role) else c,
          ];
        } else {
          final replacement = m.clause;
          if (replacement == null ||
              replacement.id != target.id ||
              replacement.snapshot.key != target.snapshot.key ||
              replacement.definition.gameId != target.snapshot.gameId) {
            throw const BuildConflict(
              'Replacement must keep the row and saved forecast.',
            );
          }
          if (rows.any(
            (c) => c.id != target.id && c.identity == replacement.identity,
          )) {
            throw const BuildConflict(
              'That exact outcome is already in this build.',
            );
          }
          rows = [
            for (final c in rows)
              if (c.id == target.id) replacement else c,
          ];
        }
        next = old.copy(clauses: rows);
      case BuildOperation.archive:
        next = old.copy(archived: m.archived ?? true);
        message = next.archived
            ? 'Archived ${next.name}.'
            : 'Restored ${next.name}.';
      case BuildOperation.addEvidence:
        final evidence = m.evidence;
        if (evidence == null ||
            evidence['source'] == null ||
            evidence['label'] == null) {
          throw const BuildConflict('Evidence needs a label and source.');
        }
        next = old.copy(
          evidence: [
            ...old.evidence,
            Map<String, dynamic>.unmodifiable(evidence),
          ],
        );
    }
    _builds[next.id] = next;
    evaluating.remove(next.id);
    final receipt = BuildReceipt(m.idempotencyKey, old, next, message);
    _receipts[m.idempotencyKey] = (m.signature, receipt);
    persist();
    notifyListeners();
    return receipt;
  }

  bool undo(BuildReceipt receipt) {
    final current = _builds[receipt.after.id];
    if (!receipt.changed ||
        current?.owner != owner ||
        current?.revision != receipt.after.revision) {
      return false;
    }
    if (receipt.before == null) {
      _builds.remove(current!.id);
      results.remove(current.id);
      if (activeId == current.id) activeId = visible.firstOrNull?.id;
    } else {
      final b = receipt.before!;
      // Reverting content is itself a new revision; evaluation receipts stay
      // immutable and late replies cannot revive the undone result.
      _builds[b.id] = ResearchBuild.fromJson({
        ...b.toJson(),
        'revision': current!.revision + 1,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
    }
    evaluating.remove(receipt.after.id);
    persist();
    notifyListeners();
    return true;
  }

  Future<BuildEvaluation?> evaluate(String id, int revision) async {
    final b = _require(id, owner, revision), epoch = _epoch;
    evaluating[id] = revision;
    notifyListeners();
    final loaded = <String, MarketPopulation>{};
    for (final s in {
      for (final c in b.clauses) c.snapshot.key: c.snapshot,
    }.values) {
      try {
        loaded[s.key] = await loadPopulation(s);
      } catch (_) {
        /* exact version unavailable */
      }
    }
    final evaluation = BuildEvaluation.evaluate(b, loaded);
    if (disposed ||
        epoch != _epoch ||
        _builds[id]?.revision != revision ||
        evaluating[id] != revision) {
      return null;
    }
    results[id] = evaluation;
    _builds[id] = b.copy(evaluation: evaluation.summary(), edited: false);
    evaluating.remove(id);
    persist();
    notifyListeners();
    return evaluation;
  }

  BuildComparison? compare(String first, String second) {
    final a = results[first], b = results[second];
    if (first == second ||
        a == null ||
        b == null ||
        _builds[first]?.revision != a.revision ||
        _builds[second]?.revision != b.revision) {
      return null;
    }
    return BuildComparison(a, b);
  }

  @override
  void dispose() {
    disposed = true;
    ++_epoch;
    super.dispose();
  }
}
