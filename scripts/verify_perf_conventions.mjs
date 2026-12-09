// Performance conventions, checked without a build or a test run.
// Counts the patterns docs/handoffs/performance-conventions.md rules out and
// fails when any count rises above scripts/perf_conventions_baseline.json.
// `node scripts/verify_perf_conventions.mjs --update` records a new baseline
// after a change that lowers a count on purpose.
import { readFileSync, writeFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const root = new URL('..', import.meta.url).pathname;
const baselinePath = join(root, 'scripts/perf_conventions_baseline.json');

function dartFiles(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) dartFiles(path, out);
    else if (name.endsWith('.dart')) out.push(path);
  }
  return out;
}

// Each rule: a name, what it counts, and the regex counted per file.
const rules = {
  shouldRepaintTrue: /shouldRepaint\([^)]*\)\s*(=>\s*true\b|\{\s*return true;)/g,
  opacityWidget: /\bOpacity\(/g,
  intrinsicHeight: /\bIntrinsicHeight\(/g,
  saveLayer: /\.saveLayer\(/g,
  emptySetState: /setState\(\(\)\s*\{\s*\}\)/g,
  timerPeriodic: /Timer\.periodic\(/g,
  crestImageWithoutCacheWidth: null, // computed below
};

const counts = Object.fromEntries(Object.keys(rules).map((k) => [k, 0]));
const where = {};
for (const file of dartFiles(join(root, 'lib'))) {
  const text = readFileSync(file, 'utf8');
  const name = relative(root, file);
  for (const [rule, regex] of Object.entries(rules)) {
    if (!regex) continue;
    const found = text.match(regex)?.length ?? 0;
    if (found) {
      counts[rule] += found;
      (where[rule] ??= []).push(`${name} ×${found}`);
    }
  }
  // A crest drawn from a 500² asset must say the size it is decoded at.
  if (/Image\.asset\(/.test(text) && /crest|logo/i.test(text) && !/cacheWidth|ResizeImage/.test(text)) {
    counts.crestImageWithoutCacheWidth += 1;
    (where.crestImageWithoutCacheWidth ??= []).push(name);
  }
}

if (process.argv.includes('--update')) {
  writeFileSync(baselinePath, JSON.stringify(counts, null, 2) + '\n');
  console.log('Baseline recorded:', counts);
  process.exit(0);
}

let baseline = {};
try {
  baseline = JSON.parse(readFileSync(baselinePath, 'utf8'));
} catch {
  console.error('No baseline; run with --update once.');
  process.exit(2);
}
let failed = false;
for (const [rule, count] of Object.entries(counts)) {
  const allowed = baseline[rule] ?? 0;
  const mark = count > allowed ? 'FAIL' : count < allowed ? 'down' : 'ok  ';
  if (count > allowed) failed = true;
  console.log(`${mark} ${rule}: ${count} (baseline ${allowed})`);
  if (count > allowed) for (const site of where[rule] ?? []) console.log(`       ${site}`);
}
if (failed) {
  console.error('A performance convention count rose. Fix it, or record the baseline on purpose with --update.');
  process.exit(1);
}
