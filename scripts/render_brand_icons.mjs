// Raster fallbacks from the same vector used for the browser/app icon.
import { chromium } from '@playwright/test';
import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('../', import.meta.url));
await mkdir(`${root}web/icons`, {recursive:true});
const browser = await chromium.launch({headless:true});
try {
  for (const [extent, file, source] of [
    [16, 'favicon-16.png', 'favicon.svg'],
    [32, 'favicon-32.png', 'favicon.svg'],
    [180, 'apple-touch-icon.png', 'app-icon.svg'],
    [192, 'icon-192.png', 'app-icon.svg'],
    [512, 'icon-512.png', 'app-icon.svg'],
  ]) {
    const page = await browser.newPage({viewport:{width:extent,height:extent},deviceScaleFactor:1});
    const svg = await readFile(`${root}web/${source}`, 'utf8');
    await page.setContent(`<style>html,body{margin:0;background:transparent}svg{display:block;width:100vw;height:100vh}</style>${svg}`);
    await page.screenshot({path:`${root}web/icons/${file}`,omitBackground:true});
    await page.close();
  }
} finally { await browser.close(); }
console.log('Rendered browser and app icon fallbacks.');
