/// One word per state, written down once.
///
/// Every lifecycle has one resolver that turns what a source published into
/// a state; this table turns the state into the words a reader sees. No
/// surface words a state of its own, and no word here is new: each is taken
/// from the board named beside it (the canvas boards "State words 1 and 2").
///
/// Where two boards disagreed, the table carries one choice and marks it
/// OPEN with the board's number, so the designer can overrule it in one
/// place:
///
/// - OPEN 1: prices on their way say PRICES COMING. "Converging" stays with
///   paths, which is where the Trajectory rollout board specced it.
/// - OPEN 2 and 3: the price states use the Threshold curve board's state
///   names as kickers (NO PRICES YET, NOT PRICED), so the five read as one set.
/// - OPEN 4: a week is named "Week N"; Game of the week stays a hero label.
/// - OPEN 5: a final waiting on its forecast is "linking" everywhere; one
///   the ceiling counted out is "could not be linked".
/// - OPEN 6: a path error says what happened, in the resolver's own words.
/// - OPEN 7: paths with none coming use the board's own line.
/// - OPEN 8: the slate count drops "Shadow".
/// - OPEN 9: a running readout breathes while its run is live (Part 3).
///
/// Provenance words come from the board "Provenance · three tiers, not two"
/// (provenance_words.dart); the conditions line's from "Conditions over the
/// game — Say whether it holds, not how long we looked"
/// (conditions_words.dart). Line words say where a quick question's total or
/// spread line comes from, or that the game has none (line_words.dart).
/// Market words name a game's question lists, their columns and their foot,
/// and the Market & model card's states, the same at every width
/// (market_words.dart).
library;

export 'conditions_words.dart';
export 'path_words.dart';
export 'week_words.dart';
export 'price_words.dart';
export 'player_line_words.dart';
export 'settlement_words.dart';
export 'provenance_words.dart';
export 'line_words.dart';
export 'market_words.dart';
export 'load_words.dart';
export 'words_text.dart' show countInWords, sentenceCase;
