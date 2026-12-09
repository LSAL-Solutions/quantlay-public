import {applyTypography} from './typography_bridge.js';
import React from 'react';
import {createRoot} from 'react-dom/client';
import {WeatherWidget} from './tool-ui/weather-widget/runtime';
import {parseWeatherState} from './weather_contract.mjs';
import css from './weather.generated.css';

const live=new Set<any>();
// Tailwind registers its gradient variables with @property rules. Browsers
// ignore @property inside a shadow tree, which leaves every variable
// unregistered, the card's background-image invalid, and the widget's sky
// gone. Registrations are document-scoped, so hoist just those rules to the
// document once; the rest of the stylesheet stays inside the shadow root.
const propertyRules=css.match(/@property\s+--[\w-]+\s*\{[^}]*\}/g)??[];
function registerProperties(){
 if(document.head.querySelector('style[data-quantlay="weather-properties"]'))return;
 const style=document.createElement('style');style.dataset.quantlay='weather-properties';style.textContent=propertyRules.join('');document.head.append(style);
}
function mount(element:HTMLElement,raw:string,onError:(reason:string)=>void){
 registerProperties();
 const shadow=element.attachShadow({mode:'open'}),style=document.createElement('style'),host=document.createElement('div'),film=document.createElement('div');
 // The matte film: a dim of the page's own surface over the scene, inside
 // the scene's document, so it covers exactly the widget and nothing else.
 film.dataset.quantlay='matte';film.style.cssText='position:absolute;inset:0;pointer-events:none;background:var(--ql-matte,transparent);';
 // The vendored widget is a 4:3 card capped at a reading width; here it is
 // the whole square field the outline is cut from, so it fills the host.
 style.textContent=css+'[data-slot="weather-widget"]{max-width:none!important;height:100%!important}[data-slot="card"]{aspect-ratio:auto!important;height:100%!important}';
 host.style.cssText='height:100%;'; shadow.append(style,host,film);
 element.style.cssText='display:block;position:relative;width:100%;height:100%;overflow:hidden;';
 const root=createRoot(host);let state:any,disposed=false,visible=true;
 class Boundary extends React.Component<{children:React.ReactNode},{failed:boolean}>{
  state={failed:false};static getDerivedStateFromError(){return {failed:true};}
  componentDidCatch(){onError('Weather illustration unavailable');}
  render(){return this.state.failed?null:this.props.children;}
 }
 function render(){if(disposed || !state)return;
   applyTypography(element, state.typography);
   element.style.setProperty('--ql-ink',state.ink);element.style.setProperty('--ql-radius',state.radius+'px');element.style.setProperty('--ql-matte',state.matte??'transparent');
   // A covered panel can remain mounted. A hidden page/tab must release its
   // effects, and reduced motion keeps the readable static weather surface.
   root.render(<Boundary><WeatherWidget {...state.payload} effects={{quality:'low',reducedMotion:state.reducedMotion,enabled:!document.hidden && state.active !== false}} /></Boundary>);
 }
 const visibility=()=>render(); document.addEventListener('visibilitychange',visibility);
 // Flutter hands over the host before it is in the document; an observation
 // taken then is not "off screen", so only a connected element can hide.
 const observer=new IntersectionObserver(([entry])=>{visible=entry.isIntersecting||!element.isConnected;render();});observer.observe(element);
 const handle={update(raw:string){try{state=parseWeatherState(raw);render();}catch(e){onError(String(e));}},dispose(){if(disposed)return;disposed=true;observer.disconnect();document.removeEventListener('visibilitychange',visibility);root.unmount();live.delete(handle);},
  effects(){return {active:state?.active!==false,visible,hidden:document.hidden,reducedMotion:!!state?.reducedMotion,canvas:!!shadow.querySelector('canvas'),size:[element.clientWidth,element.clientHeight]};}};
 live.add(handle);handle.update(raw);return handle;
}
(window as any).quantlayWeather={mount,diagnostics:()=>({live:live.size,widgets:[...live].map((h:any)=>h.effects())})};
