# Quarantine

Stale code taken out of the app on 2026-09-24 (the stale-code audit), held here
until the owner confirms the app shows no regression. Then this folder is
deleted. Nothing here is compiled, analyzed or tested
(`analysis_options.yaml` excludes `quarantine/**`; `flutter test` reads only
`test/`).

- `lib/…` and `test/…` mirror the paths each file came from.
- `members/…` hold unused methods, getters and constants cut from files that
  stay in the app, one snippet file per source file, each snippet headed with
  where it was.

To restore anything, move it back to its original path.

## Manifest — stale-code audit, 2026-09-24 (night)

Verification was `dart analyze` only (no tests, builds or browsers were run).
`analyze_before.txt` / `analyze_after.txt` hold the whole-project analyzer
output before and after: 28 issues before, 24 after, and every error and
warning after was already there before (5 errors in tests: three `chartAnchor`
arguments, `populationCount` and `sides`; and 3 unused imports in tests).

"Unreachable" means no import path from `lib/main.dart`,
`lib/features/calculations/forecast_worker_entry.dart` or `tool/*.dart`
(conditional imports and exports followed). "No caller" means no reference in
`lib/` or `tool/` outside the member's own declaration (tests do not count as
use; members that tests use were left in place).

### 1. Whole lib files (unreachable from every entrypoint)

| Moved to `quarantine/…` | Why stale |
| --- | --- |
| `lib/dev/matchup_signature_fixture.dart` | Unreachable; only `test/matchup_signature_test.dart` imported it. |
| `lib/features/briefing/briefing_card.dart` | Unreachable; nothing imports it. |
| `lib/features/builds/build_tools.dart` | Unreachable; only `test/research_build_test.dart` imported it. |
| `lib/features/explorer/game_finding.dart` | Unreachable; only `threshold_ladder_test` and `game_spine_test` imported it. |
| `lib/features/highlights/highlight_shapes.dart` | Unreachable; nothing imports it. |
| `lib/features/homepage/homepage_preference.dart` | Unreachable; only `homepage_test` imported it. |
| `lib/features/matchup_signature/matchup_experience.dart` | Unreachable; only `matchup_signature_test` imported it. |
| `lib/features/workspace/player_detail_sheet.dart` | Unreachable; a two-line re-export of `players/player_brief.dart` that nothing imports. |
| `lib/widgets/composer.dart` | Unreachable; nothing imports it. |
| `lib/widgets/editorial_pill_headline.dart` | Unreachable; nothing imports it. |
| `lib/widgets/game_card.dart` | Unreachable; imported only by the stale `games.dart` / `matchup_row.dart` and by tests. |
| `lib/widgets/games.dart` | Unreachable; only tests imported it. |
| `lib/widgets/matchup_row.dart` | Unreachable; imported only by the stale `games.dart` and by tests. |
| `lib/widgets/progress.dart` | Unreachable; only `progress_test` imported it. |
| `lib/features/venue/stadium_map.dart` | Became unreachable once `ConditionsPanel` (below) was cut: its only importer was `workspace_panels.dart`, for that panel. |
| `lib/features/venue/weather_surface.dart` | Same: the conditional export used only by `ConditionsPanel`. |
| `lib/features/venue/weather_surface_stub.dart` | Same (the non-web side of that export). |
| `lib/features/venue/weather_surface_web.dart` | Same (the web side). `web/explorer/weather.js` and `renderer/weather_bridge.tsx`, which it mounted as `quantlayWeather.mount`, were not touched and no Dart code mounts them now. |

### 2. Tests

Moved whole (every case needs a quarantined file):

| Moved to `quarantine/…` | Cases | Needs |
| --- | --- | --- |
| `test/games_test.dart` | 7 | `GamesSection`, `GameCard`, `MatchupRow` |
| `test/team_card_matrix_test.dart` | 4 (2 paths × 2 text scales; a capture, not assertions) | `GameCard`, `GamesSection`, `MatchupRow` |
| `test/progress_test.dart` | 6 | `QuantlayProgress` |
| `test/tmp_band_test.dart` | 1 (scratch "band probe") | — (scratch) |

Goldens and golden-failure diffs used only by moved cases, moved alongside:
`test/goldens/tactile_{dark,light}_{desktop,phone}.png`, `test/goldens/tmp_band.png`
→ `quarantine/test/goldens/`; the 20 matching `test/failures/tactile_*` and
`test/failures/tmp_band_*` diffs → `quarantine/test/failures/`.

Split (stale cases moved, live cases kept in place; the untouched original of
each file is `quarantine/test/<name>.orig.dart`, the moved cases are in
`quarantine/test/<name>.stale_cases.dart` with their original line ranges):

| File | Cases moved (runtime) | Kept | Needs |
| --- | --- | --- | --- |
| `test/matchup_signature_test.dart` | 7 (6 declarations; one loops ×2) | 5 | `illustrativeMatchupSignature`, `MatchupExperience` |
| `test/research_build_test.dart` | 2 | 13 | `ResearchBuildTools` |
| `test/threshold_ladder_test.dart` | 3 (2 declarations; one loops ×2) | 11 | `GameFinding` |
| `test/game_spine_test.dart` | 2 | 4 | `GameFinding` |
| `test/homepage_test.dart` | 1 | 7 | `HomepagePreference` |
| `test/tactile_visual_test.dart` | 4 (the tactile golden loop) | 3 | `GameCard`, `MatchupRow` |
| `test/matchup_shape_test.dart` | 3 (2 declarations; one loops ×2) | 3 | `GameCard` |
| `test/matchup_rail_test.dart` | 6, plus the helpers `pumpRail` / `itemsOf` | 7 | `GamesSection` |

Only imports were removed from the kept files. In `game_spine_test.dart` that
includes `calibrated_gap.dart`, which was already unused before (a warning in
`analyze_before.txt`).

### 3. Members cut from files that stay

Each snippet is `quarantine/members/<original path>.<label>.dart`, headed with
its origin and original line range (numbers from before any cut this session).

| From | Symbols | Snippet label | Why stale |
| --- | --- | --- | --- |
| `lib/data.dart` | `sampleAnswer` | `sampleAnswer` | The composer's preview answer; the composer is quarantined. |
| `lib/features/explorer/explorer_card.dart` | `ExplorerLayout`, `ExplorerBody`, `ExplorerBodyState`, `_PathRevealClipper` | `ExplorerBody` | No page builds `ExplorerBody`. |
| `lib/features/explorer/explorer_controls.dart` | `ExplorerQuestions` | `ExplorerQuestions` | Built only by `ExplorerBodyState`. |
| `lib/features/explorer/explorer_companions.dart` | `frequencySentence` | `frequencySentence` | No caller. |
| `lib/features/explorer/explorer_companions.dart` | `ExplorerCompactComparison` | `ExplorerCompactComparison` | No caller. |
| `lib/features/explorer/explorer_motion.dart` | `ExplorerCompanionBorder` | `ExplorerCompanionBorder` | No caller. |
| `lib/features/explorer/finding_threshold_ladder.dart` | `FindingAlternateLines`, `_FindingAlternateLinesState` | `FindingAlternateLines` | Built only by the quarantined `GameFinding`. |
| `lib/features/guild/guild_widgets.dart` | `GuildOpenRow` | `GuildOpenRow` | No caller. |
| `lib/features/homepage/returning_home.dart` | `HeroMatchup`, `_HeroMatchupState`, `_ExpectedGame`, `_ExpectedGameState` | `HeroMatchup` | No page builds `HeroMatchup`; `_ExpectedGame` was built only by it. |
| `lib/features/markets/market_contract.dart` | `codedSpecies` | `codedSpecies` | No reader. |
| `lib/features/markets/market_rail_expansion.dart` | `MarketRailExpansion`, `_MarketRailExpansionState` | `MarketRailExpansion` | No caller (`MarketRailCurveChart` stays). |
| `lib/features/players/player_brief.dart` | `PlayerChanceCurve` | `PlayerChanceCurve` | No caller. |
| `lib/features/review/review_repository.dart` | `reviewContext` | `reviewContext` | No caller. |
| `lib/features/venue/game_weather_source.dart` | `GameWeatherSource.venueNow` and the private field `_known` it read | `GameWeatherSource.venueNow` | Called only by `ConditionsPanel`. `_schedule` now ends `return stadiums;` instead of `return _known = stadiums;` (same value; the snippet records the original line). |
| `lib/features/workspace/workspace_panels.dart` | `ConditionsPanel`, `_ConditionsPanelState`, `_WeatherShape`, `_WeatherShapeState` | `ConditionsPanel` | No page builds `ConditionsPanel`. The file now holds only its three `export … show` lines. |
| `lib/features/workspace/game_chat_sheet.dart` | `GameToolsBar.fullSpan` | `GameToolsBar.fullSpan` | No caller. |
| `lib/layout/adaptation.dart` | `EditorialInset` | `EditorialInset` | No caller. |
| `lib/layout/page_format.dart` | `QPageIntroduction` | `QPageIntroduction` | No caller. |
| `lib/theme/quantlay_action_tokens.dart` | `AskArchBorder` | `AskArchBorder` | Its own comment calls it the former arch, kept only "for any caller that names it"; none does. |
| `lib/theme/quantlay_carousel_theme.dart` | `QuantlayCarouselTheme.backgroundShadow` | same | No caller. |
| `lib/theme/quantlay_chart_theme.dart` | `QuantlayChartTheme.fanPadding` | same | No reader. |
| `lib/theme/quantlay_chart_theme.dart` | `QuantlayChartTheme.maximumViewportPlotHeight` | same | No reader. |
| `lib/theme/quantlay_colors.dart` | `QuantlayColors.warmSlate` | same | No reader. |
| `lib/theme/quantlay_colors.dart` | `QuantlayColors.dustyRose` | same | No reader. |
| `lib/theme/quantlay_colors.dart` | `claySociety`, `claySebastian`, `clayPoe`, `clayMeritage` (and their comment) | `QuantlayColors.clays` | The game tools bar plaster tones; no reader. |
| `lib/theme/quantlay_colors.dart` | `QuantlayColors.cappedScene` | same | No caller. |
| `lib/theme/quantlay_component_themes.dart` | `chatSheetShape`, `gameToolsBorder`, `toolsLean`, `composerLeanAmount`, `composerLean`, `gameToolsEdge`, `gameToolsShape`, `gameTool`, `gameToolLabelled` | `QuantlayComponentThemes.gameTools` | No caller outside the group. |
| `lib/theme/quantlay_matchup_shapes.dart` | `recipeVersion`, `selectionDuration` | `QuantlayMatchupShapes.recipeVersion` | No reader. |
| `lib/theme/quantlay_matchup_shapes.dart` | `QuantlayMatchupShapes.previewRadii` | same | No caller. |
| `lib/theme/quantlay_spacing.dart` | `QuantlaySpacing.proseMaxCharacters` | same | No reader. |
| `lib/theme/quantlay_surface_shapes.dart` | `WeatherBorder` | `WeatherBorder` | Used only by `_WeatherShapeState` in `ConditionsPanel`. |
| `lib/theme/quantlay_typography.dart` | `editorialStatement`, `mapMarker` | `QuantlayTypography.editorialStatement` | No caller. |
| `lib/theme/quantlay_typography.dart` | `QuantlayTypography.teamMark` | same | No caller. |
| `lib/widgets/artwork.dart` | `figmaAsset`, `_desktop`, `_mobile`, `OutcomeChart` | `OutcomeChart` | No caller of `OutcomeChart`; the rest served only it and `RangeGraphic`. |
| `lib/widgets/artwork.dart` | `RangeGraphic` | `RangeGraphic` | No caller (`Calibration` stays). |
| `lib/widgets/matchup_rail.dart` | `MatchupRailItem.marksFit` | same | No reader. |
| `lib/widgets/matchup_rail.dart` | `measureRailText` | `measureRailText` | No caller. |
| `lib/widgets/matchup_scene.dart` | `MatchupFieldFit.minReadableWidth` | same | No caller. |
| `lib/widgets/navigation.dart` | `QuantlayNavigation.trayGap` | same | No reader. |
| `lib/widgets/navigation.dart` | `QuantlayNavigation.barExtent` | same | No reader. |
| `lib/widgets/navigation.dart` | `QuantlayNavigation.trayBreakpoint` | same | No reader. |
| `lib/widgets/navigation.dart` | `showQuantlayNavigationDrawer`, `QuantlayNavigationDrawer`, `_DrawerDestinations`, `_DrawerDestinationsState` | `showQuantlayNavigationDrawer` | Nothing opens the drawer. |
| `lib/widgets/navigation_rule.dart` | `NavigationDrawerField`, `NavigationDrawerFieldPainter`, `_clearNavigationField` | `NavigationDrawerField` | Used only by the quarantined drawer. |
| `lib/widgets/quantlay_header.dart` | `quantlayGameRoute` | `quantlayGameRoute` | No caller. |

Imports the cuts left unused were removed. To restore a member, put these back too:

- `lib/features/explorer/explorer_card.dart`: `../../theme.dart`, `../venue/geo_map.dart`, `../venue/venue.dart`, `../venue/weather_widget.dart`, `explorer_controls.dart`, `outcome_distribution.dart`, `path_detail.dart`, `trajectory_view.dart`
- `lib/features/homepage/returning_home.dart`: `../../widgets/matchup_scene.dart`, `../workspace/workspace_data.dart`, `players_in_view.dart`, `home_analysis.dart`
- `lib/features/markets/market_rail_expansion.dart`: `package:flutter/services.dart`, `../../layout/spacing.dart`, `../explorer/explorer_bundle.dart`, `../explorer/explorer_controller.dart`, `game_market_rows.dart`, `market_question_label.dart`
- `lib/features/workspace/workspace_panels.dart`: `../../layout/spacing.dart`, `package:flutter/material.dart`, `../../theme.dart`, `../explorer/explorer_controller.dart`, `../explorer/explorer_bundle.dart`, `../venue/venue.dart`, `../venue/stadium_map.dart`, `../venue/game_horizon.dart`, `../venue/weather_surface.dart`, `../venue/game_weather_source.dart`, `workspace_panel.dart`
- `lib/theme/quantlay_component_themes.dart`: `quantlay_chat_theme.dart`, `quantlay_surface_shapes.dart`
- `lib/theme/quantlay_surface_shapes.dart`: `dart:math as math`
- `lib/theme/quantlay_typography.dart`: `quantlay_colors.dart`
- `lib/widgets/artwork.dart`: `dart:math as math`, `package:flutter_svg/flutter_svg.dart`
- `lib/widgets/navigation.dart`: `package:flutter/services.dart`, `edge_transition.dart`, `wordmark.dart`
- `lib/widgets/navigation_rule.dart`: `../theme.dart`

### Left in place on purpose

- `lib/features/state/*`: `PathWords.convergingValue`, `RunWords` (the whole
  class), and `SettlementWords.settledCount` / `linkingCount` /
  `couldNotLinkCount` have no reader yet. The state-words table was written
  on 2026-09-24 between 21:04 and 21:21 and is waiting to be wired in, so these are
  unfinished work, not stale code.
- `QuantlayChartTheme.frameInset` / `paperInset`: no reader, but they are
  `@Deprecated` constants kept on purpose for compatibility.
- `QuantlayGuidance.cardDelay`: no reader, but the whole `QuantlayGuidance`
  class is used only by tests (below), so it stays with its class.
- `ExplorerMotion.reveal`: an instance field, read by `trajectory_view.dart`
  but never set (always 1). Not a top-level or static member, so out of scope.

### Live code that only tests use (listed, not moved)

- `lib/features/venue/geo_map.dart`, `map_surface.dart`, `map_surface_stub.dart`,
  `map_surface_web.dart`, `weather_widget.dart`: no longer imported by app code
  (their only app user was `ExplorerBody`); `test/venue_test.dart` still imports them.
- `MatchupView` (`lib/features/matchup_signature/matchup_view.dart`): `matchup_signature_test`
- `combinedRailQuery`, `combinedRailResult` (`lib/features/explorer/game_outcome_model.dart`): `game_outcome_explorer_test`
- `CompactGameActions` (`lib/features/workspace/game_chat_sheet.dart`): `adaptation_test`
- `QCompact.heroHeight` (`lib/layout/compact_layout.dart`): `site_mechanics_test`
- `QuantlayGuidance`, `GuidanceWeight` (`lib/theme/quantlay_guidance.dart`): `population_typography_test`, `typography_contract_test`
- `QuantlayEnterTransition` (`lib/widgets/edge_transition.dart`): `motion_test`
- `QStateShape` (`lib/widgets/meaningful_shapes.dart`): `site_mechanics_test`
- `QSiteAction` (`lib/widgets/site_action.dart`): `site_mechanics_test`, `site_mechanics_specimen_test`
- `QTeamIdentityLabel` (`lib/widgets/team_identity_mark.dart`): `team_identity_theme_test`, `team_identity_specimen_test`


## Manifest — dead renderer bundles, 2026-09-28

Found while tracing the iPhone kills: every boot injected five renderer
scripts before Flutter, two of which nothing mounted any more.

| Was | Why it is here |
|---|---|
| `lib/features/venue/geo_map.dart`, `map_surface.dart`, `map_surface_stub.dart`, `map_surface_web.dart` | Imported only by each other since `ConditionsPanel` left (09-24 audit). `quantlayVenueMap.mount` had no caller. |
| `renderer/venue_map.js` | The Leaflet bundle's source; `scripts/build_explorer.mjs` no longer builds `web/explorer/venue_map.js`, and `web/index.html` no longer lists it. |
| `renderer/weather_bridge.tsx`, `weather.css`, `weather.generated.css` | The `quantlayWeather` Tool UI bridge's source; no Dart code mounted it since the 09-24 audit. `web/explorer/weather.js` is no longer built or listed. |

`web/explorer/LEAFLET-LICENSE.txt` is no longer copied. The three stale
browser cases in `tests/workspace.spec.mjs` that mounted `quantlayWeather` or
looked for the Leaflet map at page load were removed with them.

`test/venue_test.dart`'s three geo-map cases (`the fallback places markers…`, `the state handed to Leaflet…`, `the frame fits the markers…`) moved to `quarantine/test/venue_geo_map_test.dart` with the dead imports; the five venue and weather cases stay.
