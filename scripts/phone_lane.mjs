// The phone lane: a release build of the working tree, served on the LAN and
// rebuilt on its own. Owner 2026-09-30: "how can we get it to where mobile does
// not need a rebuild every time"; "performance on phone is slower on 5180 vs
// 5190". The dev server (:5180) is a DDC debug bundle, which hot reloads but is
// slow on a phone; a release build is the phone's real speed but cannot hot
// reload. So this lane rebuilds release after the saves go quiet, from a copy of
// the tree (edits never land half-way into a build), and the phone reloads itself
// when the new build is up. The data comes from the backend: the lane relays
// /backend/ (its data API and its Realtime socket) to the lab cell, which routes it
// as production's cells do, so new data needs no rebuild at all.
//
//   HOST=0.0.0.0 node scripts/phone_lane.mjs          # http://<lan>:5190
//   PHONE_LANE_PORT, PHONE_LANE_QUIET (seconds of quiet before a build, 8),
//   QUANTLAY_BACKEND_UPSTREAM (default http://quantlay-web.quantlay-lab.svc.cluster.local/, the lab cell),
//   QUANTLAY_CHAT_URL (default /api/chat, empty for none), PHONE_LANE_ROOT
//   (default /home/leoc619/quantlay-releases/phone-lane).
//
// Development only: never packaged or deployed. Each build waits for 40 GiB of
// MemAvailable (the node's floor for a heavy step) and only one runs at a time.
import { spawn } from 'node:child_process';
import { watch, existsSync, readFileSync } from 'node:fs';
import { mkdir, readFile, readdir, rm, symlink, rename, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { dirname, extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isBackend, relayBackend, relayBackendSocket } from './backend_relay.mjs';

const app = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const port = Number(process.env.PHONE_LANE_PORT || 5190);
const host = process.env.HOST || '0.0.0.0';
const quiet = Number(process.env.PHONE_LANE_QUIET || 8) * 1000;
// The chat gateway (quantlay_agent/deploy/serve_gateway.py); empty keeps the
// chat on its saved answers.
const chat = process.env.QUANTLAY_CHAT_URL ?? '/api/chat';
const lane = resolve(process.env.PHONE_LANE_ROOT || '/home/leoc619/quantlay-releases/phone-lane');
const source = join(lane, 'source'), builds = join(lane, 'builds');
// The old pipeline's output, which a checkout may still hold (web/current_week and its siblings, the data under
// assets/): the app reads the backend, so it is never copied into a build and never a reason to rebuild.
const OLD_DATA = ['current_week', 'current_forecasts', 'run_completion_v1', 'live', 'live_replay'];
const OLD_ASSET = /^(explorer|markets|reading|analysis|homepage|model|briefing|matchup_shapes|teams)\/[^/]+\.(json|bin)$/;
const FLOOR_GB = 40;
const log = (...a) => console.log(new Date().toISOString(), ...a);

let current = null;          // the build being served: { id, dir }
let building = false, again = false, lastError = null, timer = null;
const clients = new Set();

async function latestBuild() {
  const names = existsSync(builds) ? (await readdir(builds)).filter((n) => /^\d{14}$/.test(n)).sort() : [];
  for (const name of names.reverse()) {
    if (existsSync(join(builds, name, 'index.html'))) return { id: name, dir: join(builds, name) };
  }
  return null;
}

function run(cmd, args, cwd) {
  return new Promise((done, fail) => {
    const child = spawn(cmd, args, { cwd, stdio: ['ignore', 'pipe', 'pipe'] });
    let tail = '';
    const keep = (chunk) => { tail = (tail + chunk).slice(-4000); };
    child.stdout.on('data', keep);
    child.stderr.on('data', keep);
    child.on('error', fail);
    child.on('exit', (code) => (code === 0 ? done(tail) : fail(new Error(`${cmd} exited ${code}: ${tail.slice(-1200)}`))));
  });
}

function memAvailableGb() {
  const m = readFileSync('/proc/meminfo', 'utf8').match(/MemAvailable:\s+(\d+)/);
  return m ? Number(m[1]) / 1024 / 1024 : 0;
}

async function build() {
  if (building) { again = true; return; }
  if (memAvailableGb() < FLOOR_GB) {
    log(`MemAvailable under ${FLOOR_GB} GiB; the build waits 30 s`);
    clearTimeout(timer);
    timer = setTimeout(build, 30_000);
    return;
  }
  building = true; again = false;
  const id = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
  const out = join(builds, id);
  const started = Date.now();
  try {
    await mkdir(source, { recursive: true });
    // A copy of the tree as it stands, without the old data; node_modules is
    // linked, not copied; the copy keeps its own
    // .dart_tool (its build cache) and takes only the package resolution.
    await run('rsync', ['-a', '--delete',
      '--exclude', '/build/', '--exclude', '/node_modules', '--exclude', '/.git/', '--exclude', '/.dart_tool/',
      ...OLD_DATA.flatMap((r) => ['--exclude', `/web/${r}/`]),
      `${app}/`, `${source}/`], app);
    await mkdir(join(source, '.dart_tool'), { recursive: true });
    await run('rsync', ['-a', ...['package_config.json', 'package_graph.json']
      .map((f) => join(app, '.dart_tool', f)).filter((f) => existsSync(f)), join(source, '.dart_tool') + '/'], app);
    if (!existsSync(join(source, 'node_modules'))) await symlink(join(app, 'node_modules'), join(source, 'node_modules'));
    await run('node', ['scripts/build_explorer.mjs'], source);
    await run('node', ['scripts/flutter.mjs', 'build', 'web', '--release', '--no-pub', '--no-web-resources-cdn',
      '--no-wasm-dry-run', '--dart-define=QUANTLAY_FRAME_READOUT=true',
      ...(chat ? [`--dart-define=QUANTLAY_CHAT_URL=${chat}`] : []),
      '--dart-define=QUANTLAY_SESSION_AUTH=true',
      ...['AUTH0_DOMAIN', 'AUTH0_CLIENT_ID', 'AUTH0_AUDIENCE']
        .filter((name) => process.env[name])
        .map((name) => `--dart-define=${name}=${process.env[name]}`),
      `--build-number=${id}`, '-o', `${out}.tmp`], source);
    await rename(`${out}.tmp`, out);
    const previous = current;
    current = { id, dir: out };
    lastError = null;
    log(`build ${id} up in ${Math.round((Date.now() - started) / 1000)} s`);
    for (const response of clients) response.write(`data: ${id}\n\n`);
    // Keep the build before it (a phone mid-load may still read it); drop older.
    const keep = new Set([id, previous?.id].filter(Boolean));
    for (const name of await readdir(builds)) {
      if (!keep.has(name)) await rm(join(builds, name), { recursive: true, force: true });
    }
  } catch (error) {
    lastError = String(error.message || error).slice(-1500);
    log('build failed; the last good build stays up:', lastError);
    await rm(`${out}.tmp`, { recursive: true, force: true }).catch(() => {});
  } finally {
    building = false;
    if (again) schedule();
  }
}

function schedule() {
  clearTimeout(timer);
  timer = setTimeout(build, quiet);
}

function changed(folder, file) {
  if (!file) return;
  const path = String(file).replaceAll('\\', '/');
  // Writers land files as <name>.json.<pid>.tmp or .<name>.tmp and rename: the temp names
  // never count (the rename shows the final name, which the filters below judge).
  if (/\.tmp(-[^/]*)?$/.test(path) || /(^|\/)\.[^/]+\.tmp$/.test(path)) return;
  if (folder === 'lib' && !path.endsWith('.dart')) return;
  if (path.endsWith('.generated.css')) return;
  if (folder === 'web' && (OLD_DATA.some((r) => path === r || path.startsWith(r + '/')) || path.startsWith('explorer/'))) return;
  if (folder === 'assets' && OLD_ASSET.test(path)) return;
  if (building) again = true;
  else schedule();
}
for (const folder of ['lib', 'assets', 'renderer', 'web']) {
  watch(join(app, folder), { recursive: true }, (_, file) => changed(folder, file));
}
watch(join(app, 'pubspec.yaml'), () => changed('pubspec', 'pubspec.yaml'));

// The phone reloads itself when a new build is up: a small script the lane adds
// to index.html (never in a shipped build). It listens on the lane's event
// stream, and checks again whenever the page comes back to the front, since a
// phone drops its connections while the page is hidden or locked.
const RELOADER = `<script>(function(){var seen=null,source=null;function open(){if(source)source.close();
source=new EventSource('/__lane/events');source.onmessage=function(e){if(e.data==='none')return;
if(seen===null){seen=e.data;return;}if(e.data!==seen){location.reload();}};}open();document.addEventListener('visibilitychange',function(){
if(document.visibilityState==='visible')open();});})();</script>`;

const types = {
  '.html': 'text/html', '.js': 'application/javascript', '.mjs': 'application/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.css': 'text/css', '.svg': 'image/svg+xml', '.bin': 'application/octet-stream',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.ttf': 'font/ttf', '.otf': 'font/otf',
  '.woff2': 'font/woff2', '.txt': 'text/plain', '.mp4': 'video/mp4',
};

async function file(root, route) {
  const path = resolve(root, '.' + route);
  if (!path.startsWith(root + sep)) return null;
  const s = await stat(path).catch(() => null);
  return s?.isFile() ? path : null;
}

// The build being served is known before the first phone reconnects, so a
// restart says the id the phones already hold and reloads nobody; only a new
// build does.
current = await latestBuild();

// A comment line every 20 s keeps the tunnel from closing an idle stream
// (cloudflared cancelled them every 1-2 minutes); EventSource ignores it.
setInterval(() => {
  for (const response of clients) response.write(': keep-alive\n\n');
}, 20_000).unref();

createServer(async (request, response) => {
  try {
    const route = decodeURIComponent(new URL(request.url, 'http://lane').pathname);
    if (route === '/__lane/events') {
      response.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
      response.write(`data: ${current?.id ?? 'none'}\n\n`);
      clients.add(response);
      request.on('close', () => clients.delete(response));
      return;
    }
    if (route === '/__lane/status') {
      response.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      response.end(JSON.stringify({ build: current?.id ?? null, building, queued: again, lastError }));
      return;
    }
    const headers = {
      'Cache-Control': 'no-store', 'Cross-Origin-Opener-Policy': 'same-origin',
      'Cross-Origin-Embedder-Policy': 'require-corp', 'Cross-Origin-Resource-Policy': 'same-origin',
    };
    // The backend, relayed to the lab cell as production's cells route it (scripts/backend_relay.mjs).
    if (isBackend(route)) {
      relayBackend(request, response, { headers: { 'Cross-Origin-Resource-Policy': 'same-origin' } });
      return;
    }
    if (!current) {
      response.writeHead(503, { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store', Refresh: '10' });
      response.end(building ? 'The first phone build is compiling; this page retries every 10 seconds.' : 'No build yet.');
      return;
    }
    // An app path (no extension) is the app itself.
    let path = await file(current.dir, route === '/' ? '/index.html' : route);
    if (!path && !extname(route)) path = join(current.dir, 'index.html');
    if (!path) { response.writeHead(404, headers).end('Not found'); return; }
    let body = await readFile(path);
    if (path.endsWith('index.html')) body = Buffer.from(String(body).replace('</body>', RELOADER + '</body>'));
    response.writeHead(200, { ...headers, 'Content-Type': types[extname(path)] || 'application/octet-stream' });
    response.end(request.method === 'HEAD' ? undefined : body);
  } catch (error) {
    if (!response.headersSent) response.writeHead(500).end(String(error.message || error));
  }
})
  .on('upgrade', relayBackendSocket)
  .listen(port, host, async () => {
  await mkdir(builds, { recursive: true });
  current ??= await latestBuild();
  log(`phone lane on http://${host}:${port}/ serving ${current ? 'build ' + current.id : 'nothing yet'}; building now`);
  build();
});
