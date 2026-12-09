# Shared typography verification

All 11 typography roles on the supplied board are covered. The shared theme resolves 35 named roles in each of six combinations: light/dark × 390/768/1440 pixels. All 15 Material TextTheme slots are mapped, and new unstyled text, buttons, lists, tables and dialogs inherit the same family and role system.

## Verification

- The typography contract, inherited-family, population-behavior and specimen tests pass. They check the board's sizes, line heights, families, weights, variable axes, tabular/lining figures, Material inheritance, responsive resolution, and absence of component-owned font settings.
- The source audit covers 471 Dart files. Product code has no local font size, family, weight, tracking, features or variation-axis assignments outside the theme. Geometry and color overrides remain permitted.
- Exactly two text families are registered: Newsreader and Archivo (owner 2026-10-17: two typefaces at most). Archivo replaces Roboto Flex as requested and sets every number. Bundled icon glyphs and SVG brand artwork are separate from text typography.
- Both variable faces receive an explicit weight. This matters for Archivo: its font file's default axis is 600, so regular body text must explicitly request 400. The editorial helper no longer resets heading weights to 400.
- Numbers and countdowns use Archivo's tabular, lining figures, so a count keeps its width without a fixed-width face. Every role's size is a step of QTypeScale (12, 14, 16, 20, 24, 32, 44); only the scene's art keeps sizes set to its band. Guidance preserves headers, prose, captions and data. Its existing control-label treatment remains separate; population controls always resolve their axes from the count.
- Chat, weather and map HTML surfaces receive these same resolved roles from Flutter, including accessibility text scaling. Fonts are registered once on the document for Safari/shadow-root support.

## Population-weight board: verified shared behavior

The current work is local only. Deployment is held at the user’s request.

| Requirement | Shared implementation | Evidence |
| --- | --- | --- |
| One factual input for both axes | `QuantlayPopulationType`: p = count / total; weight = 200 + 600p; width = 78 + 40p | Six boundary/reference counts × two label roles × light/dark × mobile/desktop in [population matrix](population-type-matrix.json) |
| Readable floor and ceiling | Weight 200–800, width 78–118; invalid/missing counts use the ordinary label role | Boundary, invalid denominator and non-finite input tests |
| Common controls inherit | `QAction` and `QChip` accept count/total; `QPopulationLabel` renders the exact count with `QPopulationText` | A custom theme policy reaches new actions, chips and statements; real question menus tested at 320/390/1440 |
| Exact number stays visible | Grouped tabular-figure count beside the label; denominator in semantics and optionally visible | No count interpolation; accessibility denominator assertion |
| Stable geometry | Reserve the widest label and the denominator’s digit width | A 487 → 6,636 update keeps the chip and its adjacent control in place |
| Running follows measured work | `QPopulationProgress` uses reported completed/total for fill and label | Count stays at 1,475 while idle; 8,192 reaches Done and stops |
| Motion on state change | Shared 400 ms easing; first render is already at the supplied value | Intermediate and final axes checked; eight idle seconds cause no new type frames |
| Reduced motion | Changes settle immediately, including accessible-navigation mode | Reduced-motion widget test; enlarged mobile text wraps without overflow |
| Static fallback | Ordinary 400/700 weight accompanies the variable axes; same size/leading and reserved footprint | Explicit fallback-mode style checks; bundled Archivo axes inspected from the actual file |
| Header exception | Page/section/card/matchup headings keep their shared Newsreader roles; no forecast weight applied | Fixed-role and inheritance tests; specimens retain the same heading |
| Body text fixed | Prose, captions, metadata and tabular numbers do not inherit population width | Full role-map equality before/after changing the share; guide retains these roles |
| Existing selection/shape meaning | Selection still uses the existing fill and action geometry; population typography adds no color | Selected and unselected controls share identical count-derived axes |

The header example on the weight board is intentionally excluded, as requested. Counts keep tabular figures instead of stretching columns; the label carries the share. Existing retrospective settlement emphasis is a separate named treatment and was not redefined as a forecast probability.

Visual specimens use the real shared Flutter widgets and bundled fonts: [desktop light](typography-specimens/population-1280-light.png), [desktop dark](typography-specimens/population-1280-dark.png), [mobile light](typography-specimens/population-390-light.png), [mobile dark](typography-specimens/population-390-dark.png).

To add a matching control, use `QChip('Denver wins', count: count, total: total, onTap: ...)` or the corresponding `QAction` arguments. For a standalone factual read use `QPopulationLabel`; for measured work use `QPopulationProgress`. These components resolve the policy from `context.qlType.population`, so a theme change reaches them all. Raw `QPopulationText` is for layouts which already display the exact count beside or below it.

## Role matrix

Size is in logical pixels; the second value is the line-height multiplier. The compact boundary is below 768 pixels. Heading weight 600 is the shared semibold editorial treatment; scene identity retains its separate 500 treatment.

| Role | Family | Desktop size / leading | Mobile size / leading | Weight | Tracking |
| --- | --- | --- | --- | --- | --- |
| displayLarge | Newsreader | 44 / 1.05 | 32 / 1.1 | 500 | 0 |
| displayMedium | Newsreader | 32 / 1.1 | 24 / 1.16 | 500 | 0 |
| headline | Newsreader | 24 / 1.15 | 24 / 1.15 | 400 | 0 |
| sceneIdentity | Newsreader | 38 / 1.05 | 38 / 1.05 | 500 | 0 |
| sceneCompactIdentity | Newsreader | 17 / 1.1 | 17 / 1.1 | 500 | 0 |
| sceneBadge | Archivo | 9 / 1.2 | 9 / 1.2 | 600 | 1.2 |
| scenePlace | Archivo | 12 / 1.2 | 12 / 1.2 | 500 | 1 |
| sceneDate | Archivo | 11 / 1.3 | 11 / 1.3 | 400 | 0.4 |
| sceneConditions | Archivo | 10 / 1.3 | 10 / 1.3 | 400 | 0.4 |
| finding | Archivo | 20 / 1.35 | 20 / 1.35 | 500 | 0 |
| bodyLarge | Archivo | 16 / 1.5 | 16 / 1.5 | 400 | 0 |
| read | Archivo | 16 / 1.62 | 16 / 1.62 | 400 | 0 |
| body | Archivo | 14 / 1.5 | 14 / 1.5 | 400 | 0 |
| caption | Archivo | 12 / 1.5 | 12 / 1.5 | 400 | 0 |
| label | Archivo | 14 / 1.43 | 14 / 1.43 | 500 | 0 |
| labelSelected | Archivo | 14 / 1.43 | 14 / 1.43 | 700 | 0 |
| labelMedium | Archivo | 12 / 1.33 | 12 / 1.33 | 500 | 0 |
| titleLarge | Newsreader | 24 / 1.2 | 24 / 1.2 | 400 | 0 |
| kicker | Archivo | 12 / 1.33 | 12 / 1.33 | 600 | 0 |
| metadata | Archivo | 12 / 1.33 | 12 / 1.33 | 400 | 0 |
| dataLarge | Archivo | 44 / 1 | 44 / 1 | 500 | 0 |
| dataMedium | Archivo | 24 / 1.15 | 24 / 1.15 | 500 | 0 |
| score | Archivo | 16 / 1.3 | 16 / 1.3 | 600 | 0 |
| data | Archivo | 14 / 1.3 | 14 / 1.3 | 400 | 0 |
| bodyEmphasis | Archivo | 16 / 1.5 | 16 / 1.5 | 500 | 0 |
| navigationSelected | Archivo | 16 / 1.5 | 16 / 1.5 | 600 | 0 |
| dataStrong | Archivo | 14 / 1.3 | 14 / 1.3 | 600 | 0 |
| dataCompact | Archivo | 12 / 1.3 | 12 / 1.3 | 400 | 0 |
| teamAbbreviation | Archivo | 12 / 1.2 | 12 / 1.2 | 600 | 0.4 |
| compactTitle | Newsreader | 32 / 1.1 | 32 / 1.1 | 500 | 0 |
| compactHeadline | Newsreader | 24 / 1.16 | 24 / 1.16 | 500 | 0 |
| compactBody | Archivo | 16 / 1.5 | 16 / 1.5 | 400 | 0 |
| compactMeta | Archivo | 12 / 1.3 | 12 / 1.3 | 400 | 0 |
| compactNumber | Archivo | 20 / 1.2 | 20 / 1.2 | 600 | 0 |
| collapsedTitle | Newsreader | 16 / 1.2 | 16 / 1.2 | 500 | 0 |

The board names map as follows: display-l → displayLarge; display-m → displayMedium; headline → headline; finding → finding; body-l → bodyLarge; body → body; caption → caption; label → label; kicker → kicker; data-xl → dataLarge; data → data.

Additional roles are explicit extensions of the same theme: scene identity and small scene metadata; reading prose; multiline labels; emphasized navigation and selected labels; dense/strong data; team abbreviations; compact hero/header/body/metadata/count; and the collapsed mobile title. They do not create a new font family or an untracked component scale.

## Inheritance and intentional treatments

QuantlayTypographyScope resolves the viewport once above the router. QuantlayComponentThemes applies the resulting scale to Material controls. Components request context.qlType or the equivalent TextTheme role; appearance changes may replace color but may not introduce a new font size or weight. Compact helpers delegate to these named tokens.

Theme-owned treatments are retained for population labels (using the common policy), retrospective settlement labels, logo artwork, map symbols, one-time code entry, and numeric counterparts of editorial values. These are named methods in quantlay_typography.dart and quantlay_type_tokens.dart. Their parameters describe data or artwork geometry; they are not local CSS/Dart font overrides. Icons use the existing icon system, not a third prose face.

Prose measure uses the existing shared 68-character spacing constraint. Reader text scaling remains enabled. At enlarged accessibility sizes content may grow vertically rather than shrinking the requested type.

## Repeatable evidence

Run `node scripts/verify_typography.mjs`. This regenerates this report, [the complete light/dark token matrix](typography-token-matrix.json), and [the actual font metadata plus component usage inventory](typography-font-audit.json). The matrix is emitted by the tests, not copied from this document.

Font provenance: [Archivo upstream distribution](https://github.com/google/fonts/tree/main/ofl/archivo). Its OFL license remains bundled. SHA-256 values and actual axis/weight metadata are recorded in the font audit.
