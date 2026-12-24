// player.js — carrega marca, fontes e o filme; expõe o contrato do render e uma prévia com controles.
// Contrato (lido por scripts/render.mjs): window.ready, window.DUR, window.SCENES, window.CUES, window.renderFrame(t).
// URL: index.html?film=<nome>&fmt=h|v|s|p&res=1&mb=1&ms=1&t=2.5&safe=1&auto=0
import { createStage, renderFrame2D, FORMATS } from './stage2d.js';

const qs = new URLSearchParams(location.search);
const fmt = qs.get('fmt') || 'h', res = +(qs.get('res') || 1), filmName = qs.get('film') || 'main';
const size = qs.get('size') ? qs.get('size').split('x').map(Number) : FORMATS[fmt];
const opts = { mb: qs.has('mb') ? +qs.get('mb') : 1, ms: +(qs.get('ms') || 1), safe: qs.get('safe') === '1' };

const brand = await fetch('brand.json').then(r => r.ok ? r.json() : {}).catch(() => ({}));
window.BRAND = brand;
// fontes declaradas na marca: [{ family, src, weight: '100 900', style }]
for (const f of brand.fontFiles || []) {
  try { const ff = new FontFace(f.family, `url(${f.src})`, { weight: String(f.weight || '400'), style: f.style || 'normal' }); await ff.load(); document.fonts.add(ff); }
  catch (e) { console.error('fonte não carregou: ' + f.src); }
}
await document.fonts.ready;

const film = await import(`../src/films/${filmName}.js`);
const meta = film.meta; let renderT;

if (film.draw) { // filme 2D em canvas
  const canvas = document.createElement('canvas'); document.body.appendChild(canvas);
  const S = createStage(canvas, { fmt, res, size, brand }); window.STAGE = S;
  if (film.setup) await film.setup(S);
  renderT = (t, o = opts) => renderFrame2D(S, film, t, { ...opts, ...o });
} else { // filme 3D (Three.js) ou DOM (GSAP/CSS): o próprio filme renderiza
  await film.init({ fmt, res, size, brand, root: document.body, opts });
  renderT = (t, o = opts) => film.render(t, { ...opts, ...o });
}

window.DUR = meta.DUR; window.SCENES = meta.SCENES || []; window.CUES = meta.CUES || []; window.FPS = meta.fps || 60;
window.renderFrame = t => renderT(t); window.ready = true;
if (qs.has('t')) renderT(+qs.get('t'));

// ---------- prévia manual (o relógio só ESCOLHE o quadro; o desenho continua função de t) ----------
if (qs.get('auto') !== '0') {
  const bar = document.createElement('div'); bar.id = 'bar';
  bar.innerHTML = `<button id=pp>▶</button><button id=fb>‹</button><button id=ff>›</button><input id=sl type=range min=0 max=1 step=0.0001 value=0><span id=tt></span><select id=sc></select>`;
  document.body.appendChild(bar);
  const el = id => document.getElementById(id), stage = document.querySelector('canvas, #stage');
  for (const [n, t] of window.SCENES) { const o = document.createElement('option'); o.value = t; o.textContent = n; el('sc').appendChild(o); }
  const fit = () => { if (!stage) return; const k = Math.min(innerWidth / (size[0] * res), (innerHeight - 44) / (size[1] * res)); stage.style.transformOrigin = '0 0'; stage.style.transform = `scale(${k})`; };
  fit(); addEventListener('resize', fit);
  let playing = false, t0 = 0, p0 = 0, cur = +(qs.get('t') || 0);
  const show = t => { cur = t; renderT(t, { mb: 0 }); el('sl').value = t / meta.DUR; el('tt').textContent = `${t.toFixed(2)} s · q ${Math.round(t * 60)}`; };
  el('sl').oninput = () => { playing = false; show(el('sl').value * meta.DUR); };
  el('sc').onchange = () => { playing = false; show(+el('sc').value); };
  el('fb').onclick = () => { playing = false; show(Math.max(0, cur - 1 / 60)); };
  el('ff').onclick = () => { playing = false; show(Math.min(meta.DUR, cur + 1 / 60)); };
  el('pp').onclick = () => { playing = !playing; t0 = performance.now(); p0 = cur; const loop = () => { if (!playing) return; show((p0 + (performance.now() - t0) / 1000) % meta.DUR); requestAnimationFrame(loop); }; loop(); };
  addEventListener('keydown', e => { if (e.key === ' ') el('pp').click(); if (e.key === 'ArrowLeft') el('fb').click(); if (e.key === 'ArrowRight') el('ff').click(); });
  show(cur);
}
