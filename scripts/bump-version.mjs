#!/usr/bin/env node
/**
 * Bump Molly Browser release version and monotonic HarmonyOS versionCode/build number.
 * Formula: versionCode = major * 1_000_000 + minor * 10_000 + patch * 100 + build
 *
 * Usage:
 *   node scripts/bump-version.mjs build   # 1.1.0 (build 1 -> 2, versionCode 1010001 -> 1010002)
 *   node scripts/bump-version.mjs patch   # 1.1.0 -> 1.1.1 (build 1, versionCode 1010101)
 *   node scripts/bump-version.mjs minor   # 1.1.0 -> 1.2.0 (build 1, versionCode 1020001)
 *   node scripts/bump-version.mjs major   # 1.1.0 -> 2.0.0 (build 1, versionCode 2000001)
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const appJsonPath = path.join(root, 'AppScope', 'app.json5');
const appVersionPath = path.join(root, 'entry', 'src', 'main', 'ets', 'model', 'AppVersion.ets');

const mode = (process.argv[2] || 'build').toLowerCase();
if (!['build', 'patch', 'minor', 'major'].includes(mode)) {
  console.error('Usage: node scripts/bump-version.mjs [build|patch|minor|major]');
  process.exit(1);
}

const appJsonRaw = fs.readFileSync(appJsonPath, 'utf8');
const nameMatch = appJsonRaw.match(/"versionName"\s*:\s*"(\d+)\.(\d+)\.(\d+)"/);
const codeMatch = appJsonRaw.match(/"versionCode"\s*:\s*(\d+)/);
if (!nameMatch || !codeMatch) {
  console.error('Failed to parse versionName/versionCode in AppScope/app.json5');
  process.exit(1);
}

let major = Number(nameMatch[1]);
let minor = Number(nameMatch[2]);
let patch = Number(nameMatch[3]);
const prevCode = Number(codeMatch[1]);
let build = prevCode % 100;

if (mode === 'major') { major += 1; minor = 0; patch = 0; build = 1; }
else if (mode === 'minor') { minor += 1; patch = 0; build = 1; }
else if (mode === 'patch') { patch += 1; build = 1; }
else { build += 1; if (build >= 100) { patch += 1; build = 1; } }

const nextName = `${major}.${minor}.${patch}`;
const nextCode = major * 1_000_000 + minor * 10_000 + patch * 100 + build;
if (nextCode <= prevCode) {
  console.error(`Computed versionCode (${nextCode}) is not greater than previous (${prevCode})`);
  process.exit(1);
}

const updatedAppJson = appJsonRaw
  .replace(/"versionCode"\s*:\s*\d+/, `"versionCode": ${nextCode}`)
  .replace(/"versionName"\s*:\s*"[^"]+"/, `"versionName": "${nextName}"`);
fs.writeFileSync(appJsonPath, updatedAppJson, 'utf8');

const appVersionSrc = `// Single source of truth for Molly Browser release version & build metadata.
// Maintained in lockstep with AppScope/app.json5 via scripts/bump-version.mjs.
export class AppVersion {
  public static readonly APP_NAME_EN: string = 'Molly';
  public static readonly APP_NAME_ZH: string = '茉莉浏览器';
  public static readonly VERSION_NAME: string = '${nextName}';
  public static readonly BUILD_NUMBER: number = ${build};
  public static readonly VERSION_CODE: number = ${nextCode};
  public static readonly UA_TOKEN: string = \`Molly/\${AppVersion.VERSION_NAME}\`;
  public static readonly DISPLAY_VERSION: string = \`v\${AppVersion.VERSION_NAME} (Build \${AppVersion.VERSION_CODE})\`;
}
`;
fs.writeFileSync(appVersionPath, appVersionSrc, 'utf8');

console.log(`Bumped Molly Browser: v${nextName} (Build ${build}, versionCode ${nextCode})`);
