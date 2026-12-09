import {readFileSync, writeFileSync, mkdirSync, readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';

const output='docs/evidence';mkdirSync(output,{recursive:true});
const inputs=[
  'lib/main.dart','lib/design_system.dart','lib/theme.dart',
  ...readdirSync('lib/theme').filter(f=>f.endsWith('.dart')).map(f=>'lib/theme/'+f),
  'lib/widgets/quantlay_carousel.dart','lib/widgets/site_action.dart','lib/widgets/meaningful_shapes.dart',
  'lib/widgets/win_chance_track.dart','lib/widgets/scroll_field.dart','lib/widgets/player_portrait.dart',
  'lib/widgets/conversation_dock.dart','lib/layout/compact_layout.dart',
  'lib/features/homepage/featured_game_header.dart','lib/features/homepage/featured_game_hero.dart',
  'lib/features/explorer/game_question_controls.dart','lib/features/explorer/game_outcome_explorer.dart',
  'lib/features/markets/market_chart_spec.dart','lib/features/workspace/players_panel.dart','lib/features/workspace/game_brief.dart',
  'renderer/market_charts.js','test/site_mechanics_test.dart','test/site_mechanics_specimen_test.dart','test/theme_test.dart',
  'tests/market-charts.test.mjs',
];
function fingerprint(path){return {path,sha256:createHash('sha256').update(readFileSync(path)).digest('hex')};}
const before=inputs.map(fingerprint);
const receipt={started:new Date().toISOString(),deployment:'not performed',inputs:before,checks:[]};
function run(name,command,args,env={}){
  const result=spawnSync(command,args,{encoding:'utf8',maxBuffer:40*1024*1024,env:{...process.env,...env}});
  const text=(result.stdout??'')+(result.stderr??'');
  const log=join(output,`site-mechanics-${name}.log`);writeFileSync(log,text);
  const flutter=text.match(/\+(\d+): All tests passed!/), node=text.match(/# pass (\d+)/);
  receipt.checks.push({name,command:[command,...args],exitCode:result.status,passedTests:Number(flutter?.[1]??node?.[1]??0),log});
  console.log(`${name}: ${result.status===0?'passed':'FAILED'}${flutter||node?` (${flutter?.[1]??node?.[1]} tests)`:''} — ${log}`);
  if(result.status!==0) console.log(text.slice(-4500));
}
run('analyzer','node',['scripts/flutter.mjs','analyze','lib/theme','lib/widgets/site_action.dart','lib/widgets/meaningful_shapes.dart',
  'lib/widgets/quantlay_carousel.dart','lib/widgets/scroll_field.dart','lib/widgets/win_chance_track.dart','lib/widgets/player_portrait.dart',
  'lib/features/markets/market_chart_spec.dart','lib/features/explorer/game_question_controls.dart','test/site_mechanics_test.dart','test/site_mechanics_specimen_test.dart']);
run('contracts','node',['scripts/flutter.mjs','test','test/site_mechanics_test.dart','test/site_mechanics_specimen_test.dart',
  'test/theme_test.dart','test/carousel_treatment_test.dart','test/scroll_policy_test.dart','test/hero_palette_test.dart',
  'test/typography_contract_test.dart','test/inherited_families_test.dart','test/market_probability_test.dart','test/week_results_test.dart','--reporter','expanded'],
  {QUANTLAY_MECHANICS_SPECIMENS:join(output,'site-mechanics-specimens')});
run('renderer','node',['--test','tests/market-charts.test.mjs']);
receipt.changedDuringChecks=before.filter(f=>fingerprint(f.path).sha256!==f.sha256).map(f=>f.path);
receipt.sitePalette=fingerprint('lib/theme/quantlay_colors.dart');
receipt.specimens=readdirSync(join(output,'site-mechanics-specimens')).filter(f=>f.endsWith('.png')).map(f=>fingerprint(join(output,'site-mechanics-specimens',f)));
receipt.finished=new Date().toISOString();
receipt.passed=receipt.checks.every(c=>c.exitCode===0)&&receipt.changedDuringChecks.length===0;
writeFileSync(join(output,'site-mechanics-verification.json'),JSON.stringify(receipt,null,2)+'\n');
if(!receipt.passed)process.exitCode=1;
