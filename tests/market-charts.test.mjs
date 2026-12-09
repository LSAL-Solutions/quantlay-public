import {test} from 'node:test';
import assert from 'node:assert/strict';
import {comparisonBins, mount} from '../renderer/market_charts.js';
test('D3 preserves integer support and count mass without moving bin boundaries', () => {
  const bins = comparisonBins({x:[0,1,2,3], all:[120,19,2,1], matching:[0,5,2,1], low:0, high:4});
  assert.deepEqual(bins.map(b=>[b.x,b.upper]), [[0,1],[1,2],[2,3],[3,4]]);
  assert.equal(bins.reduce((n,b)=>n+b.all,0),142);
  assert.equal(bins.reduce((n,b)=>n+b.matching,0),8);
  const empty = comparisonBins({x:[0,1,2,3], all:[120,19,2,1], matching:[0,0,0,0], low:0,high:4});
  assert.deepEqual(empty.map(b=>b.all), bins.map(b=>b.all));
});


test('market markers inherit the native theme outline without changing counts', (t) => {
  class Element {
    constructor(type) {this.type=type;this.children=[];this.attrs={};this.style={};this.dataset={};this.clientWidth=300;this.clientHeight=100;}
    setAttribute(key,value) {this.attrs[key]=value;}
    append(node) {this.children.push(node);}
    replaceChildren() {this.children=[];}
    remove() {this.removed=true;}
  }
  const previousDocument=globalThis.document, previousObserver=globalThis.ResizeObserver;
  globalThis.document={createElementNS:(_,type)=>new Element(type)};
  let disconnected=false;
  globalThis.ResizeObserver=class {observe(){} disconnect(){disconnected=true;}};
  t.after(()=>{globalThis.document=previousDocument;globalThis.ResizeObserver=previousObserver;});
  const root=new Element('div'), chart=mount(root);
  const data={kind:'mass',x:[0,1],all:[50,50],matching:[20,30],low:0,high:2,peak:100,
    markers:[[1,30]],palette:{all:'context',matching:'lit',threshold:'answer',edge:'rule'}};
  for (const hollowMarketMarker of [true,false]) {
    chart.update(JSON.stringify({...data,hollowMarketMarker}));
    const svg=root.children[0], marker=svg.children.find(n=>n.type==='circle');
    assert.equal(marker.attrs.fill,hollowMarketMarker?'none':'answer');
    assert.equal(marker.attrs.stroke,'answer');
    assert.equal(marker.attrs.cx,'150');
    assert.equal(svg.children.filter(n=>n.type==='rect').length,4);
    assert.equal(svg.attrs['aria-hidden'],'true');
  }
  chart.dispose();assert.equal(disconnected,true);
});
