# Team identity — shared theme coverage

The team-color board is implemented as an extension of the existing site theme. The site's `QuantlayColors`, published team pigments, logo assets, fonts and light/dark grounds remain authoritative. The reference board contributes the mechanics, not a replacement palette.

## Contract and consumers

| Requirement | Shared owner and actual use |
| --- | --- |
| Hold the club hue | `QuantlayTeamColorTheme.adapt` changes OKLCH lightness and chroma, preserving perceptual hue. Out-of-gamut colors reduce chroma at fixed hue rather than clipping RGB channels. |
| Adapt to the actual ground | `QTeamIdentityScope` resolves the surrounding Material/surface role; avatar wells pass their own ground. An embedded dark surface works even inside a light page. |
| Common color strength | Chroma is clamped to 0.07–0.14. The lightness target sits 0.40 away from the ground in OKLab, with a 3.2:1 minimum contrast guard. Achromatic pigments stay neutral; a chromatic published secondary is preferred for clubs such as Pittsburgh. |
| Small marks | `QTeamAvatar` uses a neutral ground and 2.4px identity ring. `QTeamIdentityBar` is 3px × 22px. `QTeamIdentityLabel` places that bar beside text. Sizes belong to the theme and can be overridden once. |
| Local collision handling | A scope names only the teams in its card. If the second mark is too close, its own published secondary is tried. LA/DEN resolves to Rams blue and Denver orange; Denver alone keeps navy. Filtering a mixed card re-evaluates the pair. `LA` and `LAR` share one identity. |
| No made-up fallback hue | If neither published pigment separates enough, the resolver reports `separated: false`; the visible name and original crest remain the identity cues. A neutral club is not assigned an invented hue. |
| No broad player tint | `PlayerPortraitColors` uses the site's neutral well and text roles. Large portraits carry only a short mark; small portraits/avatars carry a ring. Player lists, desktop reading cards, compact lead/list and the player sheet use these primitives. |
| Identity is not a statistic | Portrait probability arcs and player counts use the chart accent. `QWinChanceTrack` keeps one neutral probability track with small, pair-resolved identity caps. Team pigments do not fill the numerical spans. |
| Original images | Headshots and crest files are not recolored or replaced. Avatar images fit within their bounds; there is no color filter. |
| Inheritance | `QuantlayTheme.build(teamColor: …)` installs the policy and connects it to `QuantlayVisualLayers.identity`. `lib/design_system.dart` exports the primitives. A new player/name component uses the primitive and supplies a team code, not a palette or local color formula. |

The separate game-result spines and matchup artwork retain their established team-identity treatment. This change governs player identity and the numerical win track; it does not replace the requested result accordion with a new layout.

The color conversion follows the [CSS Color 4 OKLab model](https://www.w3.org/TR/css-color-4/#color-conversion-code). Hue is measured in that perceptual color space, not HSL degrees. A bounded cache avoids repeating the conversion during list scrolling. There are no added animation tickers or image downloads.

## Verification

Run `npm run verify:team-identity`. The [receipt](team-identity-verification.json) records source hashes, analyzer output and the exact test commands. Its scope is this policy and its consumers, not the whole repository suite.

- **21 focused checks passed:** color conversion reference values, all 32 clubs on four surface roles in both themes, pair fallback and filtering, theme overrides, embedded dark surfaces, actual player panels at 390 and 1440, original images, separate probability ink, player-sheet navigation and existing hero-player behavior.
- **256 team/theme/surface combinations:** minimum measured mark contrast **3.9556:1**, maximum perceptual hue drift **0.000023°**, maximum chroma **0.14000003** (floating-point tolerance). Raw measurements are in [the matrix](team-identity-matrix.json).
- Scoped static analysis passed. A production web build completed in `build/team-identity-check`; it was not deployed.
- Actual Flutter widgets rendered with the bundled Newsreader, Archivo and IBM Plex Mono fonts: [mobile light](team-identity-specimens/team-identity-390-light.png), [mobile dark](team-identity-specimens/team-identity-390-dark.png), [desktop light](team-identity-specimens/team-identity-1440-light.png), [desktop dark](team-identity-specimens/team-identity-1440-dark.png). These are component sheets, not claims that all specimens fit in one phone viewport.

A separate broader run had 47 passes and five failures: the old 800px desktop-player assertion, the recorded-roster versus saved-line count assertion, a plot-padding assertion against the newer unpadded plot frame, an inline font-weight audit in `time_question_view.dart`, and Baltimore's existing plaster contrast check (3.902 versus 4.0). Those failures are not counted as passes in the focused receipt. The player components' current phone/desktop behavior is independently checked by the new contract tests.
