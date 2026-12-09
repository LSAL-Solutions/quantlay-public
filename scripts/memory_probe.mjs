// Memory walk of the built app under iPhone emulation (Playwright Chromium).
// Usage: node scripts/memory_probe.mjs <url> <label> [home|all]
//   e.g. node scripts/static_server.mjs build/web 5290 &
//        node scripts/memory_probe.mjs http://127.0.0.1:5290/ release
// After each step it records the JS heap, CanvasKit wasm heap, canvas count
// and backing pixel bytes, live WebGL contexts, DOM nodes, and the RSS of the
// renderer and GPU processes (the pair that an iPhone tab is judged on).
// Output: build/memory-probe-<label>.json plus one JSON line per step.
import { chromium, devices } from '@playwright/test';
import { execSync } from 'node:child_process';
import fs from 'node:fs/promises';

const [url, label = 'run', flow = 'all'] = process.argv.slice(2);
if (!url) throw new Error('Usage: node scripts/memory_probe.mjs <url> <label> [home|all]');
const out = process.env.PROBE_OUT || `build/memory-probe-${label}.json`;
const tag = `--probe-tag=${label}-${process.pid}`;
const browser = await chromium.launch({
  headless: true,
  args: ['--enable-precise-memory-info', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', tag],
});
const processes = () => execSync('ps -eo pid=,ppid=,rss=,args=').toString().trim().split('\n')
  .map(l => l.trim().split(/\s+/)).map(p => ({ pid: +p[0], ppid: +p[1], rss: +p[2], args: p.slice(3).join(' ') }));
const rootPid = processes().find(p => p.args.includes(tag) && !p.args.includes('--type='))?.pid ?? -1;
function rss() {
  const all = processes(), mine = new Set([rootPid]);
  let grew = true;
  while (grew) { grew = false; for (const p of all) if (!mine.has(p.pid) && mine.has(p.ppid)) { mine.add(p.pid); grew = true; } }
  const by = { renderer: 0, gpu: 0, browser: 0, other: 0 };
  for (const p of all) {
    if (!mine.has(p.pid)) continue;
    const type = /--type=renderer/.test(p.args) ? 'renderer' : /--type=gpu-process/.test(p.args) ? 'gpu' : p.pid === rootPid ? 'browser' : 'other';
    by[type] += p.rss / 1024;
  }
  for (const k in by) by[k] = Math.round(by[k]);
  return by;
}
const context = await browser.newContext({ ...devices['iPhone 14'], locale: 'en-US' });
await context.addInitScript(() => {
  try {
    localStorage.setItem('quantlay.brandImprinted.v1', 'yes');
    localStorage.setItem('quantlay.introduction.v1', JSON.stringify({ version: 1, status: 'completed', step: 3 }));
  } catch {}
  window.__gl = { created: 0, lost: 0, contexts: new Set() };
  const original = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (type, ...rest) {
    const ctx = original.call(this, type, ...rest);
    if (ctx && /webgl/.test(type) && !window.__gl.contexts.has(ctx)) {
      window.__gl.contexts.add(ctx); window.__gl.created++;
      this.addEventListener('webglcontextlost', () => window.__gl.lost++);
    }
    return ctx;
  };
});
await context.route(/https:\/\/(api\.open-meteo\.com|[^/]*tile\.openstreetmap\.org)\//, r => r.abort());
const page = await context.newPage();
const errors = [];
page.on('pageerror', e => errors.push(String(e.message).slice(0, 200)));
page.on('console', m => { if (m.type() === 'error') errors.push(m.text().slice(0, 200)); });
const results = [];

async function snapshot(step) {
  await page.evaluate(() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r))));
  await page.waitForTimeout(400);
  const inPage = await page.evaluate(() => {
    const canvases = [];
    const walk = (root) => {
      for (const c of root.querySelectorAll('canvas')) canvases.push(c);
      for (const el of root.querySelectorAll('*')) if (el.shadowRoot) walk(el.shadowRoot);
    };
    walk(document);
    const canvasBytes = canvases.reduce((s, c) => s + c.width * c.height * 4, 0);
    const ck = window.flutterCanvasKit;
    let ckWasm = null;
    try { ckWasm = ck?.HEAPU8?.length ?? ck?.wasmMemory?.buffer?.byteLength ?? null; } catch {}
    return {
      canvases: canvases.length,
      canvasMB: +(canvasBytes / 1048576).toFixed(1),
      largest: canvases.map(c => `${c.width}x${c.height}`).slice(0, 4),
      webglAlive: [...window.__gl.contexts].filter(c => !c.isContextLost()).length,
      webglCreated: window.__gl.created,
      webglLost: window.__gl.lost,
      domNodes: document.getElementsByTagName('*').length,
      jsHeapMB: performance.memory ? +(performance.memory.usedJSHeapSize / 1048576).toFixed(1) : null,
      ckWasmMB: ckWasm != null ? +(ckWasm / 1048576).toFixed(1) : null,
      hash: location.hash,
    };
  });
  const row = { step, ...inPage, rss: rss() };
  console.log(JSON.stringify(row));
  results.push(row);
}
async function go(hash, settle) {
  await page.evaluate(h => { location.hash = h; }, hash);
  await page.waitForTimeout(settle);
}
async function scrollThrough(times) {
  for (let i = 0; i < times; i++) { await page.mouse.move(195, 500); await page.mouse.wheel(0, 700); await page.waitForTimeout(250); }
  for (let i = 0; i < times; i++) { await page.mouse.wheel(0, -700); await page.waitForTimeout(150); }
}
try {
  await page.goto(url, { waitUntil: 'load', timeout: 120000 });
  await page.waitForFunction(() => !document.getElementById('loading'), null, { timeout: 120000 });
  await page.waitForTimeout(3000);
  await snapshot('home:first-frame');
  await scrollThrough(6);
  await snapshot('home:scrolled');
  const sections = flow === 'home' ? [] : ['games', 'what-happened', 'what-if', 'guild', 'model', 'account'];
  for (const name of sections) {
    await go('#/' + name, 4000);
    await snapshot(`${name}:opened`);
    await scrollThrough(4);
    await snapshot(`${name}:scrolled`);
  }
  await go('#/', 3000);
  await snapshot('home:returned');
  await page.waitForTimeout(15000);
  await snapshot('home:idle-15s');
} catch (error) {
  console.error('probe error', error.message);
  results.push({ error: error.message });
}
await fs.mkdir('build', { recursive: true });
await fs.writeFile(out, JSON.stringify({ url, label, startedAt: new Date().toISOString(), results, errors: errors.slice(0, 40) }, null, 2));
console.log('Wrote ' + out);
await browser.close();
