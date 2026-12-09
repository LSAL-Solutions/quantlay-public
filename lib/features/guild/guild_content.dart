/// Editorial content supplied by the 18 September Guild handoff. These are
/// public project summaries, not deployment receipts or released artifacts.
enum GuildCategory {
  building('Building'),
  research('Research'),
  sports('New sports');

  const GuildCategory(this.label);
  final String label;
}

class GuildProject {
  const GuildProject({
    required this.id,
    required this.category,
    required this.title,
    required this.shortTitle,
    required this.stage,
    required this.deck,
    required this.question,
    required this.standing,
    required this.next,
    required this.help,
    required this.evidence,
    this.sport,
  });
  final String id, title, shortTitle, stage, deck, question, standing, next;
  final String help, evidence;
  final GuildCategory category;
  final String? sport;
  String get version => '2026-09-18';
  String get sourceLabel => 'Project brief · 18 Sep 2026';

  /// The brief's date alone, as its status chip stands beside it.
  String get dateLabel => sourceLabel.split(' · ').last;

  /// The day and month alone, for a phone's row: "18 Sep".
  String get shortDateLabel =>
      dateLabel.split(' ').take(2).join(' ');
}

const guildProjects = <GuildProject>[
  GuildProject(
    id: 'live-world',
    category: GuildCategory.building,
    title: 'Bring the live game\ninto the world.',
    shortTitle: 'The live game',
    stage: 'In development',
    deck:
        'A saved pregame world is a starting point. The next question: '
        'how should it change as the game unfolds?',
    question:
        'How can a saved pregame world carry forward what is observed '
        'on the field, while keeping the original forecast available to inspect?',
    standing:
        'The current explorer reads saved simulations. Live observation '
        'and fresh futures are development work; a live score feed is not a '
        'live model.',
    next:
        'Define the observation contract, then replay a game with a dated '
        'record of what was known at each checkpoint.',
    help:
        'Help identify the observations that matter, challenge the update '
        'rules, or design a useful replay test.',
    evidence:
        'This is the public direction from the 18 September brief. '
        'A served live-model receipt and public replay study are not attached. '
        'They will be needed before claiming this capability is available.',
    sport: 'Football',
  ),
  GuildProject(
    id: 'native-operator',
    category: GuildCategory.building,
    title: 'The native operator.',
    shortTitle: 'The native operator',
    stage: 'Status to verify',
    deck: 'A reliable way for a question to reach the right operation.',
    question:
        'What should a tool be allowed to ask of a saved world, '
        'and how can its answer carry enough context to be checked?',
    standing:
        'The handoff describes a typed operator and integration work. '
        'Its service availability has not been verified for this page.',
    next:
        'Publish a dated capability contract and a reproducible example '
        'before listing operations as available.',
    help:
        'Review tool contracts, error behavior, and the information that '
        'should travel with a result.',
    evidence:
        'Operation counts and game counts in earlier drafts are '
        'time-bound claims. They are not presented here as current facts. '
        'This public summary does not provide implementation access.',
  ),
  GuildProject(
    id: 'scenario-worlds',
    category: GuildCategory.building,
    title: 'A question becomes\na world to explore.',
    shortTitle: 'Scenario worlds',
    stage: 'Interface preview',
    deck: 'Keep a question, its assumptions, and the games behind the answer together.',
    question:
        'How can someone move from a conversation to a conditioned '
        'view without losing track of which world the answer describes?',
    standing:
        'The What-if preview can explore existing saved games and '
        'prepare a data or input proposal. New simulation runs are not connected.',
    next:
        'Connect a run receipt that distinguishes a new simulation from '
        'filtering the games in an existing forecast.',
    help:
        'Test question wording, bring difficult comparisons, or review '
        'how a data proposal explains its context.',
    evidence:
        'The current interface keeps forecast identity and full '
        'retained counts with its results. A prepared input proposal is '
        'not evidence of a completed simulation.',
    sport: 'Football',
  ),
  GuildProject(
    id: 'evidence-analyst',
    category: GuildCategory.building,
    title: 'An analyst grounded\nin evidence.',
    shortTitle: 'An analyst grounded in evidence',
    stage: 'Saved evidence preview',
    deck: 'An explanation should make the underlying observation easier to inspect.',
    question:
        'Can a readable analyst brief preserve the distinction '
        'between observed usage, forecast outcomes, and interpretation?',
    standing:
        'The game brief reads saved attack and outcome evidence. '
        'Its existing commentary styles share the same underlying observations.',
    next:
        'Extend the evidence coverage and review explanations for claims '
        'that the available observations cannot support.',
    help:
        'Bring sport knowledge, review a paragraph against its source, '
        'or help make the limits of a comparison clearer.',
    evidence:
        'Historical usage does not establish a causal matchup effect. '
        'Unconnected injury, pressure, personnel, or coverage comparisons '
        'must remain unavailable. Source detail belongs with each brief.',
    sport: 'Football',
  ),
  GuildProject(
    id: 'closer-look',
    category: GuildCategory.research,
    title: 'What survives\na closer look?',
    shortTitle: 'What survives a closer look?',
    stage: 'Research question',
    deck:
        'Keep the questions that challenge the work. A failed claim '
        'can be as useful as a promising result.',
    question:
        'Which claims survive a comparison that keeps source, timing, '
        'assumptions, and unfavourable findings visible?',
    standing:
        'This is a research agenda. No validation result, performance '
        'number, or released source artifact is asserted by this brief.',
    next:
        'Choose a falsifiable claim, define a comparison, and publish '
        'the evidence needed to reproduce the conclusion.',
    help:
        'Propose a test, review an assumption, or identify a result that '
        'would change your mind.',
    evidence:
        'Public documents need actual versions and links. Planned '
        'source releases remain planned; restricted previews require '
        'their own access decision. Joining does not unlock private code '
        'or grant permission to redistribute licensed data.',
  ),
  GuildProject(
    id: 'basketball',
    category: GuildCategory.sports,
    title: 'A different court.\nA new set of questions.',
    shortTitle: 'Basketball',
    stage: 'Domain ontology',
    deck:
        'Start with the relationships that make basketball its own game, '
        'before trying to build its world.',
    question:
        'Which basketball entities, events, and relationships must '
        'be represented before a useful world can be built?',
    standing:
        'The supplied brief places basketball at domain ontology. '
        'This is a stated research stage, not a working forecast or a launch date.',
    next:
        'Review a shared vocabulary of possessions, players, space, '
        'and events against concrete game examples.',
    help:
        'Bring basketball expertise, an edge case in the event model, '
        'or a description of data you have permission to use.',
    evidence:
        'Stage supplied in the 18 September handoff. A public '
        'ontology artifact and validation study have not been attached. '
        'Data access and usage rights need separate review.',
    sport: 'Basketball',
  ),
  GuildProject(
    id: 'soccer',
    category: GuildCategory.sports,
    title: 'What would a soccer\nworld need?',
    shortTitle: 'Soccer',
    stage: 'Proposed',
    deck:
        'A sport-specific question comes before a model or a release promise.',
    question:
        'What would a useful soccer world need to explain, '
        'and which observations could support that question?',
    standing:
        'Soccer is a proposed foundry in the supplied brief. '
        'There is no served soccer forecast in this app.',
    next:
        'Choose an initial research question and document the data '
        'and domain expertise it would need.',
    help:
        'Propose a useful question or offer football domain knowledge '
        'and an appropriately licensed data source.',
    evidence:
        'Proposed stage from the 18 September brief. No launch '
        'commitment, validation result, or public dataset is implied.',
    sport: 'Soccer',
  ),
  GuildProject(
    id: 'baseball',
    category: GuildCategory.sports,
    title: 'Start with what\ncan be observed.',
    shortTitle: 'Baseball',
    stage: 'Data survey',
    deck: 'A careful inventory of sources, coverage, and the questions they can answer.',
    question:
        'Which baseball observations are available, with what '
        'coverage, timing, and rights?',
    standing:
        'The brief places baseball at a data survey. It does not '
        'establish a finished source catalog or a working simulation.',
    next:
        'Record candidate sources with their provenance, gaps, '
        'and permitted uses before choosing a modelling claim.',
    help:
        'Identify a source, inspect its coverage, or explain a '
        'baseball-specific limitation that an inventory might miss.',
    evidence:
        'Data survey stage supplied in the 18 September handoff. '
        'A source being described publicly does not make its contents '
        'public or permit redistribution.',
    sport: 'Baseball',
  ),
];

GuildProject? guildProject(String id) {
  for (final project in guildProjects) {
    if (project.id == id) return project;
  }
  return null;
}

const guildResearchTopics = <String, String>{
  'Mechanics':
      'What belongs in the world, and which observations constrain it?',
  'Geometry': 'Which relationships are preserved by the representation?',
  'Dynamics': 'What changes over time, and how would that change be tested?',
  'Coupling':
      'Which interactions are supported by evidence rather than assumed?',
  'Validation':
      'What comparison could disprove the claim? Keep failures visible.',
  'Source':
      'What can be inspected, reproduced, or released under its actual terms?',
};

class GuildUpdate {
  const GuildUpdate(this.id, this.title, this.body, this.projectId);
  final String id, title, body;
  final String? projectId;
  String get date => '18 Sep 2026';
}

/// Dated interface notes, not a synthetic member-activity or service feed.
const guildUpdates = [
  GuildUpdate(
    'questions',
    'Questions keep their saved world.',
    'The What-if interface keeps a question beside its saved forecast and '
        'can prepare a data proposal. Running a new world still awaits the harness.',
    'scenario-worlds',
  ),
  GuildUpdate(
    'evidence',
    'Evidence stays beside the claim.',
    'The game brief brings attack observations, result counts, and source '
        'context into one reading surface. Different voices retain the same evidence.',
    'evidence-analyst',
  ),
  GuildUpdate(
    'front-door',
    'A public front door for the work.',
    'Project briefs, research questions, and funding goals can be read '
        'without an account. Contribution drafts stay on the device; '
        'membership and payments are not open yet.',
    null,
  ),
];

class GuildFundingGoal {
  const GuildFundingGoal(this.id, this.title, this.description, this.next);
  final String id, title, description, next;
}

const guildFundingGoals = [
  GuildFundingGoal(
    'tracking',
    'Better tracking data.',
    'More context about players and space, with coverage and permitted '
        'uses that can be explained.',
    'Review sources, licensing, and a specific research use before setting a target.',
  ),
  GuildFundingGoal(
    'history',
    'Deeper market history.',
    'Dated prices and market definitions for comparisons that keep '
        'what was knowable at the time intact.',
    'Verify historical coverage, timestamp quality, and redistribution terms.',
  ),
  GuildFundingGoal(
    'compute',
    'Room to keep worlds available.',
    'Compute and storage for reproducible work, retained results, and '
        'the ability to revisit a question.',
    'Publish a costed workload and reporting plan before opening contributions.',
  ),
];
