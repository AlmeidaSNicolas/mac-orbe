#!/usr/bin/env node
// render.mjs — renderiza um filme do projeto quadro a quadro em Chrome sem tela e codifica com FFmpeg.
// Rode DENTRO da pasta do projeto (onde estão index.html, brand.json, engine/ e src/films/).
//
//   node render.mjs --film main --fmt h --out output/main-16x9.mp4            vídeo final (60 fps)
//   node render.mjs --film main --fmt v --stills 0.5,2,4.2 --out output/st     quadros soltos (PNG)
//   node render.mjs --film main --fmt s --from 3 --to 5 --out output/trecho.mp4
//   node render.mjs --film main --cues output/cues.json                        exporta marcadores para o som
//
// Opções: --fmt h|v|s|p (16:9, 9:16, 1:1, 4:5) ou --size 1280x720 · --fps 60 · --workers 3 · --res 1.5 --scale 0.6667
// (superamostragem) · --crf 14 · --grain 1 (0 desliga) · --mb 0 (sem desfoque) · --ms 1.5 (mais amostras) ·
// --master output/x.mov (H.264 4:4:4 quase sem perda, para pós) · --preset slow · --timeout 120
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os'; import { spawn } from 'node:child_process';
import puppeteer from 'puppeteer-core';

const A = {}; process.argv.slice(2).forEach((x, i, arr) => { if (x.startsWith('--')) A[x.slice(2)] = arr[i + 1] && !arr[i + 1].startsWith('--') ? arr[i + 1] : true; });
const root = process.cwd();
if (!fs.existsSync(path.join(root, 'index.html'))) { console.error('rode dentro da pasta do projeto (index.html não encontrado)'); process.exit(1); }

function chromePath() {
  if (process.env.CHROME_PATH) return process.env.CHROME_PATH;
  const c = { linux: ['/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser'],
    darwin: ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium'],
    win32: ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe'] }[process.platform] || [];
  const p = c.find(fs.existsSync); if (!p) { console.error('Chrome não encontrado. Defina CHROME_PATH.'); process.exit(1); } return p;
}
const FORMATS = { h: [1920, 1080], v: [1080, 1920], s: [1080, 1080], p: [1080, 1350] };
const fmt = A.fmt || 'h', fps = +(A.fps || 60), res = +(A.res || 1), scale = +(A.scale || 1), film = A.film || 'main';
const [w0, h0] = A.size ? A.size.split('x').map(Number) : FORMATS[fmt]; const w = Math.round(w0 * res), h = Math.round(h0 * res);
const even = n => Math.round(n / 2) * 2; // H.264 4:2:0 pede dimensões pares

const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.woff2': 'font/woff2', '.woff': 'font/woff', '.otf': 'font/otf', '.ttf': 'font/ttf', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml', '.mp4': 'video/mp4', '.css': 'text/css' };
const srv = http.createServer((q, r) => { const f = path.join(root, decodeURIComponent(q.url.split('?')[0])); if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.writeHead(404); return r.end(); } r.writeHead(200, { 'Content-Type': types[path.extname(f).toLowerCase()] || 'application/octet-stream' }); fs.createReadStream(f).pipe(r); });
await new Promise(r => srv.listen(0, '127.0.0.1', r)); const port = srv.address().port;
const launch = () => puppeteer.launch({ executablePath: chromePath(), headless: true, protocolTimeout: 600000,
  args: ['--no-sandbox', ...(A.gpu ? ['--use-angle=metal'] : ['--use-angle=swiftshader', '--enable-unsafe-swiftshader']), '--ignore-gpu-blocklist', '--hide-scrollbars', '--force-color-profile=srgb', '--font-render-hinting=none', '--disable-lcd-text'] });
async function page(b) {
  const p = await b.newPage(); await p.setViewport({ width: w, height: h, deviceScaleFactor: 1 });
  p.on('pageerror', e => console.error('ERRO NA PÁGINA:', e.message)); p.on('console', m => { if (m.type() === 'error') console.error('CONSOLE:', m.text()); });
  const q = new URLSearchParams({ auto: '0', film, fmt, res: String(res), size: `${w0}x${h0}` }); if (A.mb !== undefined) q.set('mb', A.mb); if (A.ms) q.set('ms', A.ms);
  await p.goto(`http://127.0.0.1:${port}/index.html?${q}`); await p.waitForFunction('window.ready === true', { timeout: +(A.timeout || 120) * 1000 }); return p;
}
const grab = async (p, t) => { await p.evaluate(t => window.renderFrame(t), t); return p.screenshot({ type: 'png', clip: { x: 0, y: 0, width: w, height: h }, omitBackground: false }); };
const done = code => { srv.close(); process.exit(code); };

// ---------- marcadores para o som (compatível com o formato de "markers" da skill sonorizar-motion) ----------
if (A.cues) {
  const b = await launch(); const p = await page(b); const info = await p.evaluate(() => ({ DUR: window.DUR, SCENES: window.SCENES, CUES: window.CUES, FPS: window.FPS })); await b.close();
  const markers = {}; for (const [n, t] of info.SCENES) markers['cena-' + n.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-')] = { frame: Math.round(t * fps), t };
  for (const [t, id, desc] of info.CUES) markers[id] = { frame: Math.round(t * fps), t, desc: desc || '' };
  const out = { projeto: path.basename(root), film, fps: { num: fps, den: 1 }, duration_s: info.DUR, markers };
  fs.mkdirSync(path.dirname(path.resolve(A.cues)), { recursive: true }); fs.writeFileSync(A.cues, JSON.stringify(out, null, 2)); console.log('marcadores:', A.cues, Object.keys(markers).length); done(0);
}

// ---------- quadros soltos ----------
if (A.stills) {
  fs.mkdirSync(A.out, { recursive: true }); const b = await launch(); const p = await page(b);
  for (const t of String(A.stills).split(',')) { const buf = await grab(p, +t); fs.writeFileSync(path.join(A.out, `${film}_${fmt}_${(+t).toFixed(2).padStart(6, '0')}.png`), buf); }
  await b.close(); console.log('quadros em', A.out); done(0);
}

// ---------- vídeo: trechos em paralelo, cada trabalhador grava um arquivo intermediário 4:4:4; no fim concatena ----------
if (!A.out) { console.error('passe --out'); done(1); }
const dur = await (async () => { const b = await launch(); const p = await page(b); const d = await p.evaluate(() => window.DUR); await b.close(); return d; })();
const from = +(A.from || 0), to = Math.min(+(A.to || dur), dur); const N = Math.round((to - from) * fps);
const workers = Math.max(1, Math.min(+(A.workers || Math.max(1, Math.min(4, os.cpus().length - 1))), N));
const tmp = path.join(root, 'output', `.parts_${film}_${fmt}_${process.pid}`); fs.mkdirSync(tmp, { recursive: true });
const per = Math.ceil(N / workers), t0 = Date.now(); console.log(`${N} quadros, ${workers} trabalhadores, ${w}x${h}`);
await Promise.all([...Array(workers).keys()].map(async k => {
  const a = k * per, z = Math.min(N, a + per); if (a >= z) return; const b = await launch(); const p = await page(b);
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'png', '-i', '-', '-c:v', 'libx264', '-preset', 'medium', '-crf', '10', '-pix_fmt', 'yuv444p', path.join(tmp, `p${String(k).padStart(2, '0')}.mkv`)], { stdio: ['pipe', 'inherit', 'inherit'] });
  for (let f = a; f < z; f++) { const buf = await grab(p, from + f / fps); if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r)); if ((f - a) % 120 === 0) console.log(`w${k} ${f - a}/${z - a} ${((Date.now() - t0) / 1000).toFixed(0)}s`); }
  ff.stdin.end(); await new Promise(r => ff.on('close', r)); await b.close();
}));
const parts = fs.readdirSync(tmp).filter(f => f.endsWith('.mkv')).sort();
fs.writeFileSync(path.join(tmp, 'list.txt'), parts.map(f => `file '${f}'`).join('\n'));
const run = args => new Promise((r, j) => spawn('ffmpeg', args, { stdio: 'inherit' }).on('close', c => c ? j(new Error('ffmpeg falhou')) : r()));
fs.mkdirSync(path.dirname(path.resolve(A.out)), { recursive: true });
if (A.master) await run(['-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-i', path.join(tmp, 'list.txt'), '-c', 'copy', A.master]);
// acabamento: superamostragem (lanczos), grão fino temporal (evita banding em degradês), Rec.709, H.264 High, faststart, sem áudio
const ow = even(w * scale), oh = even(h * scale); const grain = +(A.grain ?? 1);
const vf = [`scale=${ow}:${oh}:flags=lanczos`, grain > 0 ? `noise=alls=${grain}:allf=t` : null, 'format=yuv420p'].filter(Boolean).join(',');
await run(['-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-i', path.join(tmp, 'list.txt'), '-vf', vf, '-c:v', 'libx264', '-preset', A.preset || 'slow', '-crf', String(A.crf || 14), '-profile:v', 'high',
  '-r', String(fps), '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', '-an', A.out]);
fs.rmSync(tmp, { recursive: true, force: true });
console.log('pronto', A.out, `${ow}x${oh}`, ((Date.now() - t0) / 1000).toFixed(0) + 's'); done(0);
