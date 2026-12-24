#!/usr/bin/env node
// verificar.mjs — checagens baratas antes de um render longo. Rode na pasta do projeto.
//   node verificar.mjs --film main [--fmt h] [--t 1.2,3.4]
// 1) sintaxe de todos os módulos (node --check numa cópia .mjs)  2) a página carrega sem erro e expõe o contrato
// 3) determinismo: o mesmo t renderizado duas vezes (e fora de ordem) dá o mesmo quadro  4) proibidos nas cenas
import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os'; import crypto from 'node:crypto'; import { execFileSync, spawn } from 'node:child_process';
const A = {}; process.argv.slice(2).forEach((x, i, a) => { if (x.startsWith('--')) A[x.slice(2)] = a[i + 1] && !a[i + 1].startsWith('--') ? a[i + 1] : true; });
const root = process.cwd(); let fail = 0; const ok = m => console.log('  ok  ' + m), bad = m => { fail++; console.log('  ERRO ' + m); };
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
console.log('1. sintaxe');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'chk'));
for (const f of [...walk(path.join(root, 'src')), ...walk(path.join(root, 'engine'))].filter(f => f.endsWith('.js'))) {
  const c = path.join(tmp, path.basename(f) + '.mjs'); fs.copyFileSync(f, c);
  try { execFileSync(process.execPath, ['--check', c], { stdio: 'pipe' }); } catch (e) { bad(path.relative(root, f) + '\n' + String(e.stderr).split('\n').slice(0, 5).join('\n')); }
}
if (!fail) ok('módulos sem erro de sintaxe');
console.log('2. proibidos nas cenas (quebram o determinismo)');
for (const f of walk(path.join(root, 'src')).filter(f => f.endsWith('.js'))) {
  const s = fs.readFileSync(f, 'utf8').replace(/\/\/.*$/gm, ''); for (const re of [/Math\.random\(/, /Date\.now\(/, /performance\.now\(/, /setTimeout\(/, /setInterval\(/, /requestAnimationFrame\(/]) if (re.test(s)) bad(`${path.relative(root, f)} usa ${re.source.replace(/\\/g, '')}`);
}
if (!fail) ok('nenhum relógio ou sorteio nas cenas');
console.log('3. carga, contrato e determinismo');
const film = A.film || 'main', fmt = A.fmt || 'h'; const ts = String(A.t || '0.5,2.5').split(',').map(Number); const out = path.join(tmp, 'st');
const run = (args) => new Promise(r => { const p = spawn(process.execPath, [path.join(root, 'render.mjs'), ...args], { cwd: root }); let e = ''; p.stderr.on('data', d => e += d); p.on('close', c => r([c, e])); });
const [c1, e1] = await run(['--film', film, '--fmt', fmt, '--mb', '0', '--stills', ts.join(','), '--out', out + 'A']);
const [c2] = await run(['--film', film, '--fmt', fmt, '--mb', '0', '--stills', [...ts].reverse().join(','), '--out', out + 'B']);
if (c1 || e1.includes('ERRO')) bad('a página não carregou ou deu erro:\n' + e1.slice(0, 800)); else ok('página carrega e expõe window.renderFrame / DUR');
const h = f => crypto.createHash('md5').update(fs.readFileSync(f)).digest('hex');
if (!c1 && !c2) for (const f of fs.readdirSync(out + 'A')) { if (h(path.join(out + 'A', f)) === h(path.join(out + 'B', f))) ok('determinístico em ' + f); else bad('quadro muda entre renders: ' + f + ' (há estado entre quadros ou relógio)'); }
fs.rmSync(tmp, { recursive: true, force: true });
console.log(fail ? `\n${fail} problema(s).` : '\ntudo certo.'); process.exit(fail ? 1 : 0);
