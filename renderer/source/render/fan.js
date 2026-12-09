// Copied from state-trace-sports 4387b979e2fe6aa8c2ee0699b769ff920bc4119b.
// Retained path projection only; no simulation is performed here.
import { hashStr } from '../lib/det.js';

// FAN GEOMETRY — one dumb helper: served paths in → presentation arrays out.
// No scenario semantics, no probabilities, no masking policy — callers own
// rendering and mask decisions. Extracted from gameField (float-exact).
// Four equal quarters to the end of regulation, then a short overtime
// stretch that only overtime paths reach (matches trajectoryStations).
export const FAN_XS = [-5.9, -0.8, 4.3, 9.4, 11];

export function fanYScale(paths) {
  return 11.8 / Math.max(...paths.envelope.margin.map((q) => Math.max(Math.abs(q[0]), Math.abs(q[4]))), 8);
}

export function buildFanGeometry(paths, { originX = -11, yScale, laneAmp = 3.0, xs = FAN_XS, yClampAbs = 12.6 } = {}) {
  const yS = yScale ?? fanYScale(paths);
  const laneOf = (i) => ((hashStr(`lane-${i}`) % 1000) / 1000 - 0.5) * laneAmp;
  const yClamp = (v) => Math.max(-yClampAbs, Math.min(yClampAbs, v));
  const posFor = (i) => {
    const m = paths.paths.margin[i];
    const z = laneOf(i);
    // A game that ended in regulation stops there: its last point repeats
    // the regulation point, so nothing is drawn past it.
    const ot = !!(paths.paths.ot && paths.paths.ot[i]);
    return [
      [originX, 0, z * 0.06],
      [xs[0], yClamp(m[0] * yS), z * 0.3],
      [xs[1], yClamp(m[1] * yS), z * 0.55],
      [xs[2], yClamp(m[2] * yS), z * 0.8],
      [xs[3], yClamp(m[3] * yS), z * 0.95],
      ot ? [xs[4], yClamp(m[4] * yS), z] : [xs[3], yClamp(m[3] * yS), z],
    ];
  };
  const K = paths.display;
  const segs = new Float32Array(K * 5 * 6);
  const win = [], loss = [], otT = [], termY = [];
  let o = 0;
  let outsideEnvelope = 0;
  for (let i = 0; i < K; i++) {
    const pts = posFor(i);
    for (let s = 0; s < 5; s++) {
      segs.set(pts[s], o); segs.set(pts[s + 1], o + 3); o += 6;
    }
    const t = pts[5];
    termY.push(t[1]);
    (paths.paths.margin[i][4] > 0 ? win : loss).push(...t);
    if (paths.paths.ot[i]) otT.push(t[0] + 0.55, t[1], t[2]);
    if (Math.abs(paths.paths.margin[i][4] * yS) > yClampAbs) outsideEnvelope += 1;
  }
  return { segs, win, loss, otT, termY, posFor, yScale: yS, xs, originX, outsideEnvelope };
}

export function maskGeometry(paths, indices, posFor) {
  const flat = new Float32Array(indices.length * 5 * 6);
  const ends = new Float32Array(indices.length * 3);
  let oo = 0;
  indices.forEach((i, mi) => {
    const pts = posFor(i);
    for (let s = 0; s < 5; s++) { flat.set(pts[s], oo); flat.set(pts[s + 1], oo + 3); oo += 6; }
    ends.set(pts[5], mi * 3);
  });
  return { flat, ends };
}
