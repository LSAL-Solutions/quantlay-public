import {readFileSync, writeFileSync, mkdirSync, readdirSync, existsSync} from 'node:fs';
import {join, relative} from 'node:path';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';

const root = process.cwd(), out = join(root, 'docs/evidence');
mkdirSync(out, {recursive: true});
const matrixPath = join(out, 'typography-token-matrix.json');
const populationPath = join(out, 'population-type-matrix.json');
const tests = spawnSync('node', ['scripts/flutter.mjs', 'test', 'test/typography_contract_test.dart', 'test/inherited_families_test.dart', 'test/population_typography_test.dart', 'test/population_specimen_test.dart', '--reporter', 'expanded'], {
  stdio: 'inherit', env: {...process.env, QUANTLAY_TYPE_EVIDENCE: matrixPath, QUANTLAY_POPULATION_EVIDENCE: populationPath, QUANTLAY_POPULATION_SPECIMENS: join(out, 'typography-specimens')},
});
if (tests.status !== 0) process.exit(tests.status ?? 1);
const matrix = JSON.parse(readFileSync(matrixPath));
const fontFiles = ['Newsreader.ttf', 'Archivo.ttf'];
const fonts = fontFiles.map(name => {
  const b = readFileSync(join(root, 'assets/fonts', name)), tables = {};
  for (let i = 0; i < b.readUInt16BE(4); i++) {
    const p = 12 + i * 16; tables[b.toString('ascii', p, p + 4)] = b.readUInt32BE(p + 8);
  }
  const axes = {}, f = tables.fvar;
  if (f !== undefined) for (let i = 0; i < b.readUInt16BE(f + 8); i++) {
    const p = f + b.readUInt16BE(f + 4) + i * b.readUInt16BE(f + 10);
    axes[b.toString('ascii', p, p + 4)] = [4, 8, 12].map(offset => b.readInt32BE(p + offset) / 65536);
  }
  return {name, weight: b.readUInt16BE(tables['OS/2'] + 4), axes, sha256: createHash('sha256').update(b).digest('hex')};
});
const families = [...readFileSync('pubspec.yaml', 'utf8').matchAll(/- family: (.+)/g)].map(m => m[1]);
if (families.join() !== ['Newsreader', 'Archivo'].join()) throw Error('Registered font families drifted');
function files(path) {return readdirSync(path, {withFileTypes:true}).flatMap(e => e.isDirectory() ? files(join(path,e.name)) : [join(path,e.name)]);}
const sources = files('lib').filter(f => f.endsWith('.dart')), usage = {};
for (const file of sources.filter(f => !f.startsWith('lib/theme/'))) {
  const source = readFileSync(file, 'utf8');
  for (const m of source.matchAll(/(?:qlType|qlText|textTheme)\.(\w+)/g)) {
    (usage[m[0]] ??= new Set()).add(file);
  }
}
const audit = {families, fonts, scannedDartFiles: sources.length, usage: Object.fromEntries(Object.entries(usage).map(([k,v]) => [k,[...v].sort()]))};
writeFileSync(join(out, 'typography-font-audit.json'), JSON.stringify(audit, null, 2)+'\n');
const desktop = matrix.filter(r => r.appearance === 'light' && r.width === 1440);
const mobile = matrix.filter(r => r.appearance === 'light' && r.width === 390);
const table = desktop.map(d => {
  const m = mobile.find(r => r.role === d.role);
  return `| ${d.role} | ${d.family} | ${d.size} / ${d.height} | ${m.size} / ${m.height} | ${d.weight} | ${d.tracking} |`;
}).join('\n');
const report = `# Shared typography verification

All 11 typography roles on the supplied board are covered. The shared theme resolves ${desktop.length} named roles in each of six combinations: light/dark × 390/768/1440 pixels. All 15 Material TextTheme slots are mapped, and new unstyled text, buttons, lists, tables and dialogs inherit the same family and role system.

## Verification

- The typography contract, inherited-family, population-behavior and specimen tests pass. They check the board's sizes, line heights, families, weights, variable axes, tabular/lining figures, Material inheritance, responsive resolution, and absence of component-owned font settings.
- The source audit covers ${sources.length} Dart files. Product code has no local font size, family, weight, tracking, features or variation-axis assignments outside the theme. Geometry and color overrides remain permitted.
- Exactly two text families are registered: Newsreader and Archivo (owner 2026-10-17: two typefaces at most). Archivo replaces Roboto Flex as requested and sets every number. Bundled icon glyphs and SVG brand artwork are separate from text typography.
- Both variable faces receive an explicit weight. This matters for Archivo: its font file's default axis is 600, so regular body text must explicitly request 400. The editorial helper no longer resets heading weights to 400.
- Numbers and countdowns use Archivo's tabular, lining figures, so a count keeps its width without a fixed-width face. Every role's size is a step of QTypeScale (12, 14, 16, 20, 24, 32, 44); only the scene's art keeps sizes set to its band. Guidance preserves headers, prose, captions and data. Its existing control-label treatment remains separate; population controls always resolve their axes from the count.
- Chat, weather and map HTML surfaces receive these same resolved roles from Flutter, including accessibility text scaling. Fonts are registered once on the document for Safari/shadow-root support.

## Population-weight board: verified shared behavior

The current work is local only. Deployment is held at the user’s request.

| Requirement | Shared implementation | Evidence |
| --- | --- | --- |
| One factual input for both axes | \`QuantlayPopulationType\`: p = count / total; weight = 200 + 600p; width = 78 + 40p | Six boundary/reference counts × two label roles × light/dark × mobile/desktop in [population matrix](population-type-matrix.json) |
| Readable floor and ceiling | Weight 200–800, width 78–118; invalid/missing counts use the ordinary label role | Boundary, invalid denominator and non-finite input tests |
| Common controls inherit | \`QAction\` and \`QChip\` accept count/total; \`QPopulationLabel\` renders the exact count with \`QPopulationText\` | A custom theme policy reaches new actions, chips and statements; real question menus tested at 320/390/1440 |
| Exact number stays visible | Grouped tabular-figure count beside the label; denominator in semantics and optionally visible | No count interpolation; accessibility denominator assertion |
| Stable geometry | Reserve the widest label and the denominator’s digit width | A 487 → 6,636 update keeps the chip and its adjacent control in place |
| Running follows measured work | \`QPopulationProgress\` uses reported completed/total for fill and label | Count stays at 1,475 while idle; 8,192 reaches Done and stops |
| Motion on state change | Shared 400 ms easing; first render is already at the supplied value | Intermediate and final axes checked; eight idle seconds cause no new type frames |
| Reduced motion | Changes settle immediately, including accessible-navigation mode | Reduced-motion widget test; enlarged mobile text wraps without overflow |
| Static fallback | Ordinary 400/700 weight accompanies the variable axes; same size/leading and reserved footprint | Explicit fallback-mode style checks; bundled Archivo axes inspected from the actual file |
| Header exception | Page/section/card/matchup headings keep their shared Newsreader roles; no forecast weight applied | Fixed-role and inheritance tests; specimens retain the same heading |
| Body text fixed | Prose, captions, metadata and tabular numbers do not inherit population width | Full role-map equality before/after changing the share; guide retains these roles |
| Existing selection/shape meaning | Selection still uses the existing fill and action geometry; population typography adds no color | Selected and unselected controls share identical count-derived axes |

The header example on the weight board is intentionally excluded, as requested. Counts keep tabular figures instead of stretching columns; the label carries the share. Existing retrospective settlement emphasis is a separate named treatment and was not redefined as a forecast probability.

Visual specimens use the real shared Flutter widgets and bundled fonts: [desktop light](typography-specimens/population-1280-light.png), [desktop dark](typography-specimens/population-1280-dark.png), [mobile light](typography-specimens/population-390-light.png), [mobile dark](typography-specimens/population-390-dark.png).

To add a matching control, use \`QChip('Denver wins', count: count, total: total, onTap: ...)\` or the corresponding \`QAction\` arguments. For a standalone factual read use \`QPopulationLabel\`; for measured work use \`QPopulationProgress\`. These components resolve the policy from \`context.qlType.population\`, so a theme change reaches them all. Raw \`QPopulationText\` is for layouts which already display the exact count beside or below it.

## Role matrix

Size is in logical pixels; the second value is the line-height multiplier. The compact boundary is below 768 pixels. Heading weight 600 is the shared semibold editorial treatment; scene identity retains its separate 500 treatment.

| Role | Family | Desktop size / leading | Mobile size / leading | Weight | Tracking |
| --- | --- | --- | --- | --- | --- |
${table}

The board names map as follows: display-l → displayLarge; display-m → displayMedium; headline → headline; finding → finding; body-l → bodyLarge; body → body; caption → caption; label → label; kicker → kicker; data-xl → dataLarge; data → data.

Additional roles are explicit extensions of the same theme: scene identity and small scene metadata; reading prose; multiline labels; emphasized navigation and selected labels; dense/strong data; team abbreviations; compact hero/header/body/metadata/count; and the collapsed mobile title. They do not create a new font family or an untracked component scale.

## Inheritance and intentional treatments

QuantlayTypographyScope resolves the viewport once above the router. QuantlayComponentThemes applies the resulting scale to Material controls. Components request context.qlType or the equivalent TextTheme role; appearance changes may replace color but may not introduce a new font size or weight. Compact helpers delegate to these named tokens.

Theme-owned treatments are retained for population labels (using the common policy), retrospective settlement labels, logo artwork, map symbols, one-time code entry, and numeric counterparts of editorial values. These are named methods in quantlay_typography.dart and quantlay_type_tokens.dart. Their parameters describe data or artwork geometry; they are not local CSS/Dart font overrides. Icons use the existing icon system, not a third prose face.

Prose measure uses the existing shared 68-character spacing constraint. Reader text scaling remains enabled. At enlarged accessibility sizes content may grow vertically rather than shrinking the requested type.

## Repeatable evidence

Run \`node scripts/verify_typography.mjs\`. This regenerates this report, [the complete light/dark token matrix](typography-token-matrix.json), and [the actual font metadata plus component usage inventory](typography-font-audit.json). The matrix is emitted by the tests, not copied from this document.

Font provenance: [Archivo upstream distribution](https://github.com/google/fonts/tree/main/ofl/archivo). Its OFL license remains bundled. SHA-256 values and actual axis/weight metadata are recorded in the font audit.
`;
let browserEvidence = '';
const receiptPath = join(out, 'population-validation.json');
if (existsSync(receiptPath)) {
  const receipt = JSON.parse(readFileSync(receiptPath));
  const sameInputs = receipt.inputs.every(f => existsSync(join(root, f.path)) && createHash('sha256').update(readFileSync(join(root, f.path))).digest('hex') === f.sha256);
  if (sameInputs) browserEvidence = `
## Local browser and integration verification

The matching-source [validation receipt](population-validation.json) records ${receipt.typographyTests} typography tests, ${receipt.integrationTests} integration tests, ${receipt.browserChecks.chromium.length} Chromium route checks and ${receipt.browserChecks.webkit.length} WebKit route checks, plus ${receipt.browserChecks.html.length} embedded-font checks. Route checks cover light/dark, 390/768/1440 widths in Chromium and 390 in WebKit; every check retained the document and header without page errors. The source digest is included in the receipt. WebKit is browser emulation, not a physical iPhone run. No deployment was performed.
`;
}
const followupPath = join(out, 'typography-followup-validation.json');
if (existsSync(followupPath)) {
  const receipt = JSON.parse(readFileSync(followupPath));
  const sameTypography = receipt.typographyInputs.every(f => existsSync(join(root, f.path)) && createHash('sha256').update(readFileSync(join(root, f.path))).digest('hex') === f.sha256);
  if (sameTypography) browserEvidence = `
## Local browser and integration verification

The [follow-up receipt](typography-followup-validation.json) records ${receipt.focusedIntegrationTests} passing focused integration tests and a clean scoped analyzer, alongside the freshly generated typography checks above. It also records ${receipt.browserChecks.chromium.length} successful Chromium route checks, ${receipt.browserChecks.webkit.length} successful WebKit route checks and ${receipt.browserChecks.html.length} embedded-font checks. The font checks confirm Archivo and Newsreader load at the requested weights.

Page-layout edits occurred concurrently during the browser run; those files are named in the receipt. These browser results describe the live development session, not one frozen build. The shared typography inputs are fingerprinted separately and still match. WebKit checks are browser emulation, not a physical iPhone run. No deployment was performed.

## Broader layout-test findings

An additional regression run passed ${receipt.additionalLayoutSuite.passed} tests and failed ${receipt.additionalLayoutSuite.failed}. Those failures target the earlier mobile player-card layout, mobile-question action, quick-question key, removed path button and removed small checkpoint panel. They are recorded in the receipt and [full test log](typography-additional-layout.log); this report does not claim the whole application test suite passes. Updating those layout expectations is separate from verifying the shared typography contract.
`;
}
writeFileSync(join(out, 'typography-coverage.md'), report + browserEvidence);
console.log(`Typography verified: ${desktop.length} roles, ${matrix.length} resolved styles, 15 Material slots, ${sources.length} Dart files, ${fonts.length} font assets.`);
