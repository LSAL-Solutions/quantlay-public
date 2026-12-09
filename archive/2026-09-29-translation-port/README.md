# Archive: the translation-layer port (2026-09-29)

Pages the translation-layer design superseded, taken out of the app when their
replacements landed (docs/handoffs/translation-layer-port.md). Nothing here is
compiled, analysed or tested (`analysis_options.yaml` excludes `archive/**`;
`flutter test` reads only `test/`). Files mirror the paths they came from; to
restore one, move it back and restore its importers (listed below).

Verification was `flutter analyze` only (no tests, builds or browsers were run).
After the moves the whole project analyses with no errors; the one warning left
(`test/password_account_test.dart`, an unused import) was there before.

## 1. The Games page (`/games`), superseded by the game page

Replaced by `lib/features/reading/game_page.dart` (Overview · Props · Flow ·
Teams, the prop detail, the What if… sheet), a deferred part in `page.dart`.
"Edit player conditions" (in `players/player_brief.dart`) is replaced by the
What if… sheet. `explorer/game_context_header.dart` stayed: the new page uses it
for the desktop scene header.

- `lib/features/builds/build_readout.dart`
- `lib/features/builds/build_sheet.dart`
- `lib/features/builds/build_sheet_transition.dart`
- `lib/features/explorer/compact_density_card.dart`
- `lib/features/explorer/explorer_page.dart`
- `lib/features/explorer/game_outcome_explorer.dart`
- `lib/features/explorer/game_outcome_layout.dart`
- `lib/features/explorer/game_outcome_model.dart`
- `lib/features/explorer/game_outcome_projection.dart`
- `lib/features/explorer/game_shape_comparison.dart`
- `lib/features/explorer/game_view_builder.dart`
- `lib/features/explorer/margin_density.dart`
- `lib/features/explorer/path_window_layer.dart`
- `lib/features/explorer/saved_outcome_geometry.dart`
- `lib/features/explorer/snapshot_info.dart`
- `lib/features/explorer/summary_curve_panel.dart`
- `lib/features/explorer/time_question_view.dart`
- `lib/features/markets/game_market_carousel.dart`
- `lib/features/markets/game_market_rail.dart`
- `lib/features/markets/market_filter_controls.dart`
- `lib/features/markets/market_question_expansion.dart`
- `lib/features/markets/market_rail_curve.dart`
- `lib/features/markets/market_rail_expansion.dart`
- `lib/features/markets/market_rows_state.dart`
- `lib/features/markets/settled_question.dart`
- `lib/features/matchup_signature/matchup_brief.dart`
- `lib/features/matchup_signature/matchup_view.dart`
- `lib/features/players/player_brief.dart`
- `lib/features/players/player_directory_data.dart`
- `lib/features/players/player_directory_list.dart`
- `lib/features/players/player_portrait_reading.dart`
- `lib/features/players/player_reading_labels.dart`
- `lib/features/workspace/aligned_workspace_row.dart`
- `lib/features/workspace/attack_brief.dart`
- `lib/features/workspace/attack_charts.dart`
- `lib/features/workspace/attack_matchup_panel.dart`
- `lib/features/workspace/attack_read.dart`
- `lib/features/workspace/game_chat_sheet.dart`
- `lib/features/workspace/players_panel.dart`
- `lib/widgets/equivalent_odds.dart`
- `lib/widgets/running_share.dart`

## 2. The week page (`/week`), superseded by Tonight

Replaced by `lib/features/reading/tonight.dart` (`TonightBlock`), built by the
shell's `featured()`; the week's strip (`WeekGamesSection`), `HeldWeek`,
`slateHeroName`, the scene header and `QWinChanceTrack` stayed.

- `lib/features/explorer/explorer_card.dart`
- `lib/features/explorer/game_question_controls.dart`
- `lib/features/highlights/highlight_cards.dart`
- `lib/features/homepage/analysis_detail.dart`
- `lib/features/homepage/featured_game.dart`
- `lib/features/homepage/featured_game_hero.dart`
- `lib/features/homepage/featured_layout.dart`
- `lib/features/homepage/featured_selection.dart`
- `lib/features/homepage/returning_home.dart`
- `lib/features/homepage/why_this_game.dart`
- `lib/features/loading/deferred_section.dart`
- `lib/widgets/artwork.dart`
- `lib/widgets/game_hero_card.dart`

## 3. Code cut from files that stayed

- `lib/page.dart`: the eager `ExplorerPage` import and builder (now the
  deferred `game_part.GameReadingPage`); the week's lead card in `featured()`
  (now `TonightBlock`); `openAnalysis`, `openAnalysisGame`, `highlights()`,
  `highlightsAnchor`, `currentAnalyses`, `loadExamples` (the old week's "Ways to
  explore"), and the dead `record()`; the imports of the archived files. The
  week shell skeleton's `FeaturedSlot.height` became `max(420, story × .56)`.
- `lib/features/explorer/inner_games_bar.dart`, `explorer_card.dart` (before it
  was archived): the standalone fallbacks that pushed the old Games page (dead
  inside the shell) now open nothing.
- `lib/features/workspace/workspace_panels.dart`: the `PlayersPanel` export.

## 5. What if (`/what-if`), retired (owner, 2026-09-29)

What if is the game page's What if… sheet now (`reading/what_if_sheet.dart`),
asked of a prop in a scene from tonight's sims. What went with the page: its
controller (`WhatIfController`, built only for it), the workspace, draft and
proposal editors, the BYOD panel and dataset picker, and the fan, distribution,
market-chart and tool renderer surfaces that only it still mounted (the old
Games page, their other user, was archived in section 1). The renderer bundles
those surfaces mounted (`web/explorer/renderer.js`, `market_charts.js`,
`conversation.js`) are still built, and a desktop still prefetches them at idle
(`main.dart`, `RendererScripts.prefetchAll`), but nothing mounts them now; a
phone never fetches them.

- `lib/features/conversation/response_grid.dart`
- `lib/features/conversation/tool_surface.dart`
- `lib/features/conversation/tool_surface_stub.dart`
- `lib/features/conversation/tool_surface_web.dart`
- `lib/features/explorer/checkpoint_detail.dart`
- `lib/features/explorer/explorer_controls.dart`
- `lib/features/explorer/explorer_motion.dart`
- `lib/features/explorer/outcome_distribution.dart`
- `lib/features/explorer/outcome_distribution_model.dart`
- `lib/features/explorer/path_detail.dart`
- `lib/features/explorer/trajectory_surface.dart`
- `lib/features/explorer/trajectory_surface_stub.dart`
- `lib/features/explorer/trajectory_surface_web.dart`
- `lib/features/explorer/trajectory_view.dart`
- `lib/features/markets/market_chart_spec.dart`
- `lib/features/markets/market_chart_surface.dart`
- `lib/features/markets/market_chart_surface_stub.dart`
- `lib/features/markets/market_chart_surface_web.dart`
- `lib/features/markets/market_readout.dart`
- `lib/features/markets/recorded_threshold.dart`
- `lib/features/players/player_controller.dart`
- `lib/features/players/player_market_dossier.dart`
- `lib/features/players/player_posted_lines.dart`
- `lib/features/published_week/game_path_activity.dart`
- `lib/features/what_if/byod_panel.dart`
- `lib/features/what_if/draft_card.dart`
- `lib/features/what_if/input_proposal_editor.dart`
- `lib/features/what_if/result_response.dart`
- `lib/features/what_if/run_proposal.dart`
- `lib/features/what_if/view_store.dart`
- `lib/features/what_if/what_if_controller.dart`
- `lib/features/what_if/what_if_page.dart`
- `lib/features/what_if/what_if_workspace.dart`
- `lib/features/workspace/game_brief.dart`
- `lib/layout/visible_chart.dart`
- `lib/platform/pick_dataset.dart`
- `lib/platform/pick_dataset_stub.dart`
- `lib/platform/pick_dataset_web.dart`
- `lib/widgets/state_slot.dart`

Cut from files that stayed: `page.dart` (the deferred `what_if_part`, its
builder, `openWhatIf`, the More sheet's row and the dock's mark, the collapsed
title); `page_model.dart` (`whatIf`); `model/navigation_destinations.dart` (the
destination; the rest now carry their `section` number, so What happened stays
3 and The guild 4); `widgets/navigation.dart` (maps sections to row positions);
`navigation/section_router.dart` (`/what-if` keeps its place in `paths` and
`restore` sends it to `/games`); the "Back to What if" labels in
`model/model_page.dart` and `account/account_widgets.dart`. The landing's "Run
your script" opens the game with its What if… sheet on the featured prop
(`GameReadingModel.askWhatIf`).

## 6. Left unused by sections 1 and 2

Only the archived Games and week pages imported these:

- `lib/features/explorer/explorer_companions.dart`
- `lib/features/homepage/featured_score_range.dart`
- `lib/features/live/live_game_mock.dart`
- `lib/features/live/live_game_read.dart`
- `lib/features/published_week/path_delivery_readout.dart`
- `lib/widgets/game_result_line.dart`

`lib/features/venue/weather_widget.dart` was already unused before the port and
stays where it is.

## 7. The landing (`/`), superseded by Home (owner, 2026-09-29: "port the new landing to /")

Replaced by `lib/features/landing/home_page.dart` (`HomePage`, the canvas "Home · mobile / desktop" boards): tonight's
game played N times with the game's own scene in a device, the board's lines answered, what you get (the call, the why,
the matchup, what if), how it works, coverage, the held-out season, answers, tonight again. It reads the featured
game's reading, whose contract gained `coverage` (books, lines, answered by the site's own rule, families) and
`record.checks` (quantmodel `src/hypervolume/reading.py`). Left out of the board: pricing (placeholders only) and "Play
one simulated game" (not built). `QuantlayLandingTokens` stays (Home's accent is its copper).

- `lib/features/landing/landing_field_stack.dart`
- `lib/features/landing/landing_page.dart`
- `lib/features/landing/landing_partner.dart`
- `lib/features/landing/landing_scripts.dart`
- `lib/features/landing/landing_scrub.dart`
- `lib/features/landing/landing_translation.dart`

Cut from files that stayed: `page.dart` and `page_model.dart` (`openLandingQuestion`, `openLandingScenario`: the old
hero's starters).

## 8. The guild (`/guild`), retired (owner, 2026-09-29: "remove the guild page")

- `lib/features/guild/guild_page.dart`

The rest of `lib/features/guild/` stays: Support the work (`guild_reading_pages.dart`, `GuildFundingPage`) is built
from it. Cut from files that stayed: `page.dart` (the deferred `guild_part`, its builder, `showGuild`, the More sheet's
row and the dock's mark: More is now The model and Support the work, under a `more_horiz` icon; the rail's offstage
rule), `page_model.dart` (`guild`), `model/navigation_destinations.dart` (the destination), `section_router.dart`
(`/guild` keeps its place and opens `/`), the "Back to The guild" labels, and Account's "Read the open questions" and
"Open What if" actions. Support now opens as a utility page (`openUtility('/support')`) and its back returns to where the
reader came from (`closeUtility`), no longer to the guild.

## 9. What happened (`/what-happened`), retired (owner, 2026-09-29: "ditch what happened; the game page can have a settlement state … until cutover, then somehow they can get to it")

A final is the game page's settled state now (`lib/features/reading/settled.dart`: the final by quarter, where it landed
among the sims' own dots, what resolved, each prop's result), fed by the reading's new `settlement` block (quantmodel
`src/hypervolume/settle.py`: ESPN's box score as soon as the game is final, provisional; the league's record once nflverse
carries it, official; run inside the pipeline's refresh and cycle). After the week's cutover a game is reached from the
game page's week control (`past_games.dart`: every game with a reading, by week).

- `lib/features/review/review_page.dart`
- `lib/features/review/review_preferences.dart`
- `lib/features/review/review_weeks.dart`
- `lib/features/homepage/week_result.dart`
- `lib/widgets/result_split_band.dart`

The review data layer stays (`review_repository.dart`, `review_data.dart`, `review_settlements.dart`,
`forecast_record*.dart`, `provenance_card.dart`, `review_charts.dart`, `week_recap.dart`): the week page, the Model page
and the track record read it. Cut from files that stayed: `page.dart` (the deferred `review_part`, its builder,
`showRecord`, the dock's What happened tab, the collapsed title's week picker and case, the games bar's
What happened selection), `page_model.dart` (`reviewSelection`, `openSettlementId`: a final opens the game page),
`navigation_destinations.dart` (the destination: the navigation is The week and Games), `section_router.dart`
(`/what-happened` keeps its place and opens `/games` on its game), the "Back to What happened" labels.

## 11. The phone dock's More sheet (owner, 2026-09-29: "icons in chat as well, remove this sheet")

The dock became the Ask pill and the phone's destinations moved into the conversation sheet
(`QCompactNavigation`, `compactTabs()` in `lib/page.dart`). More's model row is an icon at the end of that row
now; Support the work stays in the footer and on the account page (owner: "remove heart not needed"). `showMore()` moved whole to
`lib/page.more_sheet.snippet.dart` (a snippet, not a library). Its keys `compact-more`, `compact-more-5` and
`compact-more-6` are gone from the live tree; `test/widget_test.dart` checked them and follows the new row.

## 12. The week's Tonight lead (owner, 2026-09-29: "turn the week into an LLM analysis page … a numbers page and a readers page")

The week became the readers' page: the Desk's analysis (`lib/features/week_analysis/`, QuantlayWeekAnalysisV1 from
`assets/analysis/`), the week's strip under its head, and each story opening its game's numbers; before an analysis is
published it says so and lists the week's games. Its lead, the port's Tonight block (`featured()` in `lib/page.dart`), moved
to `lib/page.week_featured.snippet.dart`; `lib/features/reading/tonight.dart` stays in the tree, unused. The week's strip
also rides on the game page's Overview now, as a live tracker (`gameWeekTracker()`).

## 13. The model page's science rooms (owner, 2026-09-29: "project the tensor hypervolume and sim engine, not science though, something that matches the site theme")

The Model page became two rooms in the reading theme: How it works (the drive sim, the counts in 100, the as-of usuals,
the hypervolume's 73 measures, the path from the data to the page, what it does not do yet; figures from the pipeline's
receipts) and How to read (`ReadingRules`, unchanged). The old page (World, Mechanics, Calibration, Methodology, Backtest
and Forecasts rooms: "a frozen mechanical world", its instruments and dossiers) moved whole:

- `lib/features/model/model_page.dart` (the old page; the new one has the same path and constructor, less `repository`)
- `lib/features/model/model_charts.dart`
- `lib/features/model/model_reading.dart` (the walkthrough topics)
- `test/model_page_test.dart` (its repository and routing tests carried into the new test; the instruments test is here)

`model_repository.dart` and `model_widgets.dart` stay: the forecast and live panels import them.
`CurrentForecastsWithLive` (the Forecasts room) stays in `lib/features/live/certified_live_panel.dart`, unused.
`showModel` lost its `current` flag (the footer's Current forecasts link went earlier the same day).

## 14. The site search grown out of the header mark (owner, 2026-09-29: "revert this back to the sheet it was, that was more fluid"; then "same finder, just add props to the sheet as well, fuzzy match")

The phone's header mark opens the week's finder sheet again (`QCompactFinder`, `_FinderSheet` in
`lib/widgets/slate_rail.dart`), which now lists the week's lines under the games its words find
(`WeekPropResults`, fuzzy matching in `lib/features/reading/finder_props.dart`; the lines come from
`GameReadingRepository.weekLines`, read one game at a time outside the page's two-reading cache). A line
opens on its game's Props tab, its group open (`GameReadingModel.askProp`). Moved here:

- `lib/features/search/quantlay_search.dart` (the full-screen search that grew out of the mark through `QMorphClip`)
- `lib/page.site_search.snippet.dart` (its wiring: `openSearch`, `openPropOn`, the hook's set and clear, the header's
  branch, and `QuantlaySearchHook`; a snippet, not a library)

`QMorphClip` stays: the Ask pill's container transform uses it.

## 10. Tests of the pages retired in sections 5-9

Same conventions as section 4. Verification was `dart analyze test/` only (no errors; the one warning is the old
unused import in `test/password_account_test.dart`); no tests were run. A case moved when it cannot compile without
archived code, whole, even when it also exercises live code (listed at the end). The one exception is
`site_mechanics_test.dart`, where the archived code was one self-contained block inside a case about live code: only
that block moved.

Moved whole:

- `test/featured_score_range_test.dart`
- `test/live_state_support_test.dart`
- `test/week_results_test.dart` (its fixtures from `review_test.dart`, `actual()` and `receipt()`, stayed there)
- `test/what_if_workspace_test.dart` (its `MemoryViews` is in `what_if_test.stale_cases.dart`)

Split (.orig.dart untouched original, .stale_cases.dart the moved cases; live cases stayed):

- `test/adaptation_test.dart` and `test/homepage_test.dart`, split a second time: their `.orig.dart` is still the
  pre-port original of section 4, and this split's cases are appended to their `.stale_cases.dart` under a divider,
  with line ranges in the `.orig.dart` and, in brackets, in the file as it stood after the first split. (Corrected in
  passing: section 4's header for adaptation's "compact navigation and game actions…" case said lines 224-257; they
  are 427-459.)
- `test/game_companion_loader_test.dart`
- `test/guild_test.dart` (with its `mount()` and `tapVisible()` helpers)
- `test/motion_test.dart`
- `test/outcome_distribution_test.dart` (with `_DelayedPopulation`)
- `test/recorded_path_treatment_test.dart`
- `test/review_settlement_test.dart`
- `test/review_test.dart` (with `pumpReviewPage()` and `feedWith()`, which only the What happened page tests here and in
  `review_settlement_test.dart` used)
- `test/shadow_run_state_test.dart`
- `test/site_mechanics_test.dart`: only lines 147-155, the `MarketChartSpec` check inside "layer mechanics keep site
  colors and typography"; the rest of that case stayed.
- `test/state_mechanics_test.dart` (with `player()`, `ready()` and the `population`, `facts` and `assets` fixtures only
  they read)
- `test/what_if_test.dart` (with `MemoryViews` and `ready()`; only the CSV case stayed)
- `test/widget_test.dart`: the What if half of "mobile navigation, the games band, and local questions work" (lines 124-181 of its `.orig.dart`); the live case, renamed "… and More work", keeps the dock, Games (now the game page, `game-reading-scroll`), the tap-outside rule, the brand and More's two rows. Its other port edits stayed live: the dock's tabs are Games, Week and More, the desktop marks follow `quantlayDestinations`, and the brand is found by its "Quantlay, home" label (the compact header's brand never had the `brand-home` key; that assertion was stale before the port, hidden behind the baseline's earlier overflow).

No helper had to move to `test/support/`.

Live code left without a test by the moved cases: `GuildFundingPage` (Support the work; its checks were in
`guild_test.dart`, reached through or after `GuildPage`), `PlayerResult`'s OR and parent cohorts
(`state_mechanics_test.dart`), `ViewCondition`'s team-relative sides and `DataProposal.validate`
(`what_if_test.dart`), `ExplorerRepository.sharedScoreScale` (`outcome_distribution_test.dart`), and the companion
page's manifest-plus-context read count and same-game cache (`game_companion_loader_test.dart`; its other three cases
stayed). `scripts/verify_site_mechanics.mjs` still names `test/week_results_test.dart` (and the archived
`market_chart_spec.dart` and `game_question_controls.dart`); it was not changed.

## 4. Tests

Moved whole (every case, or the helpers every case uses, needs archived code):

- `test/all_player_lines_test.dart`
- `test/attack_read_test.dart`
- `test/attack_test.dart`
- `test/attack_visual_test.dart`
- `test/conversation_controls_test.dart`
- `test/current_card_dev_state_test.dart`
- `test/explorer_visual_test.dart`
- `test/fan_selection_test.dart`
- `test/featured_game_test.dart`
- `test/featured_reader_test.dart`
- `test/game_header_viewport_test.dart`
- `test/game_loading_layout_test.dart`
- `test/game_outcome_explorer_test.dart`
- `test/game_view_builder_test.dart`
- `test/games_format_restore_test.dart`
- `test/hero_header_theme_test.dart`
- `test/highlights_test.dart`
- `test/homepage_visual_test.dart`
- `test/margin_density_test.dart`
- `test/market_rail_curve_test.dart`
- `test/market_visual_test.dart`
- `test/market_workspace_test.dart`
- `test/mobile_question_panel_test.dart`
- `test/partial_market_rail_test.dart`
- `test/player_analysis_test.dart`
- `test/player_cards_test.dart`
- `test/player_directory_test.dart`
- `test/player_posted_lines_test.dart`
- `test/research_build_ui_test.dart`
- `test/saved_outcome_geometry_test.dart`
- `test/workspace_test.dart`
- `test/workspace_visual_test.dart`

Split: the untouched original is `test/<name>.orig.dart`, the moved cases are
`test/<name>.stale_cases.dart` (each headed with its original line range); the
live cases stayed in place:

- `test/account_pages_test.dart`
- `test/adaptation_test.dart`
- `test/calibrated_gap_test.dart`
- `test/featured_questions_test.dart`
- `test/game_path_delivery_test.dart`
- `test/homepage_test.dart`
- `test/matchup_shape_test.dart`
- `test/matchup_signature_test.dart`
- `test/mechanical_space_test.dart`
- `test/partial_card_delivery_test.dart`
- `test/population_typography_test.dart`
- `test/reading_loading_test.dart`
- `test/team_identity_theme_test.dart`
- `test/threshold_ladder_test.dart`
- `test/widget_test.dart`

Two helpers other live tests imported from archived tests moved to
`test/support/`: `partialController()`/`quotes()` →
`test/support/partial_market_fixture.dart`; `loadedPlayers()` →
`test/support/player_fixture.dart`.
