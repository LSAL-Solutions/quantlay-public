// Serve a built web tree (build/web or a copy) for local audits, with /backend/ relayed to the lab cell
// (scripts/backend_relay.mjs; QUANTLAY_BACKEND_UPSTREAM for another).
// Usage: node scripts/static_server.mjs <root> [port]
// Cross-origin isolation headers are set so Chromium exposes
// performance.measureUserAgentSpecificMemory() when it supports it; they also
// block third-party requests, which keeps an audit independent of providers.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve, extname, sep } from 'node:path';
import { isBackend, relayBackend, relayBackendSocket } from './backend_relay.mjs';

const root = resolve(process.argv[2] || 'build/web');
const port = Number(process.argv[3] || 5290);
if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid port.');
const types = {
  '.html': 'text/html', '.js': 'application/javascript', '.mjs': 'application/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.css': 'text/css', '.svg': 'image/svg+xml', '.bin': 'application/octet-stream',
  '.png': 'image/png', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.txt': 'text/plain',
};
createServer(async (request, response) => {
  try {
    const route = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    if (isBackend(route)) {
      relayBackend(request, response, { headers: { 'Cross-Origin-Resource-Policy': 'same-origin' } });
      return;
    }
    const path = resolve(root, '.' + (route === '/' ? '/index.html' : route));
    if (!path.startsWith(root + sep)) { response.writeHead(403).end(); return; }
    const body = await readFile(path);
    response.writeHead(200, {
      'Content-Type': types[extname(path)] || 'application/octet-stream',
      'Cache-Control': 'no-store',
      'Cross-Origin-Opener-Policy': 'same-origin',
      'Cross-Origin-Embedder-Policy': 'require-corp',
      'Cross-Origin-Resource-Policy': 'same-origin',
    });
    response.end(request.method === 'HEAD' ? undefined : body);
  } catch { response.writeHead(404).end('Not found'); }
}).on('upgrade', relayBackendSocket).listen(port, process.env.HOST || '127.0.0.1', () => console.log('Serving ' + root + ' at http://' + (process.env.HOST || '127.0.0.1') + ':' + port + '/'));
