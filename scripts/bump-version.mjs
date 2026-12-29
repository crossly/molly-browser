#!/usr/bin/env node
/**
 * Bump Molly Browser release version using CalVer (https://calver.org/): YYYY.0M.0D.MICRO
 * and monotonic 32-bit HarmonyOS versionCode.
 *
 * Formula:
 *   versionName = YYYY.0M.0D.MICRO  (e.g. 2026.12.29.0, 2026.01.05.1)
 *   versionCode = YYYY * 1_000_000 + MM * 10_000 + DD * 100 + MICRO  (<= 2_147_483_647)
 *
 * Usage:
 *   node scripts/bump-version.mjs                          # auto: today's YYYY.0M.0D.0, or MICRO+1 if already today
 *   node scripts/bump-version.mjs micro                    # increment MICRO on current CalVer date (or today.0 if legacy)
 *   node scripts/bump-version.mjs --date=2026-12-29        # auto bump using an explicit calendar date
 *   node scripts/bump-version.mjs --set=2026.12.29.0       # set an explicit CalVer version (must stay monotonic)
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const MAX_VERSION_CODE = 2_147_483_647;
const CALVER_RE = /^(\d{4})\.(0[1-9]|1[0-2])\.(0[1-9]|[12]\d|3[01])\.(\d{1,2})$/;
const ISO_DATE_RE = /^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const appJsonPath = path.join(root, 'AppScope', 'app.json5');
const appVersionPath = path.join(root, 'entry', 'src', 'main', 'ets', 'model', 'AppVersion.ets');

function pad2(n) {
  return String(n).padStart(2, '0');
}

function isValidCalendarDate(year, month, day) {
  const dt = new Date(Date.UTC(year, month - 1, day));
  return dt.getUTCFullYear() === year && (dt.getUTCMonth() + 1) === month && dt.getUTCDate() === day;
}

function formatTodayLocal() {
  const now = new Date();
  return {
    year: now.getFullYear(),
    month: now.getMonth() + 1,
    day: now.getDate()
  };
}

function computeVersionCode(year, month, day, micro) {
  return year * 1_000_000 + month * 10_000 + day * 100 + micro;
}

const args = process.argv.slice(2);
let mode = 'auto';
let dateOverride = '';
let explicitSet = '';

for (const arg of args) {
  if (arg === 'auto' || arg === 'today' || arg === 'calver' || arg === 'micro') {
    mode = arg;
  } else if (arg.startsWith('--date=')) {
    dateOverride = arg.slice('--date='.length).trim();
  } else if (arg.startsWith('--set=')) {
    explicitSet = arg.slice('--set='.length).trim();
  } else if (arg === '-h' || arg === '--help') {
    console.log('Usage: node scripts/bump-version.mjs [auto|micro] [--date=YYYY-MM-DD] [--set=YYYY.0M.0D.MICRO]');
    process.exit(0);
  } else {
    console.error(`Unknown argument: ${arg}`);
    console.error('Usage: node scripts/bump-version.mjs [auto|micro] [--date=YYYY-MM-DD] [--set=YYYY.0M.0D.MICRO]');
    process.exit(1);
  }
}

const appJsonRaw = fs.readFileSync(appJsonPath, 'utf8');
const nameMatch = appJsonRaw.match(/"versionName"\s*:\s*"([^"]+)"/);
const codeMatch = appJsonRaw.match(/"versionCode"\s*:\s*(\d+)/);
if (!nameMatch || !codeMatch) {
  console.error('Failed to parse versionName/versionCode in AppScope/app.json5');
  process.exit(1);
}

const prevName = nameMatch[1].trim();
const prevCode = Number(codeMatch[1]);
const prevCalVer = prevName.match(CALVER_RE);

let nextYear = 0;
let nextMonth = 0;
let nextDay = 0;
let nextMicro = 0;

if (explicitSet.length > 0) {
  const m = explicitSet.match(CALVER_RE);
  if (!m) {
    console.error(`Invalid CalVer format "${explicitSet}". Expected YYYY.0M.0D.MICRO (e.g. 2026.12.29.0).`);
    process.exit(1);
  }
  nextYear = Number(m[1]);
  nextMonth = Number(m[2]);
  nextDay = Number(m[3]);
  nextMicro = Number(m[4]);
} else if (mode === 'micro' && prevCalVer) {
  nextYear = Number(prevCalVer[1]);
  nextMonth = Number(prevCalVer[2]);
  nextDay = Number(prevCalVer[3]);
  nextMicro = Number(prevCalVer[4]) + 1;
} else {
  let target = formatTodayLocal();
  if (dateOverride.length > 0) {
    const dm = dateOverride.match(ISO_DATE_RE);
    if (!dm) {
      console.error(`Invalid --date "${dateOverride}". Expected YYYY-MM-DD.`);
      process.exit(1);
    }
    target = { year: Number(dm[1]), month: Number(dm[2]), day: Number(dm[3]) };
  }
  nextYear = target.year;
  nextMonth = target.month;
  nextDay = target.day;
  if (
    prevCalVer &&
    Number(prevCalVer[1]) === nextYear &&
    Number(prevCalVer[2]) === nextMonth &&
    Number(prevCalVer[3]) === nextDay
  ) {
    nextMicro = Number(prevCalVer[4]) + 1;
  } else {
    nextMicro = 0;
  }
}

if (!isValidCalendarDate(nextYear, nextMonth, nextDay)) {
  console.error(`Invalid calendar date: ${nextYear}-${pad2(nextMonth)}-${pad2(nextDay)}`);
  process.exit(1);
}
if (!Number.isInteger(nextMicro) || nextMicro < 0 || nextMicro > 99) {
  console.error(`MICRO out of range (0..99): ${nextMicro}`);
  process.exit(1);
}

const nextName = `${nextYear}.${pad2(nextMonth)}.${pad2(nextDay)}.${nextMicro}`;
const nextCode = computeVersionCode(nextYear, nextMonth, nextDay, nextMicro);
if (nextCode > MAX_VERSION_CODE) {
  console.error(`Computed versionCode (${nextCode}) exceeds HarmonyOS 32-bit max (${MAX_VERSION_CODE})`);
  process.exit(1);
}
if (nextCode <= prevCode) {
  console.error(`Computed versionCode (${nextCode}) is not greater than previous (${prevCode})`);
  process.exit(1);
}

const updatedAppJson = appJsonRaw
  .replace(/"versionCode"\s*:\s*\d+/, `"versionCode": ${nextCode}`)
  .replace(/"versionName"\s*:\s*"[^"]+"/, `"versionName": "${nextName}"`);
fs.writeFileSync(appJsonPath, updatedAppJson, 'utf8');

const appVersionSrc = `// Single source of truth for Molly Browser release version & build metadata.
// CalVer (https://calver.org/): YYYY.0M.0D.MICRO, synced with AppScope/app.json5 via scripts/bump-version.mjs.
export class AppVersion {
  public static readonly APP_NAME_EN: string = 'Molly Browser';
  public static readonly APP_NAME_ZH: string = '茉莉浏览器';
  public static readonly VERSION_NAME: string = '${nextName}';
  public static readonly BUILD_NUMBER: number = ${nextMicro};
  public static readonly VERSION_CODE: number = ${nextCode};
  public static readonly UA_TOKEN: string = \`Molly/\${AppVersion.VERSION_NAME}\`;
  public static readonly DISPLAY_VERSION: string = \`v\${AppVersion.VERSION_NAME} (Build \${AppVersion.VERSION_CODE})\`;
}
`;
fs.writeFileSync(appVersionPath, appVersionSrc, 'utf8');

console.log(`Bumped Molly Browser (CalVer): v${nextName} (MICRO ${nextMicro}, versionCode ${nextCode})`);
