import 'dart:convert';

import 'user_dataset.dart';

import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';

enum ViewMeasure { win, margin, total, teamPoints }

enum ViewSide { team, opponent }

enum ViewChart { none, histogram, profile, table }

enum ViewTurnKind { text, team, matchup, draft, result, comparison }

/// Named input slots describe the reader's draft, never admitted model changes.
enum WhatIfInputSlot {
  roster('Roster', 'Who is on the field'),
  usage('Usage', 'Snap and target shares'),
  availability('Availability', 'Who is in, who is out'),
  conditions('Conditions', 'Weather, surface and roof'),
  opponent('Opponent behaviour', 'How the other team plays'),
  claims('Applied claims', 'None yet · added from chat');

  const WhatIfInputSlot(this.label, this.description);
  final String label, description;
  String get prefix => '$label: ';
}

enum WhatIfPreset {
  starterOut(
    'Starter out',
    WhatIfInputSlot.availability,
    'A starter is unavailable. Specify the player and replacement before a run.',
  ),
  heavyWind(
    'Heavy wind',
    WhatIfInputSlot.conditions,
    'Heavy wind. Specify the sustained wind and gusts before a run.',
  ),
  passFirst(
    'Pass-first script',
    WhatIfInputSlot.opponent,
    'A pass-first opponent. Specify the proposed pass and rush shares before a run.',
  ),
  backupQuarterback(
    'Backup quarterback',
    WhatIfInputSlot.roster,
    'The backup quarterback starts. Specify the player and workload before a run.',
  );

  const WhatIfPreset(this.label, this.slot, this.note);
  final String label, note;
  final WhatIfInputSlot slot;
}

/// A saved result always resolves this exact publication, never "latest".
class ViewSnapshot {
  const ViewSnapshot({
    required this.gameId,
    required this.digest,
    required this.worldRef,
    required this.populationRef,
    required this.generation,
    required this.week,
    required this.season,
    required this.homeCode,
    required this.awayCode,
    required this.title,
    required this.issuedAt,
  });
  factory ViewSnapshot.fromMember(ExplorerMember m) => ViewSnapshot(
    gameId: m.gameId,
    digest: m.digest,
    worldRef: m.worldRef,
    populationRef: m.populationRef,
    generation: m.generation,
    week: m.week,
    season: m.season,
    homeCode: m.homeCode,
    awayCode: m.awayCode,
    title: m.title,
    issuedAt: m.issueAt,
  );
  factory ViewSnapshot.fromJson(Map<String, dynamic> j) => ViewSnapshot(
    gameId: j['gameId'] as String,
    digest: j['digest'] as String,
    worldRef: j['worldRef'] as String,
    populationRef: j['populationRef'] as String,
    generation: j['generation'] as String,
    week: j['week'] as int,
    season: j['season'] as int,
    homeCode: j['homeCode'] as String,
    awayCode: j['awayCode'] as String,
    title: j['title'] as String,
    issuedAt: DateTime.parse(j['issuedAt'] as String),
  );
  final String gameId, digest, worldRef, populationRef, generation;
  final String homeCode, awayCode, title;
  final int week, season;
  final DateTime issuedAt;
  bool matches(ExplorerBundle b) =>
      gameId == b.member.gameId &&
      digest == b.member.digest &&
      worldRef == b.member.worldRef &&
      populationRef == b.member.populationRef &&
      generation == b.member.generation &&
      homeCode == b.homeCode &&
      awayCode == b.awayCode &&
      week == b.week &&
      season == b.season;
  Map<String, dynamic> toJson() => {
    'gameId': gameId,
    'digest': digest,
    'worldRef': worldRef,
    'populationRef': populationRef,
    'generation': generation,
    'week': week,
    'season': season,
    'homeCode': homeCode,
    'awayCode': awayCode,
    'title': title,
    'issuedAt': issuedAt.toUtc().toIso8601String(),
  };
}

/// Team-relative predicates can travel to another matchup without accidentally
/// switching from the focal team to whichever team happens to be at home.
class ViewCondition {
  const ViewCondition({
    required this.id,
    required this.measure,
    this.side = ViewSide.team,
    this.period = MarketPeriod.fullGame,
    this.comparator = MarketComparator.over,
    this.line,
  });
  factory ViewCondition.fromJson(Map<String, dynamic> j) {
    final value = ViewCondition(
      id: j['id'] as String,
      measure: ViewMeasure.values.byName(j['measure'] as String),
      side: ViewSide.values.byName(j['side'] as String),
      period: MarketPeriod.values.byName(j['period'] as String),
      comparator: MarketComparator.values.byName(j['comparator'] as String),
      line: (j['line'] as num?)?.toDouble(),
    );
    if (value.id.isEmpty ||
        (value.measure != ViewMeasure.win &&
            (value.line == null ||
                !value.line!.isFinite ||
                value.comparator == MarketComparator.wins))) {
      throw const FormatException('Incomplete saved condition.');
    }
    return value;
  }
  final String id;
  final ViewMeasure measure;
  final ViewSide side;
  final MarketPeriod period;
  final MarketComparator comparator;
  final double? line;
  MarketDefinition definition(ViewMatchup matchup, String team) {
    final snapshot = matchup.snapshot;
    final subject = side == ViewSide.team ? team : matchup.opponent;
    return MarketDefinition(
      gameId: snapshot?.gameId ?? 'hypothetical',
      family: switch (measure) {
        ViewMeasure.win => MarketFamily.winner,
        ViewMeasure.margin => MarketFamily.spread,
        ViewMeasure.total => MarketFamily.total,
        ViewMeasure.teamPoints => MarketFamily.teamTotal,
      },
      period: period,
      entity: measure == ViewMeasure.total
          ? 'G'
          : subject == snapshot?.homeCode
          ? 'H'
          : 'A',
      subject: measure == ViewMeasure.total ? 'Game' : subject,
      species: switch (measure) {
        ViewMeasure.win => 'MONEYLINE',
        ViewMeasure.margin => 'SPREAD',
        ViewMeasure.total => 'TOTAL',
        ViewMeasure.teamPoints => 'TEAM_TOTAL',
      },
      comparator: measure == ViewMeasure.win
          ? MarketComparator.wins
          : comparator,
      line: measure == ViewMeasure.win ? null : line,
    );
  }

  String label(ViewMatchup matchup, String team) =>
      definition(matchup, team).label;
  Map<String, dynamic> toJson() => {
    'id': id,
    'measure': measure.name,
    'side': side.name,
    'period': period.name,
    'comparator': comparator.name,
    'line': line,
  };
}

class ViewMatchup {
  ViewMatchup({
    required this.id,
    required this.opponent,
    required this.week,
    required this.season,
    this.snapshot,
    List<ViewCondition> conditions = const [],
    List<String> assumptions = const [],
    this.chart = ViewChart.none,
  }) : conditions = List.unmodifiable(conditions),
       assumptions = List.unmodifiable(assumptions);
  factory ViewMatchup.fromJson(Map<String, dynamic> j) => ViewMatchup(
    id: j['id'] as String,
    opponent: j['opponent'] as String,
    week: j['week'] as int,
    season: j['season'] as int,
    snapshot: j['snapshot'] == null
        ? null
        : ViewSnapshot.fromJson(j['snapshot'] as Map<String, dynamic>),
    conditions: (j['conditions'] as List)
        .map((c) => ViewCondition.fromJson(c as Map<String, dynamic>))
        .toList(),
    assumptions: List<String>.from(j['assumptions'] as List),
    chart: ViewChart.values.byName(j['chart'] as String),
  );
  final String id, opponent;
  final int week, season;
  final ViewSnapshot? snapshot;
  final List<ViewCondition> conditions;

  /// Input changes are saved separately. They are never converted to filters
  /// or silently removed from an executed view.
  final List<String> assumptions;
  final ViewChart chart;
  bool get hypothetical => snapshot == null;
  String label(String team) =>
      '${snapshot?.title ?? '$team vs $opponent'} · W$week · $season';
  String conditionsLabel(String team) => conditions.isEmpty
      ? 'All saved games'
      : conditions.map((c) => c.label(this, team)).join(' and ');
  ViewMatchup copy({
    List<ViewCondition>? conditions,
    List<String>? assumptions,
    ViewChart? chart,
  }) => ViewMatchup(
    id: id,
    opponent: opponent,
    week: week,
    season: season,
    snapshot: snapshot,
    conditions: conditions ?? this.conditions,
    assumptions: assumptions ?? this.assumptions,
    chart: chart ?? this.chart,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'opponent': opponent,
    'week': week,
    'season': season,
    'snapshot': snapshot?.toJson(),
    'conditions': conditions.map((c) => c.toJson()).toList(),
    'assumptions': assumptions,
    'chart': chart.name,
  };
}

class ConditionedView {
  ConditionedView({
    required this.id,
    this.name = 'Untitled view',
    this.team,
    List<ViewMatchup> matchups = const [],
    this.activeId,
    this.followTeam = false,
  }) : matchups = List.unmodifiable(matchups);
  factory ConditionedView.fromJson(Map<String, dynamic> j) {
    final value = ConditionedView(
      id: j['id'] as String,
      name: j['name'] as String,
      team: j['team'] as String?,
      matchups: (j['matchups'] as List)
          .map((m) => ViewMatchup.fromJson(m as Map<String, dynamic>))
          .toList(),
      activeId: j['activeId'] as String?,
      followTeam: j['followTeam'] == true,
    );
    if (value.id.isEmpty ||
        value.matchups.map((m) => m.id).toSet().length !=
            value.matchups.length ||
        (value.activeId != null && value.active == null) ||
        value.matchups.any(
          (m) =>
              m.opponent == value.team ||
              m.week < 1 ||
              m.week > 22 ||
              m.season < 1900,
        )) {
      throw const FormatException('Saved view context is incomplete.');
    }
    return value;
  }
  final String id, name;
  final String? team, activeId;
  final List<ViewMatchup> matchups;
  final bool followTeam;
  ViewMatchup? get active =>
      matchups.where((m) => m.id == activeId).firstOrNull;
  ConditionedView copy({
    String? name,
    String? team,
    List<ViewMatchup>? matchups,
    String? activeId,
    bool? followTeam,
  }) => ConditionedView(
    id: id,
    name: name ?? this.name,
    team: team ?? this.team,
    matchups: matchups ?? this.matchups,
    activeId: activeId ?? this.activeId,
    followTeam: followTeam ?? this.followTeam,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'team': team,
    'matchups': matchups.map((m) => m.toJson()).toList(),
    'activeId': activeId,
    'followTeam': followTeam,
  };
}

class ViewResultRef {
  ViewResultRef({
    required this.id,
    required this.name,
    required this.team,
    required this.matchup,
    required this.createdAt,
    this.pinned = false,
    this.selectedPath,
    this.pinnedPath,
    this.checkpoint,
    this.chart = ViewChart.none,
  }) {
    final snapshot = matchup.snapshot;
    if (snapshot == null ||
        matchup.assumptions.isNotEmpty ||
        !{snapshot.homeCode, snapshot.awayCode}.contains(team) ||
        !{snapshot.homeCode, snapshot.awayCode}.contains(matchup.opponent) ||
        team == matchup.opponent ||
        matchup.week != snapshot.week ||
        matchup.season != snapshot.season) {
      throw const FormatException(
        'Saved-path results require an unchanged published forecast.',
      );
    }
  }
  factory ViewResultRef.fromJson(Map<String, dynamic> j) => ViewResultRef(
    id: j['id'] as String,
    name: j['name'] as String,
    team: j['team'] as String,
    matchup: ViewMatchup.fromJson(j['matchup'] as Map<String, dynamic>),
    createdAt: DateTime.parse(j['createdAt'] as String),
    pinned: j['pinned'] == true,
    selectedPath: j['selectedPath'] as int?,
    pinnedPath: j['pinnedPath'] as int?,
    checkpoint: j['checkpoint'] as int?,
    chart: ViewChart.values.byName(j['chart'] as String),
  );
  final String id, name, team;
  final ViewMatchup matchup;
  final DateTime createdAt;
  final bool pinned;
  final int? selectedPath, pinnedPath, checkpoint;
  final ViewChart chart;
  String get queryIdentity => jsonEncode([team, matchup.toJson()]);
  ViewResultRef withPresentation({
    bool? pinned,
    ViewChart? chart,
    int? selectedPath,
    int? pinnedPath,
    int? checkpoint,
    bool pathState = false,
  }) => ViewResultRef(
    id: id,
    name: name,
    team: team,
    matchup: matchup,
    createdAt: createdAt,
    pinned: pinned ?? this.pinned,
    chart: chart ?? this.chart,
    selectedPath: pathState ? selectedPath : this.selectedPath,
    pinnedPath: pathState ? pinnedPath : this.pinnedPath,
    checkpoint: pathState ? checkpoint : this.checkpoint,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'team': team,
    'matchup': matchup.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'pinned': pinned,
    'selectedPath': selectedPath,
    'pinnedPath': pinnedPath,
    'checkpoint': checkpoint,
    'chart': chart.name,
  };
}

class ViewTurn {
  const ViewTurn({
    required this.id,
    required this.text,
    this.user = false,
    this.kind = ViewTurnKind.text,
    this.matchup,
    this.resultIds = const [],
  });
  factory ViewTurn.fromJson(Map<String, dynamic> j) => ViewTurn(
    id: j['id'] as String,
    text: j['text'] as String,
    user: j['user'] == true,
    kind: ViewTurnKind.values.byName(j['kind'] as String),
    matchup: j['matchup'] == null
        ? null
        : ViewMatchup.fromJson(j['matchup'] as Map<String, dynamic>),
    resultIds: List<String>.from(j['resultIds'] as List),
  );
  final String id, text;
  final bool user;
  final ViewTurnKind kind;
  final ViewMatchup? matchup;
  final List<String> resultIds;
  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'user': user,
    'kind': kind.name,
    'matchup': matchup?.toJson(),
    'resultIds': resultIds,
  };
}

class SavedConditionedView {
  SavedConditionedView({
    required this.view,
    required this.updatedAt,
    required List<ViewTurn> turns,
    required List<ViewResultRef> results,
    List<DataProposal> datasets = const [],
  }) : turns = List.unmodifiable(turns),
       results = List.unmodifiable(results),
       datasets = List.unmodifiable(datasets);
  factory SavedConditionedView.fromJson(Map<String, dynamic> j) {
    final value = SavedConditionedView(
      view: ConditionedView.fromJson(j['view'] as Map<String, dynamic>),
      updatedAt: DateTime.parse(j['updatedAt'] as String),
      turns: (j['turns'] as List)
          .map((t) => ViewTurn.fromJson(t as Map<String, dynamic>))
          .toList(),
      results: (j['results'] as List)
          .map((r) => ViewResultRef.fromJson(r as Map<String, dynamic>))
          .toList(),
      datasets: (j['datasets'] as List? ?? [])
          .map((d) => DataProposal.fromJson(d as Map<String, dynamic>))
          .toList(),
    );
    final ids = value.results.map((r) => r.id).toSet();
    if (ids.length != value.results.length ||
        value.turns.any((t) => t.resultIds.any((id) => !ids.contains(id)))) {
      throw const FormatException(
        'Saved conversation has missing result references.',
      );
    }
    return value;
  }
  final ConditionedView view;
  final DateTime updatedAt;
  final List<ViewTurn> turns;
  final List<ViewResultRef> results;
  final List<DataProposal> datasets;
  Map<String, dynamic> toJson() => {
    'view': view.toJson(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'turns': turns.map((t) => t.toJson()).toList(),
    'results': results.map((r) => r.toJson()).toList(),
    'datasets': datasets.map((d) => d.toJson()).toList(),
  };
}
