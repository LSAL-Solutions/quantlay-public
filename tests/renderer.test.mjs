import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { projectFan } from '../renderer/explorer.js';
import { maskGeometry } from '../renderer/source/render/fan.js';

const bundle = JSON.parse(await readFile('assets/explorer/2026_01_DEN_KC.json', 'utf8'));
const snapshot = { paths: bundle.paths.map(p => ({ ...p, ot: p.overtime })) };
for (const metric of ['margin', 'total']) {
  test(`${metric} projection preserves every real checkpoint and extreme endpoint`, () => {
    const fan = projectFan(snapshot, metric);
    assert.equal(fan.segs.length / 6, 2560);
    assert.equal(fan.outsideEnvelope, 0);
    for (const row of snapshot.paths) {
      const points = fan.posFor(row.ordinal);
      assert.deepEqual(points[0].slice(0, 2), [-11, 0]);
      assert.deepEqual(points.slice(1).map(p => p[1]), row[metric]);
      assert.ok(points.every(p => p[2] === 0));
    }
    const ids = snapshot.paths.filter(p => p.total.at(-1) > 47.5).map(p => p.ordinal);
    assert.equal(ids.length, 150);
    const mask = maskGeometry(fan.paths, ids, fan.posFor);
    assert.equal(mask.flat.length / 6, 750);
    assert.deepEqual(Array.from(mask.flat.slice(0, 30)), Array.from(fan.segs.slice(ids[0] * 30, (ids[0] + 1) * 30)));
    assert.equal(fan.posFor(0)[5][1], metric === 'margin' ? -44 : 64);
  });
}
