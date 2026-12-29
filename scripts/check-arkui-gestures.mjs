#!/usr/bin/env node
/**
 * Anti-regression guard for HarmonyOS ArkUI declarative gestures.
 *
 * ArkTS ets-loader ONLY compiles inline gesture literals directly inside
 * .gesture(...), .parallelGesture(...), and .priorityGesture(...).
 * Passing a helper method call, variable, or ternary expression compiles without
 * error but silently emits empty `Gesture.create(...); Gesture.pop();` shells!
 *
 * Usage:
 *   node scripts/check-arkui-gestures.mjs
 *   node scripts/check-arkui-gestures.mjs --verify-compiled
 */

import fs from 'node:fs';
import path from 'node:path';

const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const SRC_DIR = path.join(ROOT, 'entry', 'src', 'main', 'ets');
const BUILD_CACHE_DIR = path.join(ROOT, 'entry', 'build', 'default', 'cache');

const VALID_GESTURE_LITERAL = /^(TapGesture|LongPressGesture|PanGesture|PinchGesture|RotationGesture|SwipeGesture|GestureGroup)\s*\(/;
const GESTURE_MODIFIER_RE = /\.(gesture|parallelGesture|priorityGesture)\s*\(/g;

function walkFiles(dir, extList, out = []) {
  if (!fs.existsSync(dir)) { return out; }
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkFiles(full, extList, out);
    } else if (extList.some((ext) => entry.name.endsWith(ext))) {
      out.push(full);
    }
  }
  return out;
}

function stripCommentsPreserveLines(src) {
  let out = '';
  let i = 0;
  let inSingle = false;
  let inDouble = false;
  let inTemplate = false;
  while (i < src.length) {
    const ch = src[i];
    const next = src[i + 1];
    if (!inSingle && !inDouble && !inTemplate) {
      if (ch === '/' && next === '/') {
        while (i < src.length && src[i] !== '\n') { out += ' '; i++; }
        continue;
      }
      if (ch === '/' && next === '*') {
        out += '  ';
        i += 2;
        while (i < src.length && !(src[i] === '*' && src[i + 1] === '/')) {
          out += src[i] === '\n' ? '\n' : ' ';
          i++;
        }
        if (i < src.length) { out += '  '; i += 2; }
        continue;
      }
    }
    if (ch === '\\' && (inSingle || inDouble || inTemplate)) {
      out += ch + (next ?? '');
      i += 2;
      continue;
    }
    if (ch === "'" && !inDouble && !inTemplate) { inSingle = !inSingle; }
    else if (ch === '"' && !inSingle && !inTemplate) { inDouble = !inDouble; }
    else if (ch === '`' && !inSingle && !inDouble) { inTemplate = !inTemplate; }
    out += ch;
    i++;
  }
  return out;
}

function lineNumberAt(text, idx) {
  let line = 1;
  for (let i = 0; i < idx; i++) {
    if (text.charCodeAt(i) === 10) { line++; }
  }
  return line;
}

const errors = [];
let checkedModifiers = 0;
let browserToolbarInlinePanCount = 0;

for (const file of walkFiles(SRC_DIR, ['.ets'])) {
  const rel = path.relative(ROOT, file);
  const raw = fs.readFileSync(file, 'utf8');
  const cleaned = stripCommentsPreserveLines(raw);
  GESTURE_MODIFIER_RE.lastIndex = 0;
  let match;
  while ((match = GESTURE_MODIFIER_RE.exec(cleaned)) !== null) {
    checkedModifiers++;
    const argStart = match.index + match[0].length;
    const argHead = cleaned.slice(argStart, argStart + 120).trimStart();
    if (!VALID_GESTURE_LITERAL.test(argHead)) {
      const line = lineNumberAt(cleaned, match.index);
      const snippet = argHead.split('\n')[0].slice(0, 80);
      errors.push(
        `[NON-INLINE GESTURE] ${rel}:${line} — .${match[1]}(...) must receive an inline ArkUI gesture literal ` +
        `(e.g. PanGesture(...)), NOT a helper call, variable, or ternary expression. Found: ${snippet}`
      );
    } else if (rel.endsWith('BrowserToolbar.ets') && argHead.startsWith('PanGesture(')) {
      browserToolbarInlinePanCount++;
    }
  }
}

if (browserToolbarInlinePanCount < 5) {
  errors.push(
    `[MISSING TOOLBAR GESTURES] Expected >= 5 inline PanGesture(...) bindings in BrowserToolbar.ets ` +
    `(native bottom/side + fallback bottom/side + fixed top/bottom), found ${browserToolbarInlinePanCount}.`
  );
}

if (process.argv.includes('--verify-compiled')) {
  const compiledFiles = walkFiles(BUILD_CACHE_DIR, ['.ts', '.js']);
  const emptyGestureRe = /Gesture\.create\([^)]*\);\s*\r?\n\s*(?:globalThis\.)?Gesture\.pop\(\);/g;
  for (const file of compiledFiles) {
    const content = fs.readFileSync(file, 'utf8');
    emptyGestureRe.lastIndex = 0;
    let m;
    while ((m = emptyGestureRe.exec(content)) !== null) {
      const rel = path.relative(ROOT, file);
      const line = lineNumberAt(content, m.index);
      errors.push(`[EMPTY COMPILED GESTURE] ${rel}:${line} — ets-loader emitted an empty Gesture.create()/Gesture.pop() shell!`);
    }
  }
}

if (errors.length > 0) {
  console.error('ArkUI Gesture Guard FAILED:\n' + errors.map((e) => '  - ' + e).join('\n'));
  process.exit(1);
}

console.log(
  `ArkUI Gesture Guard PASSED: ${checkedModifiers} gesture modifier(s) verified inline ` +
  `(BrowserToolbar inline PanGestures: ${browserToolbarInlinePanCount}).`
);
