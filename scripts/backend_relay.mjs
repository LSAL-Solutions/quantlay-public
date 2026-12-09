// The backend from a local server's own origin, as production's web cells route it: /backend/ (its data API, and its
// Realtime socket) relayed to a cell that serves it, by default the lab cell by its private name. Development only.
import { request as httpRequest } from 'node:http';

export const backendUpstream = new URL(
  process.env.QUANTLAY_BACKEND_UPSTREAM || 'http://quantlay-web.quantlay-lab.svc.cluster.local/');

export const isBackend = (url) => url.startsWith('/backend/');

/** Relays a request under /backend/ to [upstream]; [headers] are added to the answer. */
export function relayBackend(request, response, { upstream = backendUpstream, headers = {} } = {}) {
  const relayed = httpRequest(new URL(request.url, upstream),
    { method: request.method, headers: { ...request.headers, host: upstream.host } }, (reply) => {
      response.writeHead(reply.statusCode || 502, { ...reply.headers, ...headers });
      reply.pipe(response);
    });
  relayed.setTimeout(15000, () => relayed.destroy());
  relayed.on('error', () => {
    if (!response.headersSent) response.writeHead(502, { 'Content-Type': 'application/json' });
    response.end('{"error":"BACKEND_UNREACHABLE"}');
  });
  request.pipe(relayed);
}

/** Relays a socket upgrade under /backend/ (Realtime's /backend/realtime/v1/websocket) to [upstream]. */
export function relayBackendSocket(request, socket, head, { upstream = backendUpstream } = {}) {
  if (!isBackend(request.url)) { socket.destroy(); return; }
  const relayed = httpRequest(new URL(request.url, upstream),
    { method: request.method, headers: { ...request.headers, host: upstream.host } });
  relayed.on('upgrade', (reply, upstreamSocket, upstreamHead) => {
    socket.write(`HTTP/1.1 ${reply.statusCode} ${reply.statusMessage}\r\n`
      + Object.entries(reply.headers).map(([k, v]) => `${k}: ${v}`).join('\r\n') + '\r\n\r\n');
    if (upstreamHead?.length) socket.write(upstreamHead);
    if (head?.length) upstreamSocket.write(head);
    upstreamSocket.pipe(socket).pipe(upstreamSocket);
    upstreamSocket.on('error', () => socket.destroy());
  });
  relayed.on('response', (reply) => socket.end(`HTTP/1.1 ${reply.statusCode} ${reply.statusMessage}\r\n\r\n`));
  relayed.on('error', () => socket.destroy());
  socket.on('error', () => relayed.destroy());
  relayed.end();
}
