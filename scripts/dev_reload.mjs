import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';

// Development only. Full asset/JS changes need a page refresh, not just a Dart
// Dart state update. Ordinary Dart saves still use Flutter's stateful hot reload.
export async function createReloadService(appPort) {
  const fallbackPort = appPort <= 65435 ? appPort + 100 : appPort - 100;
  const port = Number(process.env.DEV_RELOAD_PORT || fallbackPort);
  if (!Number.isInteger(port) || port < 1 || port > 65535 || port === appPort) {
    throw new Error('DEV_RELOAD_PORT must be a separate valid port.');
  }
  const clients = new Set();
  let revision = randomUUID();
  const server = createServer((request, response) => {
    let origin;
    try {
      origin = new URL(request.headers.origin);
      const host = new URL('http://' + request.headers.host);
      if (origin.protocol !== 'http:' || origin.hostname !== host.hostname ||
          Number(origin.port || 80) !== appPort) throw new Error('Origin mismatch');
    } catch { response.writeHead(403).end(); return; }
    if (request.method !== 'GET' || request.url !== '/events') {
      response.writeHead(404).end(); return;
    }
    response.writeHead(200, {
      'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store',
      'Access-Control-Allow-Origin': origin.origin, Vary: 'Origin',
      Connection: 'keep-alive',
    });
    response.write(`data: ${revision}\n\n`);
    clients.add(response);
    response.on('close', () => clients.delete(response));
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, '0.0.0.0', resolve);
  });
  return {
    port,
    refresh() {
      revision = randomUUID();
      for (const response of clients) response.write(`data: ${revision}\n\n`);
    },
    close() {
      for (const response of clients) response.end();
      clients.clear(); server.close(); server.closeAllConnections();
    },
  };
}
