import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import { performance } from 'node:perf_hooks';
import { resolve, extname, sep } from 'node:path';
import { flutterBinary } from './flutter.mjs';
import { buildExplorer } from './build_explorer.mjs';

const port = Number(process.env.BROWSER_TEST_PORT || 5181);
if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid browser test port.');
await buildExplorer();

// Serve a separate debug bundle: two Flutter run instances in one workspace
// share generated bootstrap files and can interfere with the first connection.
const output = 'build/browser-test-' + port;
const root = resolve(output);
const build = spawn(flutterBinary(), [
  'build', 'web', ['release','profile'].includes(process.env.BROWSER_TEST_MODE) ? '--'+process.env.BROWSER_TEST_MODE : '--debug', '--no-web-resources-cdn',
  '--output=' + output,
  ...(process.env.QUANTLAY_CACHE_MATERIALS === 'false' ? ['--dart-define=QUANTLAY_CACHE_MATERIALS=false'] : []),
  ...(process.env.QUANTLAY_PERF === 'true' ? ['--dart-define=QUANTLAY_PERF=true'] : []),
], { stdio: 'inherit' });
let server;
for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => {
    build.kill(signal);
    if (server) { server.close(); server.closeAllConnections(); }
  });
}
const code = await new Promise((resolve, reject) => {
  build.on('exit', resolve);
  build.on('error', reject);
});
if (code !== 0) process.exit(code || 1);

const types = {
  '.html': 'text/html', '.js': 'application/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.css': 'text/css', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.ttf': 'font/ttf', '.otf': 'font/otf',
};
server = createServer(async (request, response) => {
  const start=performance.now(), requestId=randomUUID();
  try {
    const route = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const path = resolve(root, '.' + (route === '/' ? '/index.html' : route));
    if (!path.startsWith(root + sep)) { response.writeHead(403).end(); return; }
    const readStart=performance.now();
    const body = await readFile(path);
    const readMs=performance.now()-readStart;
    response.writeHead(200, {
      'Content-Type': types[extname(path)] || 'application/octet-stream',
      'Cache-Control': 'no-store',
      ...(process.env.QUANTLAY_PERF === 'true' ? {'Server-Timing': `read;dur=${readMs.toFixed(3)},handler;dur=${(performance.now()-start).toFixed(3)}`, 'X-Request-ID':requestId} : {}),
    });
    response.end(request.method === 'HEAD' ? undefined : body);
  } catch {
    response.writeHead(404).end('Not found');
  }
});
server.listen(port, '127.0.0.1', () => console.log('Browser checks ready at http://127.0.0.1:' + port));
