// Collects every translatable string in lib/ and keeps assets/i18n/*.json in step.
//
//   node tool/i18n/extract.mjs                 key list + report of what each language lacks
//   node tool/i18n/extract.mjs --missing       also writes tool/i18n/missing/<code>.json (English → "")
//   node tool/i18n/extract.mjs --merge <dir>   merges <dir>/<code>.json translations into assets/i18n
//   node tool/i18n/extract.mjs --check         exit 1 on problems (used by test/i18n_test.dart)
//
// A translatable string is a Dart string literal (or adjacent literals) followed
// by `.tr` or `.trf(`. Keys are the English text, after Dart escapes are read.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const lib = path.join(root, 'lib');
const assets = path.join(root, 'assets/i18n');
const languages = ['es', 'fr', 'de', 'it', 'pt', 'zh-CN', 'ja', 'ko', 'ar', 'ru', 'hi', 'nl', 'tr', 'pl', 'vi'];

const args = process.argv.slice(2);

function dartFiles(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) return dartFiles(p);
    return e.name.endsWith('.dart') && !e.name.endsWith('.g.dart') ? [p] : [];
  });
}

/** Reads the Dart literal starting at s[i] (a quote, maybe after r). Returns {value, end, interp}. */
function readLiteral(s, i) {
  let raw = false;
  if (s[i] === 'r') { raw = true; i++; }
  const q = s[i];
  const triple = s.substr(i, 3) === q.repeat(3);
  const close = triple ? q.repeat(3) : q;
  let j = i + close.length;
  let out = '';
  let interp = false;
  const exprs = []; // [start, end) of each ${...} body, scanned again for .tr of its own
  while (j < s.length) {
    if (s.startsWith(close, j)) return { value: out, end: j + close.length, interp, exprs };
    const c = s[j];
    if (!triple && c === '\n') return null;
    if (c === '\\' && !raw) {
      const n = s[j + 1];
      const map = { n: '\n', t: '\t', r: '\r', b: '\b', f: '\f', v: '\v', '0': '\0' };
      if (n in map) { out += map[n]; j += 2; continue; }
      if (n === 'u') {
        const m = s.slice(j).match(/^\\u\{([0-9a-fA-F]+)\}|^\\u([0-9a-fA-F]{4})/);
        if (m) { out += String.fromCodePoint(parseInt(m[1] ?? m[2], 16)); j += m[0].length; continue; }
      }
      if (n === 'x') { out += String.fromCharCode(parseInt(s.substr(j + 2, 2), 16)); j += 4; continue; }
      out += n; j += 2; continue;
    }
    if (c === '$' && !raw) {
      interp = true;
      if (s[j + 1] === '{') {
        // Skip the expression, which may hold strings and braces of its own.
        let depth = 0;
        let k = j + 1;
        while (k < s.length) {
          const d = s[k];
          if (d === '{') depth++;
          else if (d === '}') { depth--; if (depth === 0) { k++; break; } }
          else if (d === "'" || d === '"') { const inner = readLiteral(s, k); if (!inner) return null; k = inner.end; continue; }
          k++;
        }
        exprs.push([j + 2, k - 1]);
        out += s.slice(j, k); j = k; continue;
      }
    }
    out += c; j++;
  }
  return null;
}

/** Finds `<literal> [<literal>...] .tr` / `.trf(` occurrences. */
function extract(file) {
  const s = fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
  const found = [];
  const problems = [];
  scan(s, 0, s.length, file, found, problems);
  return { found, problems };
}

/** Walks s[from, to) token by token over string literals and comments, so quotes
 * in comments don't confuse us; recurses into ${...} bodies. */
function scan(s, from, to, file, found, problems) {
  let i = from;
  let run = null; // {value, start, interp}
  let marked = false; // a /*tr*/ before the literal: const data translated later with `value.tr`
  const flush = () => { run = null; };
  while (i < to) {
    const c = s[i];
    if (s.startsWith('//', i)) { const e = s.indexOf('\n', i); i = e < 0 ? s.length : e; continue; }
    if (s.startsWith('/*tr*/', i)) { marked = true; i += 6; continue; }
    if (s.startsWith('/*', i)) { const e = s.indexOf('*/', i + 2); i = e < 0 ? s.length : e + 2; continue; }
    const isRaw = c === 'r' && (s[i + 1] === "'" || s[i + 1] === '"') && !/[A-Za-z0-9_$]/.test(s[i - 1] ?? '');
    if (c === "'" || c === '"' || isRaw) {
      const lit = readLiteral(s, i);
      if (!lit) { i++; flush(); continue; }
      for (const [a, b] of lit.exprs) scan(s, a, b, file, found, problems);
      run =run ? { value: run.value + lit.value, start: run.start, interp: run.interp || lit.interp } : { value: lit.value, start: i, interp: lit.interp };
      i = lit.end;
      // Whitespace then another literal keeps the run going.
      const ws = s.slice(i).match(/^\s*/)[0];
      const after = s.slice(i + ws.length);
      if (/^(r?['"])/.test(after)) { i += ws.length; continue; }
      const m = after.match(/^\.(trf?)\b(\s*\()?/);
      const wasMarked = marked;
      marked = false;
      if (wasMarked || (m && (m[1] === 'tr' ? !m[2] : !!m[2]))) {
        const line = s.slice(0, run.start).split('\n').length;
        if (run.interp) problems.push(`${path.relative(root, file)}:${line}: $ interpolation inside a translated string: use .trf({...})`);
        else found.push({ key: run.value, where: `${path.relative(root, file)}:${line}` });
      }
      flush();
      continue;
    }
    if (!/\s/.test(c)) { flush(); marked = false; }
    i++;
  }
}

const keys = new Map();
const problems = [];
for (const f of dartFiles(lib)) {
  const r = extract(f);
  problems.push(...r.problems);
  for (const { key, where } of r.found) {
    if (!key.trim()) continue;
    if (!keys.has(key)) keys.set(key, where);
  }
}
const sorted = [...keys.keys()].sort();
fs.mkdirSync(assets, { recursive: true });
fs.writeFileSync(path.join(root, 'tool/i18n/en.json'), JSON.stringify(Object.fromEntries(sorted.map((k) => [k, keys.get(k)])), null, 2) + '\n');

const placeholders = (t) => [...t.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join(',');

function readLang(code) {
  const p = path.join(assets, `${code}.json`);
  return fs.existsSync(p) ? JSON.parse(fs.readFileSync(p, 'utf8')) : {};
}
function writeLang(code, map) {
  // Only keys still used, in key order.
  const out = {};
  for (const k of sorted) if (map[k]) out[k] = map[k];
  fs.writeFileSync(path.join(assets, `${code}.json`), JSON.stringify(out, null, 1) + '\n');
}

const mergeAt = args.indexOf('--merge');
if (mergeAt >= 0) {
  const dir = path.resolve(args[mergeAt + 1]);
  for (const code of languages) {
    const p = path.join(dir, `${code}.json`);
    if (!fs.existsSync(p)) continue;
    const incoming = JSON.parse(fs.readFileSync(p, 'utf8'));
    const map = readLang(code);
    let added = 0;
    for (const [k, v] of Object.entries(incoming)) {
      if (typeof v !== 'string' || !v || !keys.has(k)) continue;
      if (placeholders(k) !== placeholders(v)) { problems.push(`${code}: placeholders differ for ${JSON.stringify(k)}`); continue; }
      map[k] = v; added++;
    }
    writeLang(code, map);
    console.log(`merged ${code}: ${added}`);
  }
}

const missingDir = path.join(root, 'tool/i18n/missing');
if (args.includes('--missing')) fs.rmSync(missingDir, { recursive: true, force: true });
let lacking = 0;
for (const code of languages) {
  const map = readLang(code);
  for (const [k, v] of Object.entries(map)) {
    if (keys.has(k) && placeholders(k) !== placeholders(v)) problems.push(`${code}: placeholders differ for ${JSON.stringify(k)}`);
  }
  if (mergeAt < 0) writeLang(code, map); // prune keys no longer in use
  const missing = sorted.filter((k) => !map[k]);
  lacking += missing.length;
  if (args.includes('--missing') && missing.length) {
    fs.mkdirSync(missingDir, { recursive: true });
    fs.writeFileSync(path.join(missingDir, `${code}.json`), JSON.stringify(Object.fromEntries(missing.map((k) => [k, ''])), null, 1) + '\n');
  }
  console.log(`${code.padEnd(6)} ${sorted.length - missing.length}/${sorted.length}`);
}
console.log(`${sorted.length} strings`);
for (const p of problems) console.log('PROBLEM ' + p);
if (args.includes('--check') && (problems.length || lacking)) process.exit(1);
