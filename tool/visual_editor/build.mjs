// Bundles the web app's own click-to-edit (src/app/(components)/react-site/live)
// into assets/visual_editor, which the desktop loads in WebView2.
//
//   node tool/visual_editor/build.mjs [path to the weviy repo]
//
// Run it again whenever that folder changes on the web. It needs weviy's
// node_modules installed; nothing is added to this project.

import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const weviy = path.resolve(process.argv[2] || process.env.WEVIY_DIR || path.join(root, '../../Netsprin/weviy'));
const out = path.join(root, 'assets/visual_editor');
const modules = path.join(weviy, 'node_modules');
const require = createRequire(pathToFileURL(path.join(weviy, 'package.json')));
const esbuild = require('esbuild-wasm');

const stubs = {
  '@/lib/axios': 'stubs/axios.js',
  '@/app/(components)/image-picker': 'stubs/imagePicker.js',
  '@/app/(components)/ImageGallery': 'stubs/ImageGallery.jsx',
};

const resolveFile = (base) => {
  for (const suffix of ['', '.js', '.jsx', '/index.js', '/index.jsx']) {
    const file = base + suffix;
    if (fs.existsSync(file) && fs.statSync(file).isFile()) return file;
  }
  throw new Error(`Not found: ${base}`);
};

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

const result = await esbuild.build({
  entryPoints: { app: path.join(here, 'main.jsx') },
  outdir: out,
  bundle: true,
  minify: true,
  splitting: true,
  format: 'esm',
  target: 'chrome110',
  jsx: 'automatic',
  loader: { '.js': 'jsx' },
  nodePaths: [modules],
  define: { 'process.env.NODE_ENV': '"production"' },
  chunkNames: 'chunk-[hash]',
  metafile: true,
  plugins: [{
    name: 'weviy',
    setup(build) {
      build.onResolve({ filter: /^@\// }, ({ path: id }) => {
        if (stubs[id]) return { path: path.join(here, stubs[id]) };
        return { path: resolveFile(path.join(weviy, 'src', id.slice(2))) };
      });
    },
  }],
});

// The editor's own styles: weviy's Tailwind setup over just the files bundled.
const sources = Object.keys(result.metafile.inputs)
  .map((file) => path.resolve(file))
  .filter((file) => !file.includes('node_modules') && fs.existsSync(file));
const config = path.join(out, 'tailwind.config.cjs');
fs.writeFileSync(config, `const base = require(${JSON.stringify(path.join(weviy, 'tailwind.config.js'))});
// Folder names like (components) are glob syntax, so each file is given as text.
const fs = require('fs');
module.exports = { ...base, content: ${JSON.stringify(sources)}.map((file) => ({ raw: fs.readFileSync(file, 'utf8'), extension: 'jsx' })) };
`);
const input = path.join(out, 'input.css');
fs.writeFileSync(input, '@tailwind base;\n@tailwind components;\n@tailwind utilities;\nhtml,body,#root{height:100%}\nbody{overflow:hidden}\n*{scrollbar-width:thin}\naside>*{overflow-x:hidden}\n');
execFileSync(process.execPath, [
  path.join(modules, 'tailwindcss/lib/cli.js'), '-c', config, '-i', input, '-o', path.join(out, 'app.css'), '--minify',
], { cwd: weviy, stdio: 'inherit' });
fs.rmSync(config);
fs.rmSync(input);
fs.copyFileSync(path.join(here, 'index.html'), path.join(out, 'index.html'));

for (const file of fs.readdirSync(out)) console.log(`${file} ${(fs.statSync(path.join(out, file)).size / 1024).toFixed(0)} KB`);
process.exit(0);
