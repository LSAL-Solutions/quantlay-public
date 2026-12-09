import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';

/// A clause is pinned to the admitted forecast it came from. Row ordinals from
/// different forecasts are never treated as a common joint world identifier.
class BuildSnapshot {
  const BuildSnapshot(
    this.gameId,
    this.digest,
    this.key,
    this.title,
    this.savedAt,
  );
  factory BuildSnapshot.fromBundle(ExplorerBundle b) => BuildSnapshot(
    b.member.gameId,
    b.member.digest,
    b.snapshotKey,
    b.title,
    b.issueAt,
  );
  factory BuildSnapshot.fromJson(Map<String, dynamic> j) => BuildSnapshot(
    j['gameId'],
    j['digest'],
    j['key'],
    j['title'],
    DateTime.parse(j['savedAt']),
  );
  final String gameId, digest, key, title;
  final DateTime savedAt;
  Map<String, dynamic> toJson() => {
    'gameId': gameId,
    'digest': digest,
    'key': key,
    'title': title,
    'savedAt': savedAt.toIso8601String(),
  };
}

enum BuildClauseRole { outcome, given }

Map<String, dynamic> definitionJson(MarketDefinition d) => {
  'gameId': d.gameId,
  'family': d.family.name,
  'period': d.period.name,
  'entity': d.entity,
  'subject': d.subject,
  'species': d.species,
  'comparator': d.comparator.name,
  'line': d.line,
  'settlement': d.settlement.name,
  'participation': d.participation,
  'rules': d.rules,
};

class BuildClause {
  BuildClause({
    required this.id,
    required this.snapshot,
    required this.definition,
    this.role = BuildClauseRole.outcome,
    List<Map<String, dynamic>> sources = const [],
  }) : sources = List.unmodifiable(
         sources.map((s) => Map<String, dynamic>.unmodifiable(s)),
       );
  factory BuildClause.fromMarket(
    String id,
    BuildSnapshot snapshot,
    MarketClause c, {
    BuildClauseRole role = BuildClauseRole.outcome,
  }) => BuildClause(
    id: id,
    snapshot: snapshot,
    definition: c.definition,
    role: role,
    sources: [
      if (c.offer != null)
        {
          'offerId': c.offer!.id,
          'source': c.offer!.source,
          if (c.quote != null) ...{
            'quoteId': c.quote!.id,
            'american': c.quote!.american,
            'quotedAt': c.quote!.quotedAt.toIso8601String(),
            'status': c.quote!.status.name,
          },
        },
    ],
  );
  factory BuildClause.fromJson(Map<String, dynamic> j) => BuildClause(
    id: j['id'],
    snapshot: BuildSnapshot.fromJson(Map<String, dynamic>.from(j['snapshot'])),
    definition: MarketDefinition.fromJson(
      Map<String, dynamic>.from(j['definition']),
    ),
    role: BuildClauseRole.values.byName(j['role']),
    sources: (j['sources'] as List? ?? [])
        .map((s) => Map<String, dynamic>.from(s))
        .toList(),
  );
  final String id;
  final BuildSnapshot snapshot;
  final MarketDefinition definition;
  final BuildClauseRole role;
  final List<Map<String, dynamic>> sources;
  String get identity => '${snapshot.key}|${definition.identity}';
  MarketClause get market => MarketClause(id: id, definition: definition);
  BuildClause copy({
    BuildClauseRole? role,
    MarketDefinition? definition,
    List<Map<String, dynamic>>? sources,
  }) => BuildClause(
    id: id,
    snapshot: snapshot,
    definition: definition ?? this.definition,
    role: role ?? this.role,
    sources: sources ?? this.sources,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'snapshot': snapshot.toJson(),
    'definition': definitionJson(definition),
    'role': role.name,
    'sources': sources,
  };
}

class ResearchBuild {
  ResearchBuild({
    required this.id,
    required this.owner,
    required this.name,
    required this.revision,
    required this.createdAt,
    required this.updatedAt,
    List<BuildClause> clauses = const [],
    this.archived = false,
    List<Map<String, dynamic>> evidence = const [],
    this.savedEvaluation,
  }) : clauses = List.unmodifiable(clauses),
       evidence = List.unmodifiable(evidence);
  factory ResearchBuild.fromJson(Map<String, dynamic> j) => ResearchBuild(
    id: j['id'],
    owner: j['owner'],
    name: j['name'],
    revision: j['revision'],
    createdAt: DateTime.parse(j['createdAt']),
    updatedAt: DateTime.parse(j['updatedAt']),
    clauses: (j['clauses'] as List)
        .map((c) => BuildClause.fromJson(Map<String, dynamic>.from(c)))
        .toList(),
    archived: j['archived'] == true,
    evidence: (j['evidence'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList(),
    savedEvaluation: j['evaluation'] == null
        ? null
        : Map<String, dynamic>.from(j['evaluation']),
  );
  final String id, owner, name;
  final int revision;
  final DateTime createdAt, updatedAt;
  final List<BuildClause> clauses;
  final List<Map<String, dynamic>> evidence;
  final bool archived;
  final Map<String, dynamic>? savedEvaluation;
  List<BuildClause> get outcomes =>
      clauses.where((c) => c.role == BuildClauseRole.outcome).toList();
  List<BuildClause> get given =>
      clauses.where((c) => c.role == BuildClauseRole.given).toList();
  bool get changed =>
      savedEvaluation != null && savedEvaluation!['revision'] != revision;
  ResearchBuild copy({
    String? name,
    List<BuildClause>? clauses,
    bool? archived,
    List<Map<String, dynamic>>? evidence,
    Map<String, dynamic>? evaluation,
    bool edited = true,
  }) => ResearchBuild(
    id: id,
    owner: owner,
    name: name ?? this.name,
    revision: revision + (edited ? 1 : 0),
    createdAt: createdAt,
    updatedAt: edited ? DateTime.now().toUtc() : updatedAt,
    clauses: clauses ?? this.clauses,
    archived: archived ?? this.archived,
    evidence: evidence ?? this.evidence,
    savedEvaluation: evaluation ?? savedEvaluation,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'owner': owner,
    'name': name,
    'revision': revision,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'clauses': clauses.map((c) => c.toJson()).toList(),
    'archived': archived,
    'evidence': evidence,
    'evaluation': savedEvaluation,
  };
}
