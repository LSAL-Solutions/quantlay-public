import { build } from 'esbuild';
import { dirname, join } from 'node:path';
import { flutterBinary } from './flutter.mjs';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
const exec = promisify(execFile);
import { mkdir, copyFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

export async function buildExplorer() {
  await mkdir('web/explorer', { recursive: true });
  await exec(join(dirname(flutterBinary()), 'dart'), ['compile', 'js', '-O2', '--no-source-maps', '-o', 'web/explorer/forecast_worker.js', 'lib/features/calculations/forecast_worker_entry.dart']);
  await build({
    entryPoints: ['renderer/explorer.js'], bundle: true, minify: true,
    format: 'iife', target: ['es2022'], outfile: 'web/explorer/renderer.js',
    legalComments: 'eof',
  });
  await build({entryPoints:['renderer/market_charts.js'],bundle:true,minify:true,format:'iife',target:['es2022'],outfile:'web/explorer/market_charts.js',legalComments:'eof'});
  await exec('node', ['node_modules/@tailwindcss/cli/dist/index.mjs','-i','renderer/conversation.css','-o','renderer/conversation.generated.css','--minify']);
  await build({entryPoints:['renderer/conversation_bridge.tsx'],bundle:true,minify:true,format:'iife',target:['es2022'],outfile:'web/explorer/conversation.js',legalComments:'eof',loader:{'.css':'text'},jsx:'automatic',alias:{'@/lib/utils':'./renderer/tool-ui/utils.ts','@/components/ui':'./renderer/conversation-ui/components/ui'},define:{'process.env.NODE_ENV':'"production"'}});
  await copyFile('renderer/tool-ui/LICENSE','web/explorer/TOOL-UI-LICENSE.txt');
  await copyFile('node_modules/three/LICENSE', 'web/explorer/THREE-LICENSE.txt');
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await buildExplorer();
}
