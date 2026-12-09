import {expect} from '@playwright/test';

export async function switchSavedGame(page, name, direction = 1) {
 const target=page.getByRole('button',{name:new RegExp('^Explore game: '+name.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')+'\\. Saved forecast,')});
 const strip=page.getByLabel('Switch saved game',{exact:true});
 for(let i=0;i<24;i++) {
  const box=await target.count()?await target.boundingBox():null,v=page.viewportSize();
  if(box&&box.width>144&&box.x>12&&box.x+box.width<v.width-12) {
   await target.click();
   await expect(page.getByRole('heading',{name,exact:true})).toBeVisible();
   return;
  }
  const b=await strip.boundingBox();
  if(!b)throw Error('Game switcher is unavailable');
  const start=direction>0?b.x+b.width*.8:b.x+b.width*.2;
  const end=direction>0?b.x+b.width*.2:b.x+b.width*.8;
  await page.mouse.move(start,b.y+b.height/2);await page.mouse.down();await page.mouse.move(end,b.y+b.height/2,{steps:15});await page.mouse.up();await page.waitForTimeout(350);
 }
 throw Error('Could not reveal '+name);
}
