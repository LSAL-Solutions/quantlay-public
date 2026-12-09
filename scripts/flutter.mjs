import { existsSync } from 'node:fs';
import { delimiter, join } from 'node:path';
import { homedir } from 'node:os';
import { spawn } from 'node:child_process';
import { pathToFileURL } from 'node:url';

export function flutterBinary() {
  const executable = process.platform === 'win32' ? 'flutter.bat' : 'flutter';
  const candidates = [
    ...(process.env.FLUTTER_SDK ? [join(process.env.FLUTTER_SDK, 'bin', executable)] : []),
    ...(process.env.PATH || '').split(delimiter).map((folder) => join(folder, executable)),
    join(homedir(), '.local', 'share', 'flutter', 'bin', executable),
  ];
  const binary = candidates.find(existsSync);
  if (!binary) {
    throw new Error('Flutter SDK not found. Install Flutter, add it to PATH, or set FLUTTER_SDK to its directory.');
  }
  return binary;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const child = spawn(flutterBinary(), process.argv.slice(2), { stdio: 'inherit' });
  child.on('error', (error) => { console.error(error.message); process.exitCode = 1; });
  child.on('exit', (code) => { process.exitCode = code ?? 1; });
  for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => child.kill(signal));
}
