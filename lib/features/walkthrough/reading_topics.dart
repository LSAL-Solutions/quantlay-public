/// Language describes the rendered evidence and the actions currently shipped.
/// A card's help uses the same target and words on every page that embeds it.
class ReadingTopic {
  const ReadingTopic(this.id, this.title, this.meaning, this.action);
  final String id, title, meaning, action;
}

abstract final class ReadingTopics {
  static const sky = ReadingTopic(
    'reading.sky',
    'The sky is a weather timeline.',
    'Read left to right from kickoff through the forecast window. Tint shows light and conditions; the seam and stage icons follow the same stages. The words say whether the weather holds across the game, and when it changes.',
    'Replay the sequence to see the changes. This describes conditions, not a prediction of the score.',
  );
  /// The phone's scene band: the header's sky without its stage chips.
  static const skyBand = ReadingTopic(
    'reading.skyBand',
    'The sky is a weather timeline.',
    'Read left to right from kickoff through the forecast window. Tint and marks show the weather in each stage; the seam grows with its severity. The line beneath says whether the weather holds across the game.',
    'This describes conditions, not a prediction of the score.',
  );
  /// The week hero's field: every saved game, run in from its winner's side.
  /// The hero while its game is played: the live read in place of the field.
  static const heroLive = ReadingTopic(
    'reading.heroLive',
    'The saved forecast, read from the game as it stands.',
    'The saved share at kickoff sits beside the share among the saved games that pass through the game as it stands now; the figure draws those paths, and settlement scores against the saved share.',
    'Point at the figure to follow the paths that still match the game.',
  );
  static const heroField = ReadingTopic(
    'reading.heroField',
    'The field is every saved game, by who won.',
    'Each team’s wins run in from its own side and meet at the final in the centre. The games that answer the chosen question are drawn in colour, and the number beside the field is their share of the saved games.',
    'Point at the field for an exact count there, or open a checkpoint to see its games.',
  );

  /// The Games fan: every saved game's margin across the game.
  static const fan = ReadingTopic(
    'reading.fan',
    'The fan is every saved game, kickoff to final.',
    'Each line is one saved game’s score margin through Q1, the half and Q3 to the final; the home side leads above zero. The shape beside it counts the final margins.',
    'Drag a window at a checkpoint to keep the games that pass through it.',
  );
  /// The phone's density card: the fan's final, turned on its side.
  static const density = ReadingTopic(
    'reading.density',
    'The shape is every saved game’s finish.',
    'It counts where the saved games finished, by final margin. Each question settled at the final is a line across it; Saved is its share, and Live joins while the game is played.',
    'Drag a line and both columns recount; a question marked with the clock opens over time.',
  );

  /// The central 90% of the saved outcomes, with the question inside.
  static const distribution = ReadingTopic(
    'reading.distribution',
    'The bars are the saved games’ central 90%.',
    'Bars count the saved games from P5 to P95, with the ones that answer the question inside them; the longer tick is the median.',
    'Switch the scale to set this game on the same axis as the rest of its week.',
  );

  /// The time view: the fan full screen, for a question along the game.
  static const timeView = ReadingTopic(
    'reading.timeView',
    'The time view draws the fan out in full.',
    'Each line is a saved game from kickoff to the final, with the shape of the final margins at the right on the same axis.',
    'Your line runs across both, so the fan and the shape read the same question.',
  );
  static const players = ReadingTopic(
    'reading.players',
    'The arc belongs to this player’s question.',
    'Team colour identifies the club. The portrait’s arc and count describe the saved line printed beneath the name; a longer arc means more saved games cleared that line.',
    'Open a player to inspect their distribution, threshold and recorded role. Compare the same statistic and line.',
  );
  static const attack = ReadingTopic(
    'reading.attack',
    'These are recorded ways of attacking.',
    'Rates and zones describe the named historical sample. Shape and position show where play was directed; they do not add a new forecast.',
    'Switch the team with the ball, then inspect a rate or zone and its sample before using it as context.',
  );
  /// The attack card's Zones view: the saved world, not the recorded sample.
  static const attackZones = ReadingTopic(
    'reading.attackZones',
    'Zones show how the saved world moves.',
    'The solid shape is the saved world for this question’s games against a dashed reference. It is model space, not player positions or yards.',
    'Switch between Shape, Field, Bars and Numbers, or open World mechanics & source.',
  );
  static const market = ReadingTopic(
    'reading.market',
    'A saved chance and a price answer different questions.',
    'The count comes from the saved game population. A price is a separately dated quote for the same outcome; a gap only means something when the game, threshold and timing match.',
    'Choose a question to compare its count and any matching price. Missing or example prices are labelled.',
  );
  /// A market answer in the conversation: one outcome, its chance and price.
  static const marketAnswer = ReadingTopic(
    'reading.marketAnswer',
    'A saved chance and a price answer different questions.',
    'Quantlay’s chance and the quoted price share one 0–100% scale. The forecast’s save time is under it; the quote’s time and the count are in Sources & rules.',
    'Open Sources & rules before comparing the two.',
  );
  static const updates = ReadingTopic(
    'reading.updates',
    'A report is not automatically in the forecast.',
    'The saved time says when these games were generated. Update labels tell you whether a report is included, queued or only context; a newer headline does not rewrite the saved run.',
    'Open the source or saved inputs to check what the forecast actually used.',
  );
  static const explore = ReadingTopic(
    'reading.explore',
    'Each card offers a different way in.',
    'A question highlights saved outcomes. Player comparisons use recorded roles. A what-if begins your own proposed view. Each example names its game or historical sample.',
    'Open the example whose question matches yours, or use Ask to phrase it yourself.',
  );
  static const slate = ReadingTopic(
    'reading.slate',
    'Choose which saved game you are reading.',
    'Team marks identify each matchup. Times and status describe the real fixture; counts describe the saved forecast. Selecting a game changes the context for the page.',
    'Choose another matchup to compare its own population, rather than carrying a count across games.',
  );
  static const trust = ReadingTopic(
    'reading.trust',
    'The record keeps the forecast made before the result.',
    'Saved forecasts remain in the record, including misses. Calibration needs verified outcomes and enough settled forecasts; a saved count alone does not establish accuracy.',
    'Open the track record to inspect what was saved and which results are linked.',
  );
  static const landed = ReadingTopic(
    'reading.landed',
    'The result goes back into its original forecast.',
    'The bars count the frozen pregame population. The actual marker is added only when a result is linked. Its percentile locates that result in the saved distribution; it is not a new forecast.',
    'Switch score margin or total points, then check the source and final-state label.',
  );
  static const resolved = ReadingTopic(
    'reading.resolved',
    'Read each result beside the chance saved beforehand.',
    'Each row is a published question. Pregame is its original chance; Happened, Did not, or an unresolved state describes the linked result. Missing evidence stays unresolved.',
    'Compare the question’s exact threshold with the final result; a likely outcome can still miss.',
  );
  static const settlements = ReadingTopic(
    'reading.settlements',
    'Read the actual against this player’s saved range.',
    'The band holds the middle 80% of that player’s saved outcomes. The line marks the threshold; the dot marks the actual. A filled dot cleared the line, an open one did not. The percentile says how unusual the result was; names stay one weight.',
    'Read percentile for how unusual the result was. Missing player links stay unverified.',
  );
  static const scope = ReadingTopic(
    'reading.scope',
    'Scope chooses which results; team chips choose whose.',
    'Everything, Following, Saved by me and Surprises set the result scope. Team chips combine: adding another team includes its games too.',
    'Change either set to narrow the register. An empty result describes the chosen scope, not a page still loading.',
  );
  /// The scope card that says nothing matched: no controls of its own.
  static const scopeEmpty = ReadingTopic(
    'reading.scopeEmpty',
    'Nothing matches this scope.',
    'No game fits the scope and teams you chose. An empty register describes that choice, not a page still loading.',
    'Choose another scope or add a team above.',
  );
  static const surprises = ReadingTopic(
    'reading.surprises',
    'The rarest linked results come first.',
    'Each title weighs its share of the saved games, so a surprise, by definition a small share, reads light; the count sits beside it.',
    'Compare each share with the count beside it before calling a result a surprise.',
  );
  static const baseline = ReadingTopic(
    'reading.baseline',
    'Your version is read against a saved baseline.',
    'The quiet field is the published forecast. Your proposed inputs do not alter it. A new population belongs over it only after a separate run has actually completed.',
    'Choose a team and matchup first. Until a result exists, the labelled space stays empty.',
  );
  static const inputs = ReadingTopic(
    'reading.inputs',
    'Inherited, proposed and empty mean different things.',
    'Solid slots carry saved inputs. Open outlines identify a change you can propose or a slot with nothing supplied yet. Changing a slot edits your version, not the public forecast.',
    'Open a slot or a preset, review the proposed change, and add files or notes through Ask.',
  );
  static const run = ReadingTopic(
    'reading.run',
    'Preparing a change is separate from running it.',
    'The run panel names the current state and the comparison. Presets only fill a proposal. Runs are shared and scheduled; this page prepares a proposal and never starts one.',
    'Review your proposal and save a view locally. A completed run must exist before any new count appears.',
  );
  static const composer = ReadingTopic(
    'reading.composer',
    'Ask about the game in your own words.',
    'Ask keeps the current game and view as context. You can ask for an outcome, follow a saved path, compare a player, or propose an input change.',
    'Read the interpreted question or proposal before applying it. Writing and reading guidance never sends a message for you.',
  );
  static const guildState = ReadingTopic(
    'reading.guildState',
    'Start with the evidence already open to read.',
    'The register separates open questions, published briefs and unavailable work. Counts describe the listed work and its stated update, not a claim of predictive accuracy.',
    'Read an open question or draft your own. The status tells you what can happen next.',
  );
  static const queue = ReadingTopic(
    'reading.queue',
    'The queue turns a question into inspectable work.',
    'A row names the question, its status and when it changed. Open, testing, resolved and blocked are different states, not a ranking of truth.',
    'Open a question to read its evidence and contribution terms. Drafting remains local until a submission route is available.',
  );
  static const briefs = ReadingTopic(
    'reading.briefs',
    'A brief says what is known so far.',
    'Published, negative, in-development and withdrawn entries stay distinguishable in the same register. A negative result still matters.',
    'Open the brief to check its method, source, sample and limitations before using the conclusion.',
  );
  static const ways = ReadingTopic(
    'reading.ways',
    'Each door says whether it is open.',
    'Reading and drafting do not require a contribution to be accepted. Invitations, data access and funding have their own stated conditions.',
    'Choose an available action. A closed door explains what is missing instead of pretending to submit.',
  );
  static const terms = ReadingTopic(
    'reading.terms',
    'Check the terms before contributing.',
    'Credit, compute, data access and the verdict belong to the question’s contribution terms. They are not granted merely by signing in or offering support.',
    'Read the question’s terms and evidence requirements before preparing work.',
  );
  static const evidence = ReadingTopic(
    'reading.evidence',
    'Follow the work back to a source.',
    'Notes and briefs preserve the question, method, revision and limits. A picture or summary alone is not evidence that a claim was tested.',
    'Open the notes or the public brief to inspect what changed and why.',
  );
  static const support = ReadingTopic(
    'reading.support',
    'Support has a purpose and an explicit state.',
    'The goals name the observations, compute and review that support would fund. An unpublished target stays unknown; no filled progress is invented.',
    'Read the status and funding terms. Donations are not open yet and this page takes no payment.',
  );
  static const free = ReadingTopic(
    'reading.free',
    'Reading stays free.',
    'Support does not buy earlier numbers, private forecasts, authority over the model or favourable results. Published briefs and the track record remain public.',
    'Use the public readers to check the work before deciding whether to contribute.',
  );

  static ReadingTopic? forPanel(String label) {
    final s = label.toLowerCase();
    if (s.startsWith('game · where')) return landed;
    if (s.startsWith('what resolved')) return resolved;
    if (s.startsWith('player settlements')) return settlements;
    if (s.startsWith('scope · no matching')) return scopeEmpty;
    if (s.startsWith('scope')) return scope;
    if (s.startsWith('the surprises')) return surprises;
    if (s == 'the work, in public') return guildState;
    if (s.contains('the queue')) return queue;
    if (s.contains('briefs ·')) return briefs;
    if (s.contains('ways in')) return ways;
    if (s.contains('what a contribution needs')) return terms;
    if (s.contains('check the work')) return evidence;
    if (s == 'what support would make possible') return support;
    return null;
  }
}
