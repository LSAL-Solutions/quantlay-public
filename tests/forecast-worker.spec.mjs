import {test,expect} from '@playwright/test';
test('persistent worker retains a forecast and returns exact compact answers',async({page},info)=>{
 await page.goto('/favicon.svg');
 const receipt=await page.evaluate(async()=>{
  // A version-2 population: the header names its columns, a binary in the page's own storage order
  // (margins, totals, every 16-bit column, then at a 4-byte boundary every 32-bit one; nulls are the type's minimum).
  const data=await (await fetch('/assets/assets/markets/2026_01_DEN_KC.json')).json();
  const index0=await (await fetch('/assets/assets/markets/index.json')).json();const row=index0.games.find(g=>g.gameId===data.gameId);
  const bin=await (await fetch('/assets/assets/markets/'+row.columns.path)).arrayBuffer();
  const N=data.columns.length,keys=data.columns.keys,widths=data.columns.widths;
  const narrow=widths.filter(w=>w===16).length,wide=widths.filter(w=>w===32).length;
  let at32=N*20+narrow*N*2;at32+=(4-at32%4)%4;
  // Copies of the views: one buffer cannot be transferred four times.
  const marginRows=new Int16Array(new Int16Array(bin,0,N*5)),totalRows=new Int16Array(new Int16Array(bin,N*10,N*5));
  const values16=new Int16Array(new Int16Array(bin,N*20,narrow*N)),values32=new Int32Array(new Int32Array(bin,at32,wide*N));
  const totals=Array.from({length:N},(_,i)=>Array.from(totalRows.subarray(i*5,i*5+5)));
  // Wire 2: JSON under `json`; dense columns ride beside it as transferred typed arrays.
  const worker=new Worker('/explorer/forecast_worker.js?wire=3');let id=0;const waiting=new Map();
  worker.onmessage=e=>{const r=JSON.parse(e.data.json);if(e.data.columns)r.columns=e.data.columns;const p=waiting.get(r.id);waiting.delete(r.id);r.error?p.reject(Error(r.error)):p.resolve(r);};
  const send=(payload,columns)=>new Promise((resolve,reject)=>{const n=++id;waiting.set(n,{resolve,reject});const message={json:JSON.stringify({...payload,id:n})};if(columns)message.columns=columns;worker.postMessage(message,columns?Object.values(columns).map(a=>a.buffer):[]);});
  const snapshot=data.forecastDigest+':'+data.populationSha256;
  const start=performance.now();await send({operation:'load',snapshot,columns:{length:N,keys,widths}},{margins:marginRows,totals:totalRows,values16,values32});const registerMs=performance.now()-start;
  const samples=[],answers=[];
  const decode=s=>{const bytes=Uint8Array.from(atob(s),c=>c.charCodeAt(0));return Array.from({length:data.N},(_,i)=>i).filter(i=>(bytes[i>>3]&(1<<(i&7)))!==0);};
  try{
   for(let i=0;i<30;i++){
    const line=i===0||i>=20?47.5:20+i+.5;
    const d={species:'TOTAL',entity:'G',period:'fullGame',line,comparator:'over',settlement:'booleanQuestion'};
    const q={join:'all',clauses:[d]};const t=performance.now();const reply=await send({operation:'calculate',snapshot,request:{query:q,measures:[d]}});
    const result=reply.result,roundTripMs=performance.now()-t,expected=totals.flatMap((s,i)=>s[4]>line?[i]:[]),actual=decode(result.matching);
    samples.push({roundTripMs,computeMs:reply.computeMs,cached:i>=20});
    answers.push({line,count:actual.length,correct:JSON.stringify(actual)===JSON.stringify(expected),maskLength:result.matching.length,eligible:decode(result.eligible).length,bins:Object.values(result.distributions)[0].bins.reduce((n,b)=>n+b[2],0),resultBytes:JSON.stringify(result).length});
   }
   return{registerMs,samples,answers,registrations:1};
  }finally{worker.terminate();}
 });
 expect(receipt.answers.every(a=>a.correct&&a.eligible===8192&&a.bins===8192&&a.maskLength<1400)).toBe(true);expect(receipt.answers[0].count).toBe(2398);expect(receipt.registrations).toBe(1);
 await info.attach('worker-timing',{body:JSON.stringify(receipt,null,2),contentType:'application/json'});
});
test('worker fetches and admits its own population before answering, and rejects another digest',async({page},info)=>{
 await page.goto('/favicon.svg');
 const receipt=await page.evaluate(async()=>{
  const b=await (await fetch('/assets/assets/explorer/2026_01_DEN_KC.json')).json();
  const index=await (await fetch('/assets/assets/markets/index.json')).json();
  const entry=index.games.find(g=>g.gameId===b.gameId);
  const expected=Object.fromEntries(['gameId','worldRef','populationRef','generation','sourceSha256','N'].map(k=>[k,b[k]]));
  expected.forecastDigest=entry.forecastDigest;expected.sample=b.paths.map(p=>[p.margin,p.total]);expected.distributions=[b.distributions.margin,b.distributions.total];
  // Wire 2: JSON under `json`; dense columns ride beside it as transferred typed arrays.
  const worker=new Worker('/explorer/forecast_worker.js?wire=3');let id=0;const waiting=new Map();
  worker.onmessage=e=>{const r=JSON.parse(e.data.json);if(e.data.columns)r.columns=e.data.columns;const p=waiting.get(r.id);waiting.delete(r.id);r.error?p.reject(Error(r.error)):p.resolve(r);};
  const send=(payload,columns)=>new Promise((resolve,reject)=>{const n=++id;waiting.set(n,{resolve,reject});const message={json:JSON.stringify({...payload,id:n})};if(columns)message.columns=columns;worker.postMessage(message,columns?Object.values(columns).map(a=>a.buffer):[]);});
  try{
   const start=performance.now();const admitted=await send({operation:'fetchPopulation',snapshot:'saved-fixture',asset:entry.path,digest:entry.sha256,columnsAsset:entry.columns.path,columnsDigest:entry.columns.sha256,expected});const loadMs=performance.now()-start;
   const snapshot='saved-fixture:'+admitted.result.sourceSha256;
   const d={species:'TOTAL',entity:'G',period:'fullGame',line:47.5,comparator:'over',settlement:'booleanQuestion'};
   const answer=await send({operation:'calculate',snapshot,request:{query:{join:'all',clauses:[d]},measures:[d]}});
   const bytes=Uint8Array.from(atob(answer.result.matching),c=>c.charCodeAt(0));let count=0;for(let i=0;i<b.N;i++)if(bytes[i>>3]&(1<<(i&7)))count++;
   let rejected=false;try{await send({operation:'fetchPopulation',snapshot:'wrong',asset:entry.path,digest:'wrong-digest',columnsAsset:entry.columns.path,columnsDigest:entry.columns.sha256,expected});}catch(e){rejected=e.message.includes('source check failed');}
   return{loadMs,workerMs:admitted.computeMs,rows:admitted.result.columns.length,transferred:admitted.columns.margins.length,count,rejected};
  }finally{worker.terminate();}
 });
 expect(receipt.rows).toBe(8192);expect(receipt.transferred).toBe(8192*5);expect(receipt.count).toBe(2398);expect(receipt.rejected).toBe(true);
 await info.attach('worker-fetch-timing',{body:JSON.stringify(receipt,null,2),contentType:'application/json'});
});
