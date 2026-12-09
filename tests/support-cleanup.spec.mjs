import {expect,test} from '@playwright/test';
import fs from 'node:fs/promises';
const dir='docs/evidence/adaptation';
const button=(p,name)=>p.getByRole('button',{name,exact:true});
async function align(p,target){
 const top=p.viewportSize().height<540?70:p.viewportSize().width<760?190:260;
 let lastY;
 for(let i=0;i<35;i++){
  const b=await target.boundingBox();if(b&&Math.abs(b.y-top)<35)return;
  if(b&&lastY!=null&&Math.abs(lastY-b.y)<1)return;
  lastY=b?.y;
  await p.mouse.move(p.viewportSize().width*.45,p.viewportSize().height*.6);await p.mouse.wheel(0,b?b.y-top:350);await p.waitForTimeout(120);
 }
}
function report(id,title,kind,teams){const at=new Date(Date.now()-60000).toISOString();return{id,developmentId:id,revision:1,title,summary:'Illustrative report for layout verification. This is not a published update.',source:'Layout fixture',url:'https://example.org/'+id,publishedAt:at,ingestedAt:at,association:'league',kind,teams};}
test('the update section has one lead, distinct follow-ups and a compact reading flow',async({page})=>{
 test.setTimeout(150000);const errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/EXCEPTION CAUGHT|RenderFlex overflowed/.test(m.text()))errors.push(m.text());});
 await page.addInitScript(()=>{localStorage.setItem('quantlay.brandImprinted.v1','yes');localStorage.setItem('quantlay.appearance.v1','dark');});
 const reports=[report('weather','Weather bulletin — layout fixture','conditions',['DEN','KC']),report('receiver','Receiver update — layout fixture','availability',['KC'])];
 await page.route('https://quantlay-feed.test/**',r=>r.fulfill({contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({object:'QuantlayLiveFeedV1',lastSuccessAt:new Date().toISOString(),freshForSeconds:120,healthy:true,reports,scores:[],prices:[]})}));
 await page.route('https://api.open-meteo.com/**',r=>r.abort());
 await page.setViewportSize({width:1440,height:1100});await page.goto('/');await button(page,'Games').waitFor({timeout:60000});await button(page,'Games').click();await page.getByRole('heading',{name:'Denver at Kansas City',exact:true}).waitFor();
 const win=page.getByRole('checkbox',{name:'KC',exact:true});await align(page,win);await win.click();await expect(win).toBeChecked();
 const updates=page.getByRole('group',{name:/^Game updates/});const title=updates;await align(page,title);await expect.poll(()=>updates.ariaSnapshot()).toContain('Weather bulletin — layout fixture');
 await expect(button(page,'Read update')).toHaveCount(1);await page.screenshot({path:`${dir}/after-updates-desktop.png`});
 for(const [width,height] of [[1182,1026],[1920,1080],[2560,1440]]){
  await page.setViewportSize({width,height});await align(page,title);await page.waitForTimeout(200);await page.screenshot({path:`${dir}/after-updates-${width}x${height}.png`});
  const attack=page.getByRole('checkbox',{name:'Denver with the ball',exact:true});await align(page,attack);await page.screenshot({path:`${dir}/after-column-flow-${width}x${height}.png`});
 }
 await align(page,title);
 await button(page,'Next update').click();await expect.poll(()=>updates.ariaSnapshot()).toContain('Receiver update — layout fixture');await expect(page.getByRole('button',{name:/Who shares the receiving work/})).toHaveCount(1);
 await page.setViewportSize({width:390,height:844});await expect(page.getByRole('group',{name:/^Latest updates/})).toHaveCount(0);await align(page,title);await page.screenshot({path:`${dir}/after-updates-phone.png`});
 const all=button(page,'Show 2 reports');await align(page,all);await all.click();await expect(button(page,'Read update')).toHaveCount(2);await button(page,'Show lead update').click();await expect(button(page,'Read update')).toHaveCount(1);
 expect(errors).toEqual([]);await fs.writeFile(`${dir}/updates-cleanup.json`,JSON.stringify({date:new Date().toISOString(),fixture:'Explicit illustrative reports; production feed not changed',viewports:['1440x1100','1182x1026','1920x1080','2560x1440','390x844'],leadReport:true,manualNextKeepsFollowUps:true,growingList:true,errors},null,2));
});
