import { bin, sum } from 'd3-array';
import { scaleLinear } from 'd3-scale';
import { line, area, curveStepAfter, curveStepBefore } from 'd3-shape';

// Flutter supplies authoritative counts. D3 bins their weighted, already
// discrete support and draws marks; it never estimates a chance or path weight.
export function comparisonBins(data) {
  const rows = data.x.map((x, i) => ({x, all: data.all[i], matching: data.matching[i]}));
  const bins = bin().value(d => d.x).domain([data.low, data.high])
    .thresholds(data.x.slice(1))(rows);
  return bins.map(b => ({x: b.x0, upper: b.x1, all: sum(b, d => d.all), matching: sum(b, d => d.matching)}));
}
export function mount(element) {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('aria-hidden', 'true');
  svg.style.cssText = 'width:100%;height:100%;display:block;pointer-events:none;';
  element.style.cssText = 'width:100%;height:100%;pointer-events:none;overflow:hidden;';
  element.dataset.quantlayMarketChart = 'true';
  element.append(svg);
  let data = null, disposed = false;
  const draw = () => {
    if (disposed || !data || !element.clientWidth || !element.clientHeight) return;
    const w = element.clientWidth, h = element.clientHeight;
    svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
    svg.replaceChildren();
    const x = scaleLinear().domain([data.low, Math.max(data.low + 1, data.high)]).range([0,w]);
    const y = scaleLinear().domain([0,data.peak]).range([h,4]);
    const add = (type, attrs) => {
      const node = document.createElementNS(ns, type);
      for (const [key, value] of Object.entries(attrs)) node.setAttribute(key, String(value));
      svg.append(node);
    };
    for (const fraction of [0,.5,1]) add('line', {x1:0,x2:w,y1:y(data.peak*fraction),y2:y(data.peak*fraction),stroke:data.palette.edge,'stroke-opacity':.5});
    if (data.kind === 'histogram' || data.kind === 'mass') {
      for (const b of comparisonBins(data)) {
        const width = x(b.upper)-x(b.x), inset = Math.min(2,width/6);
        add('rect',{x:x(b.x)+.5,y:y(b.all),width:Math.max(0,width-1),height:h-y(b.all),fill:data.palette.all,'fill-opacity':.5});
        add('rect',{x:x(b.x)+inset,y:y(b.matching),width:Math.max(0,width-inset*2),height:h-y(b.matching),fill:data.palette.matching,'fill-opacity':.85});
      }
    } else {
      const points = (values) => [...data.x.map((v,i)=>[v,values[i]]), ...(data.kind === 'chance' ? [] : [[data.high,values.at(-1)]])];
      const stepCurve = data.stepBefore ? curveStepBefore : curveStepAfter;
      const curve = line().x(d=>x(d[0])).y(d=>y(d[1])).curve(stepCurve);
      if (data.kind !== 'chance') add('path',{d:curve(points(data.all)),stroke:data.palette.all,'stroke-width':2,fill:'none'});
      const selected = points(data.matching);
      add('path',{d:area().x(d=>x(d[0])).y0(h).y1(d=>y(d[1])).curve(stepCurve)(selected),fill:data.palette.matching,'fill-opacity':.12});
      add('path',{d:curve(selected),stroke:data.palette.matching,'stroke-width':2,fill:'none'});
    }
    for (const marker of data.markers || []) add('circle', {cx:x(marker[0]),cy:y(marker[1]),r:3.5,fill:data.hollowMarketMarker?'none':data.palette.threshold,stroke:data.palette.threshold,'stroke-width':1.5});
    if (data.threshold != null && data.threshold >= data.low && data.threshold <= data.high) add('line',{
      x1:x(data.threshold),x2:x(data.threshold),y1:0,y2:h,stroke:data.palette.threshold,'stroke-width':1.4,'stroke-dasharray':'4 4'});
    element.dataset.kind = data.kind;
  };
  const observer = new ResizeObserver(draw); observer.observe(element);
  return {update(text) { data=JSON.parse(text); draw(); }, dispose() { disposed=true; observer.disconnect(); svg.remove(); }};
}
if (typeof window !== 'undefined') window.quantlayMarkets = {mount};
