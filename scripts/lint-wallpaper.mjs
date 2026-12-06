import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { ESLint } from 'eslint';

const wallpaper = new URL('../wallpaper/', import.meta.url);
const index = readFileSync(new URL('index.html', wallpaper), 'utf8');
// O HTML carrega scripts clássicos com o mesmo escopo global, nesta ordem.
const scripts = [...index.matchAll(/<script src="(assets\/js\/[a-z-]+\.js)"><\/script>/g)];
if (!scripts.length) throw new Error('Nenhum script do wallpaper encontrado.');

const code = scripts.map(([, file]) => readFileSync(new URL(file, wallpaper), 'utf8')).join('\n;\n');
const path = fileURLToPath(new URL('embedded-scripts.js', wallpaper));
const lint = new ESLint();
const results = await lint.lintText(code, { filePath: path });
const formatter = await lint.loadFormatter('stylish');
const output = await formatter.format(results);
if (output) console.error(output);
if (results.some(({ errorCount, warningCount }) => errorCount || warningCount)) process.exitCode = 1;
