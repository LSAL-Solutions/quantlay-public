# Shared site mechanics — implementation and verification

The five supplied boards are supported by the shared theme and reusable Flutter components. The site still owns its colors. This work introduces geometry, interaction, accessibility, measured scrolling and semantic color roles; it does not import the reference boards’ hex values or replace the site’s light/dark ColorScheme.

The later [team identity policy](team-identity-coverage.md) extends these roles with hue-preserving marks and local collision handling. Its receipt records the current identity consumers separately from this earlier mechanics run.

## Verification receipt

Run `npm run verify:mechanics` from the repository root. It runs the scoped analyzer, 77 Flutter checks and two renderer checks, then records the source fingerprints and specimen hashes in [the machine-readable receipt](site-mechanics-verification.json). It fails if any checked source changes during the run. The full logs are [analyzer](site-mechanics-analyzer.log), [Flutter contracts](site-mechanics-contracts.log) and [web renderer](site-mechanics-renderer.log).

The Flutter checks include the shared mechanics contracts, real-widget specimens, palette/contrast, existing carousel and scroll behavior, every weather palette, shared typography inheritance, market probability rendering and the week-results accordion. Geometry is tested on both axes, with touch, mouse, keyboard, RTL, controlled selection and reduced motion. The renderer checks mount the real market-chart renderer and inspect the light/dark marker geometry.

Four specimens render the actual widgets with the bundled Newsreader, Archivo and IBM Plex Mono fonts, rather than mock HTML: [mobile light](site-mechanics-specimens/mechanics-390-light.png), [mobile dark](site-mechanics-specimens/mechanics-390-dark.png), [desktop light](site-mechanics-specimens/mechanics-1440-light.png), [desktop dark](site-mechanics-specimens/mechanics-1440-dark.png). They use explicitly labeled specimen data. The mobile specimen is a component sheet, not a claim that all five boards fit on one phone screen.

## One inheritance boundary

[`QuantlayTheme.build`](../../lib/theme/quantlay_theme.dart) installs all five policies alongside the existing typography, spacing, surfaces and component themes. [`lib/design_system.dart`](../../lib/design_system.dart) exports the shared entry points. The application already installs `QuantlayScrollBehavior` and now keeps `QActionExperienceScope` above the router, so route changes do not reset action familiarity.

| Concern | Theme owner | Components that inherit it |
| --- | --- | --- |
| Carousel layout and interaction | `QuantlayCarouselTheme.mechanics` | `QCarousel`, `QCarouselSurface`, `QCarouselPeek` |
| Words, glyphs and minimum targets | `QuantlayActionLanguage` | `QSiteAction`; optional completed-use history from `QActionExperienceScope` |
| Safe expressive geometry | `QuantlayShapeLibrary` | `QPlotFrame`, `QIdentityMark`, `QStateShape`, `QShapeBudget` |
| Measured scroll boundaries | `QuantlayScrollTheme` | Global `QuantlayScrollBehavior`, `QScrollPolicy`, `QScrollField`; compact hero peek budget |
| Meaning of color and stroke | `QuantlayVisualLayers` | `QuantlayChartTheme`, `QuantlayRenderPalette`, `QWinChanceTrack`, scene saturation policy and shared live pip |
| Text and spacing | Existing `QuantlayTypeTokens`, `QuantlaySpacing` | All components above use the shared named roles; no new font family or component-owned scale |

A new component chooses its semantic primitive, not a private set of dimensions or colors. For example, a new carousel item only supplies its label, content and callback; the rail supplies axis, selected state, snap, radius, gap, partial visibility and focus treatment. A plain Flutter `Text` or Material control inherits the base theme. An arbitrary custom-painted widget cannot infer that a number is a count, an icon is a product-specific action, or a group is a carousel: use these primitives for those meanings.

## Carousel coverage

| Board requirement | Shared implementation and verification |
| --- | --- |
| Hero, centre hero, uncontained, multi-aspect | `QCarouselLayout` supports all four on both axes. Eight layout/axis cases verify one selected item and keyboard movement. Content-sized rails accept explicit extents. |
| Proportional radius | `radius = clamp(6, extent × .12, 28)`. Horizontal width and vertical height use the same law. Tests cover 150, 110, 76, 48 and 28 pixels. |
| Rest, hover and focus | Rest has no edge or shadow. Mouse hover adds four to the radius and a two-pixel edge. Keyboard focus adds a two-pixel offset ring; touch gets that feedback on press and activates on release. No scale transform or neighbor movement. |
| Selected leading arch | One selected item per rail, single expressive corner of 26 pixels at the reading origin; RTL moves the horizontal origin. Controlled selection stays synchronized. Colors come from the site’s existing surface/ink pair. |
| One spring | Shape, fill and edge share the 180 ms critically damped curve. Reduced motion settles immediately. Dragging holds the outline while scroll follows the gesture. |
| Leading-edge snap and keyboard | Release snaps after scrolling becomes idle, avoiding Flutter cancelling the snap. Arrow keys move one item, Shift moves a visible group, and the selected item is revealed. Native and content-sized rails use the same policy. |
| Real gaps and focus clearance | The lazy Flutter carousel builder bypasses its normal item padding. The shared wrapper explicitly supplies it. Both axes have measured tests proving that a theme gap override reaches the rendered gap. |
| Shrinking and peek | Below 96 pixels the full label gives way to the optional concise preview; below 40 the sliver has no content. Native trailing items are measured against the viewport and reflow into a rounded peek instead of clipping the text. |
| Touch target | Full item slots retain at least 44 logical pixels, including a visibly narrower 28-pixel sliver. At the viewport edge, only the visible portion can physically be tapped; scrolling reveals the full target. |
| Mobile | Horizontal rails default to uncontained below 768 pixels and reserve at least a 16-pixel entrance for the next item. Vertical rails target three and a half rows; the 44-pixel target takes priority in a shorter viewport. |
| Unavailable | Activation is disabled, label strength is 60%, the quiet site surface is used, and the accessibility hint retains the supplied reason. |
| Live | A named live state and pip use the site’s attention role. The pip is the only repeating rail animation and stops under reduced motion, disabled tickers or disposal. |

The retained result spines still use their specialized forecast split, winner/loser treatment and settlement tick. They remain uniform team identity panels, rather than adopting player masks. Existing week-results checks cover fixed accordion geometry, first-card opening, shared resting width and honest unlinked finals.

## Words and icons coverage

`QSiteAction` resolves the verb from `QuantlayActionLanguage`. Close, back, forward, search, expand, settings, menu and external navigation may be icon-only, always with a tooltip and an explicit screen-reader button name. Product actions start with words: Ask, Builds, Saved, Pin this path, Add to build, Save to Field Book, How to read this and Explore this game. A trailing arrow means navigation; expansion uses a chevron.

Counts and navigation destinations always retain their visible labels. An optional repeated desktop action may become a glyph after three completed uses, keeping its tooltip and semantics. Mobile, rare actions, destinations and controls carrying counts never take that shortcut. Familiarity changes on an action, not a timer. Contract tests exercise repeated taps, mobile preservation, count/denominator semantics, custom labels and disabled universal controls.

The desktop conversation dock now uses the shared named Builds/Saved actions. The compact shell keeps ownership of its existing labeled mobile navigation; this does not reintroduce the removed second mobile tools bar.

## Shape coverage

| Board requirement | Shared implementation and verification |
| --- | --- |
| Shapes around data, never cutting it | `QPlotFrame` paints rectangle, arch or fan behind a safe rectangular child. It uses no silhouette clip. Tests check every safe plot corner for multiple shapes/sizes; chart axes and tails stay inside the plotting rectangle. |
| Identity without a photo | `QIdentityMark` uses a deterministic cookie/clover family from the player’s role, with initials and a spoken name. `PlayerPortrait` uses it only when no photo is available; original photos are not masked. Workspace player rows and game briefs pass the position. |
| State morphs | `QStateShape` provides pill-to-arch, dot-to-sun and square-to-cookie at a fixed footprint. The state drives one shared curve; no idle timer. Tests verify transition, settled idleness and reduced motion. |
| Budget | `QShapeBudget` allows at most the two families, container and identity. A page may narrow that budget. Disallowed shapes fall back to a rectangle/circle without hiding content. Team panels keep their existing uniform silhouette. |

## Scroll coverage

Normal scrollables inherit `QuantlayScrollBehavior` automatically. The behavior identifies page, bounded panel and horizontal rail regions. `QScrollPolicy(kind: QScrollKind.sheet)` supplies explicit sheet intent; `custom` is reserved for a component that already owns its measured boundary, such as the carousel peek. Scrollbars, native keyboard scrolling and content semantics remain in place.

| Board requirement | Shared implementation and verification |
| --- | --- |
| Sag says how much remains | `QScrollField` reads real `ScrollMetrics`; sag falls with remaining distance and becomes flat with an end node. There is no fake scroll progress or idle animation. |
| Tail and sideways continuation | Tail lines run beyond the boundary until they converge at the actual end. Horizontal fields read in the correct text direction. Painter checks cover both directions and all expressions. |
| Wavefronts and node rail | `sections` and `nodes` require actual section `GlobalKey`s. Counts, current section and sections ahead come from their measured offsets; pixel length is never converted into an invented section count. |
| Elastic field, fixed page | Only the field stretches on overscroll, capped by the theme; release is 260 ms. Tests keep the content rectangle unchanged and check immediate reduced-motion release. |
| Text stays readable | The field occupies its own reserved strip outside the readable viewport. It does not lay lines over axis labels, captions or controls. Intrinsic popups and non-scrollable physics are preserved. |
| Compact page | The earlier mobile contract remains: the page uses a 20-pixel next-section peek instead of a decorative page field. That value now comes from the scroll theme and feeds the shared hero-height calculation. Mobile panels/rails still receive their own measured boundaries. |

## Color-layer mechanics, using the site palette

[`QuantlayVisualLayers`](../../lib/theme/quantlay_visual_layers.dart) derives its inks from the existing ColorScheme, semantic colors and surfaces. `quantlay_colors.dart` is unchanged by this work and is fingerprinted in the receipt. All original site light/dark color values remain authoritative.

| Role or rule | Inherited behavior |
| --- | --- |
| Ground and surfaces | Existing ground, band, sheet and well ranks remain neutral site surfaces. `QSurface` still handles nested surface rank. |
| Scene | Existing weather/time ramps retain their site values and appearance behavior. The common saturation cap is the site’s 0.26, and existing scene contrast checks cover each weather state. The board’s fixed dark scene palette was not copied. |
| Context, lit, pinned | One neutral context hue, the site’s selected-population accent, and the neutral answer ink. Hover uses opacity/stroke changes, never an additional hue. Flutter and the web renderer consume the same resolved palette. |
| Opacity ladder | Dark: 0.18 / 0.36 / 0.55 / 0.90 / 1.00; light: 0.28 / 0.45 / 0.70 / 0.90 / 1.00 for context, hovered context, lit, hovered lit, pinned. Stroke widths are 1 / 1 / 1 / 1.6 / 2. |
| Identity | `QWinChanceTrack` keeps the win/tie proportions on one neutral track, with four-pixel team caps. The later team identity policy adapts their lightness/chroma while preserving the club hue. Visible numbers and spoken population preserve the reading without color. The featured-game win track now uses it. |
| Selection and answer | Selection uses the existing strongest site contrast pair; selected population data uses its accent. The large explorer count uses neutral answer ink. Chosen question chips and their renderer read the same inherited layer policy. |
| Live/refusal | The existing attention role is reserved for these meanings; a new rail does not invent a red or reuse the population accent for a live pip. |
| Market marker | The marker is a neutral hollow outline on light and a neutral filled mark on dark, preserving contrast without changing its measured position or count bins. Both Flutter and the actual web renderer are tested. |
| Contrast and greyscale | Selection labels and answer text meet 4.5:1 in both site schemes. Scene text is tested across its real ramp. Counts, split seams, outlines, labels and selection semantics remain independent cues. Heading weights do not change with appearance. |
| Three chromatic families | The policy identifies only lit data, identity and live/refusal as chromatic meanings. It supplies the budget and role mapping; it does not attempt image analysis of arbitrary custom artwork or count colors in photographs. |

Custom theme overrides are exercised in tests: a changed layer policy reaches new question chips, the renderer and win track; a changed carousel policy reaches new rails; a changed scroll policy reaches new bounded panels and the compact peek budget. These are inheritance tests, not only assertions about default constants.

## Existing typography contract

The complete role matrix and font evidence are in [shared typography verification](typography-coverage.md). It covers all eleven board roles plus the explicit scene/compact/data variants: 33 named roles across light/dark and 390/768/1440 widths, and all 15 Material TextTheme slots. Newsreader is editorial, Archivo is interface, and IBM Plex Mono is data. This delivery reruns the typography and inherited-family contracts alongside the new mechanics checks.

## Validation limits

An additional broader integration run passed 37 tests and failed two older layout assertions, recorded in [the full log](site-mechanics-additional-layout.log). `conversation_dock_test.dart` expects the removed duplicate mobile tools bar; `player_cards_test.dart` expects six earlier player-card widgets where the compact layout now uses rows. These are not silently reported as passes, and this report does not claim the entire application suite is green.

The specimens and gesture tests are Flutter rendering tests; they are not a physical iPhone performance audit. No deployment was performed. The release-build result is recorded separately in [the build receipt](site-mechanics-build.json).
