import { watch } from 'node:fs';
import { networkInterfaces } from 'node:os';
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { flutterBinary } from './flutter.mjs';
import { buildExplorer } from './build_explorer.mjs';
import { createReloadService } from './dev_reload.mjs';

const port = process.env.PORT || '5180';
if (!/^[0-9]+$/.test(port) || Number(port) < 1 || Number(port) > 65535) {
  throw new Error('PORT must be between 1 and 65535.');
}
const addresses = Object.values(networkInterfaces()).flat()
  .filter((item) => item && item.family === 'IPv4' && !item.internal)
  .map((item) => item.address);
const lan = addresses.find((address) => address.startsWith('192.168.')) || addresses[0];
console.log('Quantlay · Flutter development');
console.log('Local: http://localhost:' + port);
for (const address of addresses) console.log('Network: http://' + address + ':' + port);
console.log('Dart, graph, and asset saves reload connected browsers automatically. Ctrl+C stops the server.\n');
await buildExplorer();
const reloadService = await createReloadService(Number(port));

// The client reads its chat endpoint from a compile-time define, so an
// environment variable has to be handed to the compiler rather than to the
// process. The data comes from /backend/ on this server's own origin:
// web_dev_config.yaml relays it to the lab cell, as production's cells route it.
const chatUrl = process.env.QUANTLAY_CHAT_URL;
if (chatUrl && !/^(https?:\/\/|\/)/.test(chatUrl)) {
  throw new Error('QUANTLAY_CHAT_URL must be an http(s) URL or a path on this server.');
}

const child = spawn(flutterBinary(), [
  'run', '--machine', '-d', 'web-server',
  '--web-hostname', '0.0.0.0', '--web-port', port,
  '--no-web-resources-cdn',
  // A debug app only runs main() once the tool has attached its debug
  // service to that browser. On this toolchain the attach succeeds for the
  // first browser and fails for every later one ("was not upgraded to
  // websocket"), so a phone that reloads, or a second tab, sits on the retry
  // screen forever. Without DDS every connection attaches. QUANTLAY_DDS=true
  // restores it for a DevTools session.
  ...(process.env.QUANTLAY_DDS === 'true' ? [] : ['--no-dds']),
  '--dart-define=QUANTLAY_DEV_RELOAD_PORT=' + reloadService.port,
  // The chat gateway (quantlay_agent/deploy/serve_gateway.py) the same way:
  // QUANTLAY_CHAT_URL=http://<host>:8700 in front of the command connects the
  // Desk; without it the chat keeps its saved answers.
  ...(chatUrl ? ['--dart-define=QUANTLAY_CHAT_URL=' + chatUrl] : []),
  // Auth0 (lib/features/account/auth0_account_provider.dart): the tenant, the
  // SPA's client id and the chat gateway's API audience, when set.
  ...['AUTH0_DOMAIN', 'AUTH0_CLIENT_ID', 'AUTH0_AUDIENCE']
    .filter((name) => process.env[name])
    .map((name) => `--dart-define=${name}=${process.env[name]}`),
  ...(lan ? ['--web-launch-url', 'http://' + lan + ':' + port] : []),
], { stdio: ['pipe', 'pipe', 'pipe'] });

let appId, ready = false, busy = false, pending = false, pageRefreshPending = false;
let requestId = 0, restartId, timer, closing = false, rendererDirty = false, refreshBrowser = false;
let structuralReload = false, restartingFully = false;
const watchers = [];
async function reload() {
  if (!appId || !ready || busy || !pending || closing) return;
  pending = false;
  busy = true;
  if (rendererDirty) {
    rendererDirty = false;
    try { await buildExplorer(); } catch (error) {
      console.error('Graph build failed:', error.message);
      busy = false;
      return;
    }
  }
  if (closing) return;
  restartId = ++requestId;
  refreshBrowser = pageRefreshPending;
  pageRefreshPending = false;
  console.log(refreshBrowser ? 'Graph or assets saved · refreshing…' : 'Code saved · reloading…');
  child.stdin.write(JSON.stringify([{
    id: restartId, method: 'app.restart',
    // Hot reload also updates Flutter's served assets. After it succeeds,
    // refresh the document for external JS/assets; tearing down the engine
    // via hot restart immediately before navigation can leave a queued frame
    // trying to paint the disposed view. Dart-only saves retain state.
    params: { appId, fullRestart: false, pause: false, reason: 'save', debounce: true },
  }]) + '\n');
}
function changed(folder, file) {
  // Both stylesheet builds write back into renderer/. Their output must not
  // schedule another build and document refresh. Only source changes do.
  if (String(file).endsWith('.generated.css')) return;
  if (!file || (folder === 'lib' && !String(file).endsWith('.dart'))) return;
  // Runtime data follows its manifest, not a Flutter reload or a release flag.
  const changedPath = String(file).replaceAll('\\', '/');
  // live, live_replay: the live pipeline's files (LIVE_CONTRACT.md), rewritten every few seconds during a game.
  if (folder === 'web' && /^(current_week|current_forecasts|run_completion_v1|live|live_replay)(\/|$)/.test(changedPath)) return;
  if (folder === 'assets' && /^(explorer|markets|reading|analysis|homepage|model|briefing|matchup_shapes|teams)\/[^/]+\.(json|bin)$/.test(changedPath)) return;
  if (folder === 'web' && String(file).replaceAll('\\', '/').startsWith('explorer/')) return;
  pending = true;
  rendererDirty ||= folder === 'renderer';
  pageRefreshPending ||= folder !== 'lib';
  clearTimeout(timer);
  timer = setTimeout(reload, 350);
}
for (const folder of ['lib', 'assets', 'renderer', 'web']) {
  watchers.push(watch(folder, { recursive: true }, (_, file) => changed(folder, file)));
}
function noticeStructuralChange(line) {
  structuralReload ||= /Hot reload rejected|Const class cannot|unsupported changes/.test(line);
}
// Compiler rejections can be plain stderr, outside Flutter's JSON events.
const errors = createInterface({ input: child.stderr });
errors.on('line', (line) => {
  noticeStructuralChange(line);
  process.stderr.write(line + '\n');
});
const lines = createInterface({ input: child.stdout });
lines.on('line', (line) => {
  noticeStructuralChange(line);
  let events;
  try { events = JSON.parse(line); } catch { if (line.trim()) console.log(line); return; }
  if (!Array.isArray(events)) { console.log(line); return; }
  for (const event of events) {
    const params = event.params || {};
    if (event.event === 'app.start') appId = params.appId;
    if (event.event === 'app.started') { ready = true; reload(); }
    if (event.event === 'app.webLaunchUrl') console.log('Serving ' + params.url);
    if (event.event === 'app.progress' && params.message) console.log(params.message);
    if (event.event === 'app.log' || event.event === 'daemon.log') {
      console.log(params.log);
      structuralReload ||= /Hot reload rejected|Const class cannot|unsupported changes/.test(params.log || '');
    }
    if (event.event === 'app.warning') console.warn(params.warning);
    if (event.event === 'daemon.showMessage') console.log(params.message);
    if (event.id === restartId && restartId !== undefined) {
      busy = false;
      restartId = undefined;
      if (event.error || (event.result && event.result.code !== 0)) {
        if (structuralReload && !restartingFully) {
          structuralReload = false;
          restartingFully = true;
          busy = true;
          restartId = ++requestId;
          // A full app restart updates the connected Flutter view itself. Do
          // not also reload the document while the engine is being replaced.
          refreshBrowser = false;
          console.log('Structural change · restarting the preview…');
          child.stdin.write(JSON.stringify([{
            id: restartId, method: 'app.restart',
            params: { appId, fullRestart: true, pause: false, reason: 'structural-save', debounce: true },
          }]) + '\n');
          continue;
        }
        console.error('Reload failed:', event.error || event.result.message);
        console.error('Fix the error and save again, or restart npm run dev after structural/dependency changes.');
      } else {
        if (refreshBrowser) reloadService.refresh();
        console.log('Reloaded.');
      }
      refreshBrowser = false;
      structuralReload = false;
      restartingFully = false;
      reload();
    }
  }
});
function close(signal) {
  if (closing) return;
  closing = true;
  clearTimeout(timer);
  for (const watcher of watchers) watcher.close();
  reloadService.close();
  child.kill(signal);
}
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => close(signal));
child.on('error', (error) => { console.error(error.message); close('SIGTERM'); process.exitCode = 1; });
child.on('exit', (code) => {
  reloadService.close();
  for (const watcher of watchers) watcher.close();
  clearTimeout(timer);
  lines.close();
  errors.close();
  process.exitCode = closing ? 0 : (code ?? 1);
});
