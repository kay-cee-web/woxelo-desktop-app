// Splits what each language lacks into numbered chunks for translators, and
// merges the translated chunks back. Run extract.mjs first.
//
//   node tool/i18n/chunks.mjs export [codes...]   → tool/i18n/work/<code>/in_NN.txt
//   node tool/i18n/chunks.mjs import [codes...]   ← tool/i18n/work/<code>/out_NN.txt
//
// Chunk lines are `id<TAB>text`; a newline inside a string is written `\n`,
// a tab `\t`, a backslash `\\`. Translators write the same ids in out_NN.txt.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const all = ['es', 'fr', 'de', 'it', 'pt', 'zh-CN', 'ja', 'ko', 'ar', 'ru', 'hi', 'nl', 'tr', 'pl', 'vi'];
const [mode, ...rest] = process.argv.slice(2);
const codes = rest.length ? rest : all;
const SIZE = 350;

const keys = Object.keys(JSON.parse(fs.readFileSync(path.join(root, 'tool/i18n/en.json'), 'utf8')));
const langFile = (c) => path.join(root, 'assets/i18n', `${c}.json`);
const readLang = (c) => (fs.existsSync(langFile(c)) ? JSON.parse(fs.readFileSync(langFile(c), 'utf8')) : {});
const enc = (s) => s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\t/g, '\\t').replace(/\r/g, '\\r');
const dec = (s) => s.replace(/\\(\\|n|t|r)/g, (_, c) => ({ '\\': '\\', n: '\n', t: '\t', r: '\r' })[c]);
const holes = (t) => [...t.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join(',');

for (const code of codes) {
  const dir = path.join(root, 'tool/i18n/work', code);
  if (mode === 'export') {
    fs.rmSync(dir, { recursive: true, force: true });
    const have = readLang(code);
    const missing = keys.filter((k) => !have[k]);
    if (!missing.length) { console.log(`${code}: complete`); continue; }
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'ids.json'), JSON.stringify(missing));
    for (let i = 0; i < missing.length; i += SIZE) {
      const n = String(i / SIZE).padStart(2, '0');
      const lines = missing.slice(i, i + SIZE).map((k, j) => `${i + j}\t${enc(k)}`);
      fs.writeFileSync(path.join(dir, `in_${n}.txt`), lines.join('\n') + '\n');
    }
    console.log(`${code}: ${missing.length} strings in ${Math.ceil(missing.length / SIZE)} chunks`);
  } else if (mode === 'import') {
    if (!fs.existsSync(path.join(dir, 'ids.json'))) continue;
    const ids = JSON.parse(fs.readFileSync(path.join(dir, 'ids.json'), 'utf8'));
    const map = readLang(code);
    let ok = 0;
    const bad = [];
    for (const f of fs.readdirSync(dir).filter((f) => /^out_\d+\.txt$/.test(f)).sort()) {
      for (const line of fs.readFileSync(path.join(dir, f), 'utf8').replace(/\r\n/g, '\n').split('\n')) {
        const m = line.match(/^(\d+)\t(.*)$/);
        if (!m) { if (line.trim()) bad.push(`${f}: unreadable line ${JSON.stringify(line.slice(0, 60))}`); continue; }
        const key = ids[+m[1]];
        const value = dec(m[2]);
        if (key === undefined) { bad.push(`${f}: unknown id ${m[1]}`); continue; }
        if (!value.trim()) continue;
        if (holes(key) !== holes(value)) { bad.push(`${f}: id ${m[1]} placeholders differ: ${JSON.stringify(value)}`); continue; }
        map[key] = value;
        ok++;
      }
    }
    const out = {};
    for (const k of keys) if (map[k]) out[k] = map[k];
    fs.writeFileSync(langFile(code), JSON.stringify(out, null, 1) + '\n');
    console.log(`${code}: merged ${ok}, now ${Object.keys(out).length}/${keys.length}`);
    for (const b of bad) console.log(`  PROBLEM ${b}`);
  }
}
