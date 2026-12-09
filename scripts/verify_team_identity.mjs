import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { flutterBinary } from './flutter.mjs';

const sourceFiles = [
  'lib/theme/quantlay_team_color_theme.dart', 'lib/theme/quantlay_team_identity.dart',
  'lib/theme/quantlay_visual_layers.dart', 'lib/theme/quantlay_theme.dart',
  'lib/theme/quantlay_tactile.dart', 'lib/theme/quantlay_colors.dart',
  'lib/theme.dart', 'lib/design_system.dart',
  'lib/widgets/player_portrait.dart', 'lib/widgets/team_identity_mark.dart',
  'lib/widgets/win_chance_track.dart', 'lib/features/homepage/featured_game_hero.dart',
  'lib/features/workspace/players_panel.dart', 'lib/features/workspace/game_brief.dart',
  'lib/features/players/player_directory_list.dart',
  'test/team_identity_theme_test.dart', 'test/team_identity_specimen_test.dart',
  'test/player_directory_test.dart', 'test/matchup_hero_players_test.dart',
];
const evidence = 'docs/evidence';
await mkdir(evidence, {recursive:true});
async function fingerprints() {
  return Object.fromEntries(await Promise.all(sourceFiles.map(async file => [file, createHash('sha256').update(await readFile(file)).digest('hex')])));
}
const before = await fingerprints();
const commands = [
  ['analyzer', ['analyze', ...sourceFiles]],
  ['contracts', ['test', 'test/team_identity_theme_test.dart', 'test/team_identity_specimen_test.dart', 'test/player_directory_test.dart', 'test/matchup_hero_players_test.dart', '--reporter', 'expanded']],
];
const checks=[];
for (const [name,args] of commands) {
  const result=spawnSync(flutterBinary(),args,{
    encoding:'utf8', maxBuffer:8*1024*1024,
    env:{...process.env,QUANTLAY_IDENTITY_EVIDENCE:`${evidence}/team-identity-matrix.json`,QUANTLAY_IDENTITY_SPECIMENS:`${evidence}/team-identity-specimens`},
  });
  const log=`${result.stdout ?? ''}${result.stderr ?? ''}${result.error ? '\n'+result.error.message : ''}`;
  const file=`${evidence}/team-identity-${name}.log`;
  await writeFile(file,log);
  checks.push({name,command:[flutterBinary(),...args],exitCode:result.status,log:file});
  console.log(`${name}: ${result.status===0?'passed':'FAILED'} · ${file}`);
  if(result.status!==0){console.error(log);break;}
}
const after=await fingerprints();
const stable=JSON.stringify(before)===JSON.stringify(after);
const matrix=JSON.parse(await readFile(`${evidence}/team-identity-matrix.json`));
const receipt={
  verifiedAt:new Date().toISOString(),
  passed:stable&&checks.length===commands.length&&checks.every(x=>x.exitCode===0),
  sourceStable:stable,scope:'Team identity policy, consumers and rendered specimens; not the whole repository suite.',
  checks,sourceSha256:after,
  colorChecks:{combinations:matrix.length,minimumContrast:Math.min(...matrix.map(x=>x.contrast)),maximumHueDriftDegrees:Math.max(...matrix.map(x=>x.hueDrift)),maximumChroma:Math.max(...matrix.map(x=>x.chroma))},
};
await writeFile(`${evidence}/team-identity-verification.json`,JSON.stringify(receipt,null,2)+'\n');
if(!receipt.passed)process.exitCode=1;
