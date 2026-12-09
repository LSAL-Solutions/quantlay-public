import * as THREE from 'three';
import { LineSegments2 } from 'three/addons/lines/LineSegments2.js';
import { LineSegmentsGeometry } from 'three/addons/lines/LineSegmentsGeometry.js';
import { LineMaterial } from 'three/addons/lines/LineMaterial.js';
import { buildFanGeometry, maskGeometry } from './source/render/fan.js';

const views = new Map();
let created = 0, disposed = 0;
const CAMERA_X = [-11.6, 11.6];


export function projectFan(snapshot, metric) {
  // Reuse the original served-path geometry with an honest score scale.
  // Its default envelope clamp and presentation depth do not belong on a score chart.
  const paths={display:snapshot.paths.length,paths:{
    margin:snapshot.paths.map(p=>p[metric]),ot:snapshot.paths.map(p=>p.ot),
  }};
  const geometry=buildFanGeometry(paths,{yScale:1,yClampAbs:Infinity,laneAmp:0});
  return {paths,...geometry};
}

export function mount(element, snapshotText, onError) {
  let snapshot=JSON.parse(snapshotText);
  const id=++created;
  const renderer=new THREE.WebGLRenderer({antialias:true,alpha:true,powerPreference:'low-power'});
  renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,2));
  renderer.domElement.setAttribute('aria-hidden','true');
  renderer.domElement.style.cssText='width:100%;height:100%;display:block;pointer-events:none;';
  element.style.cssText='width:100%;height:100%;overflow:hidden;pointer-events:none;';
  element.dataset.quantlayExplorer=String(id);
  element.dataset.gameId=snapshot.gameId;
  element.appendChild(renderer.domElement);
  const scene=new THREE.Scene();
  const camera=new THREE.OrthographicCamera(CAMERA_X[0],CAMERA_X[1],1,-1,.1,50);
  camera.position.set(0,0,10);
  const drawClock={value:Infinity};
  const material=()=>{
    const ink=new THREE.LineBasicMaterial({transparent:true,depthWrite:false,depthTest:false});
    ink.onBeforeCompile=shader=>{
      shader.uniforms.uDrawMs=drawClock;
      shader.vertexShader='attribute float drawAt; varying float vDrawAt;\n'+shader.vertexShader;
      shader.vertexShader=shader.vertexShader.replace('void main() {','void main() { vDrawAt = drawAt;');
      shader.fragmentShader='uniform float uDrawMs; varying float vDrawAt;\n'+shader.fragmentShader;
      shader.fragmentShader=shader.fragmentShader.replace('void main() {','void main() { if (vDrawAt > uDrawMs) discard;');
    };
    return ink;
  };
  const base=new THREE.LineSegments(new THREE.BufferGeometry(),material());
  const mask=new THREE.LineSegments(new THREE.BufferGeometry(),material());
  const strongLine=()=>new LineSegments2(new LineSegmentsGeometry(),new LineMaterial({
    transparent:true,depthWrite:false,depthTest:false,worldUnits:false,
  }));
  const pinned=strongLine();
  const selected=strongLine();
  const points=new THREE.Points(new THREE.BufferGeometry(),new THREE.PointsMaterial({size:4,transparent:true,depthTest:false,depthWrite:false,sizeAttenuation:false}));
  [base,mask,selected,points,pinned].forEach((o,i)=>{o.renderOrder=i;scene.add(o);});
  const cache=new Map();
  let state=null, rendered=null, active=true, visible=document.visibilityState!=='hidden', dead=false, failed=false, raf=0, frames=0, selectionKey='', metric=null;
  let w=0,h=0, fan=null;
  const schedule=()=>{
    if(dead||failed||raf||!visible||!active||!state||!w||!h) return;
    raf=requestAnimationFrame(()=>{raf=0;if(dead||failed||!visible||!active)return;renderer.render(scene,camera);rendered=state;frames++;});
  };
  const resize=()=>{
    if(dead||failed)return;
    const width=element.clientWidth,height=element.clientHeight;
    if(width===w&&height===h)return;
    w=width;h=height;
    if(w>0&&h>0) {renderer.setSize(w,h,false);schedule();}
  };
  const replace=(object, positions, ordinals)=>{
    object.geometry.dispose();
    object.visible=positions.length>0;
    if(object.isLineSegments2) {
      object.geometry=new LineSegmentsGeometry();
      if(positions.length)object.geometry.setPositions(positions);
    } else {
      object.geometry=new THREE.BufferGeometry();
      object.geometry.setAttribute('position',new THREE.Float32BufferAttribute(positions,3));
      if(object===base || object===mask) {
        const timing=Array.from({length:positions.length/3},(_,i)=>
          (ordinals?.[Math.floor(i/10)] ?? Math.floor(i/10))*2+(positions[i*3]+11)/22*900);
        object.geometry.setAttribute('drawAt',new THREE.Float32BufferAttribute(timing,1));
      }
      object.geometry.computeBoundingSphere();
    }
  };
  const tint=(object,token,opacity)=>{
    object.material.color.setHex(token.rgb,THREE.SRGBColorSpace);
    object.material.opacity=opacity*token.alpha;
  };
  const api={
    grow(text) {
      const next=JSON.parse(text);
      if(next.gameId!==snapshot.gameId || next.snapshotKey!==snapshot.snapshotKey ||
          next.paths.length<snapshot.paths.length ||
          snapshot.paths.some((p,i)=>JSON.stringify(p)!==JSON.stringify(next.paths[i]))) {
        throw new Error('Path growth changed an existing saved path.');
      }
      // Keep the same canvas, camera, axes and interaction. Only geometry grows.
      snapshot=next; cache.clear(); metric=null; selectionKey='';
      if(state)api.update(JSON.stringify(state));
    },
    update(text) {
      if(dead||failed)return;
      const next=JSON.parse(text);
      if(next.snapshotKey!==snapshot.snapshotKey)throw new Error('Renderer snapshot mismatch.');
      state=next;
      if(metric!==state.metric) {
        metric=state.metric;
        if(!cache.has(metric))cache.set(metric,projectFan(snapshot,metric));
        fan=cache.get(metric);
        replace(base,fan.segs);
        selectionKey='';
      }
      camera.bottom=state.domain[0];camera.top=state.domain[1];camera.updateProjectionMatrix();
      const key=JSON.stringify([metric,state.all,state.indices,state.selected,state.hovered,state.pinned]);
      if(key!==selectionKey) {
        selectionKey=key;
        const lit=new Set(state.indices);
        const unlit=snapshot.paths.map(p=>p.ordinal).filter(i=>state.all || !lit.has(i));
        replace(base,state.all ? fan.segs : maskGeometry(fan.paths,unlit,fan.posFor).flat,unlit);
        replace(mask,maskGeometry(fan.paths,state.indices,fan.posFor).flat,state.indices);
        const forPath=(ordinal,extra)=>ordinal < snapshot.paths.length ? fan.posFor(ordinal)
          : [[-11,0,0],...[-6.4,-1.8,2.8,7.4,11].map((x,i)=>[x,extra[metric][i],0])];
        const picked=(ordinal,extra)=>()=>forPath(ordinal,extra);
        const focused=state.hovered ?? state.selected;
        replace(selected,focused==null || focused===state.pinned ? []
          : maskGeometry(fan.paths,[focused],picked(focused,state.hoveredPath ?? state.selectedPath)).flat);
        replace(pinned,state.pinned==null ? [] : maskGeometry(fan.paths,[state.pinned],picked(state.pinned,state.pinnedPath)).flat);
        replace(points,focused==null || focused===state.pinned ? [] : forPath(focused,state.hoveredPath ?? state.selectedPath).flat());
      }
      const p=state.palette;
      renderer.setClearColor(p.ground.rgb,0);
      // A currently open page may still send the previous state contract.
      const strokes=state.strokes ?? {context:state.all?.22:.08,lit:.42,
        focus:1,pinned:.85,width:1,focusWidth:1.4,pinWidth:1.2};
      drawClock.value=(state.revealProgress??1)*(900+Math.max(0,snapshot.paths.length-1)*2);
      tint(base,p.default,strokes.context);
      tint(mask,p.selected,state.all?0:strokes.lit*(state.highlightProgress??1));
      tint(pinned,p.pinned,strokes.pinned);
      tint(selected,p.focused ?? p.selected,strokes.focus);
      tint(points,p.focused ?? p.selected,strokes.focus);
      selected.material.linewidth=strokes.focusWidth;
      pinned.material.linewidth=strokes.pinWidth;
      element.dataset.metric=metric;
      element.dataset.selectedOrdinal=state.selected==null?'':String(state.selected);
      resize();schedule();
    },
    // Picking belongs to the shared Flutter checkpoint index over the full
    // population. Interpolated WebGL segments are never click targets.
    pick() { return null; },
    setVisible(value) {active=value;if(active){resize();schedule();}else if(raf){cancelAnimationFrame(raf);raf=0;}},
    dispose() {
      if(dead)return;dead=true;disposed++;
      cancelAnimationFrame(raf);observer.disconnect();
      document.removeEventListener('visibilitychange',onVisibility);
      renderer.domElement.removeEventListener('webglcontextlost',onLost);
      renderer.domElement.removeEventListener('webglcontextrestored',onRestored);
      scene.traverse(o=>{o.geometry?.dispose();o.material?.dispose();});
      cache.clear();renderer.dispose();renderer.forceContextLoss();renderer.domElement.remove();views.delete(id);
    },
    diagnostic() {return {id,gameId:snapshot.gameId,snapshotKey:snapshot.snapshotKey,paths:snapshot.paths.length,segments:snapshot.paths.length*5,metric,reveal:state?.revealProgress,recolor:state?.highlightProgress,selected:state?.selected,pinned:state?.pinned,matching:state?.indices.length,domain:state?.domain,frames,visible,active,failed,rendered:rendered?{metric:rendered.metric,matching:rendered.indices.length,selected:rendered.selected,pinned:rendered.pinned}:null,geometries:renderer.info.memory.geometries};},
  };
  const observer=new ResizeObserver(resize);observer.observe(element);
  // Flutter slots/clips can report a false non-intersection for a visible
  // HtmlElementView. Paint each requested update once, including offscreen,
  // so its retained canvas is current when Flutter reveals it. No ambient
  // frame loop runs; covered views and hidden tabs still pause completely.
  const onVisibility=()=>{visible=document.visibilityState!=='hidden';if(visible)schedule();else if(raf){cancelAnimationFrame(raf);raf=0;}};
  const onLost=(event)=>{event.preventDefault();failed=true;cancelAnimationFrame(raf);raf=0;onError?.();};
  const onRestored=()=>{if(!dead){failed=false;schedule();}};
  document.addEventListener('visibilitychange',onVisibility);
  renderer.domElement.addEventListener('webglcontextlost',onLost);
  renderer.domElement.addEventListener('webglcontextrestored',onRestored);
  views.set(id,api);resize();
  return api;
}
if(typeof window!=='undefined')window.quantlayExplorer={mount,diagnostics:()=>({created,disposed,views:[...views.values()].map(v=>v.diagnostic())})};
