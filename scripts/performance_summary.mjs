// Summarize only comparable, completed runs. p95 is the nearest-rank estimate;
// small samples remain visibly small and are not production tail estimates.
import fs from 'node:fs/promises';
const [beforePath, afterPath, destination] = process.argv.slice(2);
if (!beforePath || !afterPath || !destination) {
  throw new Error('Usage: node scripts/performance_summary.mjs before.json after.json summary.json');
}
const before = JSON.parse(await fs.readFile(beforePath, 'utf8'));
const after = JSON.parse(await fs.readFile(afterPath, 'utf8'));
for (const receipt of [before, after]) {
  if (receipt.failure || !receipt.finishedAt || receipt.errors.length) {
    throw new Error('Run did not complete cleanly: ' + receipt.url);
  }
}
const percentile = (values, p) => {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.max(0, Math.ceil(sorted.length * p) - 1)];
};
const median = values => {
  if (!values.length) return null;
  const s = [...values].sort((a, b) => a - b), half = Math.floor(s.length / 2);
  return s.length % 2 ? s[half] : (s[half - 1] + s[half]) / 2;
};
const stats = values => ({n: values.length, p50: median(values), p95: percentile(values, .95)});
const summarize = flows => ({
  firstUsefulMs: stats(flows.map(f => f.duration)),
  frameIntervalMs: stats(flows.flatMap(f => (f.frames || []).map(v => v.duration))),
  longTasks: flows.reduce((sum, f) => sum + (f.longTasks?.length || 0), 0),
  longTaskMs: flows.reduce((sum, f) => sum + (f.longTasks || []).reduce((s, v) => s + v.duration, 0), 0),
});
const operations = receipt => {
  const grouped = new Map();
  for (const flow of receipt.flows) for (const span of flow.spans || []) {
    if (!grouped.has(span.name)) grouped.set(span.name, []);
    grouped.get(span.name).push(span.duration);
  }
  return Object.fromEntries([...grouped].map(([name, values]) => [name, stats(values)]));
};
const network = receipt => {
  const resources = receipt.flows.flatMap(f => f.resources || []);
  const matching = resources.filter(r => r.url.includes('/assets/assets/') && r.url.endsWith('.json'));
  return {
    publishedJsonRequests: matching.length,
    jsonTtfbMs: stats(matching.map(r => r.ttfb)),
    serverReadMs: stats(resources.flatMap(r => (r.serverTiming || []).filter(s => s.name === 'read').map(s => s.duration))),
    serverHandlerMs: stats(resources.flatMap(r => (r.serverTiming || []).filter(s => s.name === 'handler').map(s => s.duration))),
    // This is explicitly scoped to observed flow windows, not an entire session.
    encodedBytesInFlowWindows: resources.reduce((sum, r) => sum + (r.encoded || 0), 0),
  };
};
const summary = {
  before: {browser: before.browser, environment: before.environment, startedAt: before.startedAt},
  after: {browser: after.browser, environment: after.environment, startedAt: after.startedAt},
  flows: Object.fromEntries([...new Set(before.flows.map(f => f.name))].map(name => [name, {
    before: summarize(before.flows.filter(f => f.name === name)),
    after: summarize(after.flows.filter(f => f.name === name)),
  }])),
  operations: {before: operations(before), after: operations(after)},
  network: {before: network(before), after: network(after)},
};
await fs.writeFile(destination, JSON.stringify(summary, null, 2) + '\n');
for (const [name, pair] of Object.entries(summary.flows)) {
  const b = pair.before.firstUsefulMs, a = pair.after.firstUsefulMs;
  console.log(`| ${name} | ${b.n} / ${a.n} | ${b.p50.toFixed(0)} / ${b.p95.toFixed(0)} | ${a.p50.toFixed(0)} / ${a.p95.toFixed(0)} |`);
}
