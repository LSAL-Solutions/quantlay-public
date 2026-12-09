# Game of the week header and Ask pill — local verification

Verified 24 September 2026 at `http://localhost:5180`.

The Game of the week header measures the venue, conditions and stage controls at the current width and text scale. Its body begins immediately below that measured scene. All stage labels share one opening extent, so choosing a stage does not move the chart. Only `GameHeroCard` supplies the new optional `BoundedHeroHeader.restingExtent`; the Games reader retains its existing header budget.

The collapsed Ask pill uses `QuantlayChatTheme.pill`, a fixed tone below the site's surface ladder. Its hairline, quiet scope ink and clay action ink are theme roles. Both text roles meet 4.5:1 against the pill. It has zero elevation and no shadow, surface tint, blur or visible collapsed scrim. The wording is “LA at DEN”. The open conversation retains the restored panel, composer and header controls.

Verification:

- 12 focused tests passed: header content bounds, 200% text, pin/restore behavior; chat palette contrast, no-shadow treatment, light/dark desktop/phone component layouts; partial-context drafts and submission boundaries; retained conversation and keyboard controls.
- Five existing weather-scene tests also passed without changes to the shared scene defaults.
- Scoped Dart analysis passed.
- Light and dark desktop browser checks: the pill stays in the same screen position after scrolling, opens chat, and retains Builds and Saved controls. No browser page errors. [Browser receipt](ask-pill/browser-check.json).
- [Light header and pill](ask-pill/light-hero.png), [dark pill over page cards](ask-pill/dark-scrolled.png).

The older Games viewport tests still reference removed controls, layout keys and portrait color expectations; those unrelated failures were not changed as part of this request. Graph and timeline work was excluded at the user's direction. These changes are local; no production deployment was performed.
