// stage2d.js — palco 2D (Canvas) com tipografia, máscaras, formas, imagens e desfoque de movimento.
// Um filme 2D exporta { meta, setup(S), draw(S, g, t) }; o player chama S.frame(t) e cuida do motion blur.
import { clamp, lerp, range, E, shutterAt, typingTimes, typedCount, hash } from './anim.js';
import { ICONS } from './icons.js';

export const FORMATS = { h: [1920, 1080], v: [1080, 1920], s: [1080, 1080], p: [1080, 1350] };
// áreas seguras (px no tamanho nominal): topo, direita, baixo, esquerda — interface das plataformas
export const SAFE = {
  v: [220, 120, 420, 60],   // Reels / TikTok / Shorts (legenda, botões e nome embaixo; ícones à direita)
  p: [80, 60, 140, 60],     // feed 4:5
  s: [60, 60, 100, 60],     // feed 1:1
  h: [54, 96, 80, 96],      // 16:9 (título/ação segura 90% e legenda)
};

// ---------- cor ----------
export const hex = h => { h = h.replace('#', ''); if (h.length === 3) h = [...h].map(c => c + c).join(''); return [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16)); };
export const rgba = (h, a = 1) => { const [r, g, b] = hex(h); return `rgba(${r},${g},${b},${a})`; };
export const mixc = (a, b, q, al = 1) => { const A = hex(a), B = hex(b); q = clamp(q); return `rgba(${A.map((v, i) => Math.round(lerp(v, B[i], q))).join(',')},${al})`; };
// luminância relativa e contraste WCAG (texto sobre cor da marca)
const lin = c => { c /= 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
export const luminance = h => { const [r, g, b] = hex(h).map(lin); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
export const contrast = (a, b) => { const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };

export const loadImage = src => new Promise(r => { if (!src) return r(null); const i = new Image(); i.onload = () => r(i); i.onerror = () => { console.error('imagem não carregou: ' + src); r(null); }; i.src = src; });

export function createStage(canvas, { fmt = 'h', res = 1, size = null, brand = {} } = {}) {
  const [W, H] = size || FORMATS[fmt]; const RES = res;
  canvas.width = Math.round(W * RES); canvas.height = Math.round(H * RES);
  canvas.style.width = canvas.width + 'px'; canvas.style.height = canvas.height + 'px';
  const out = canvas.getContext('2d');
  const acc = new OffscreenCanvas(canvas.width, canvas.height), ag = acc.getContext('2d');
  const MG = new OffscreenCanvas(8, 8).getContext('2d');
  const S = { W, H, RES, fmt, brand, canvas, out, acc, ag, IMG: {}, cache: new Map() };
  const fam = brand.fonts || {}; // { display: 'Inter', text: 'Inter', mono: '...' }
  S.V = fmt === 'v'; S.minDim = Math.min(W, H); S.maxDim = Math.max(W, H);
  // F: escolhe o valor por formato. F(h, v, s, p) — s e p caem para o mais próximo se ausentes.
  S.F = (h, v, s, p) => ({ h, v, s: s ?? (v ?? h), p: p ?? s ?? v ?? h })[fmt] ?? h;
  // unidade relativa: 1 u = 1% do menor lado (composição que escala entre formatos)
  S.u = x => x * S.minDim / 100;
  S.safe = SAFE[fmt] || [0, 0, 0, 0];

  // ---------- tipografia ----------
  const famOf = f => fam[f] || f || fam.text || 'Inter';
  S.setFont = (g, size, { f = 'text', wt = 500, ls = -0.02, style = '' } = {}) => { g.font = `${style} ${wt} ${size}px "${famOf(f)}"`; g.letterSpacing = (ls * size).toFixed(3) + 'px'; };
  // largura real do texto (métrica da fonte), sem o espaçamento extra depois do último caractere
  S.tw = (s, size, o = {}) => { S.setFont(MG, size, o); const ls = o.ls ?? -0.02; return MG.measureText(s).width - (s.length ? ls * size : 0); };
  S.text = (g, s, x, y, size, color, o = {}) => { S.setFont(g, size, o); g.fillStyle = color; g.textAlign = o.align || 'left'; g.textBaseline = o.base || 'alphabetic'; g.fillText(s, x, y); };
  // tamanho para caber numa largura
  S.fit = (s, maxW, size, o) => Math.min(size, size * maxW / Math.max(1, S.tw(s, size, o)));
  // quebra em linhas por largura
  S.wrap = (s, maxW, size, o) => { const out = []; let line = ''; for (const w of s.split(' ')) { const t = line ? line + ' ' + w : w; if (S.tw(t, size, o) > maxW && line) { out.push(line); line = w; } else line = t; } if (line) out.push(line); return out; };
  // texto que sobe por trás de uma máscara (q 0→1; dir -1 desce/sai para cima). Nunca só opacidade.
  S.rise = (g, s, x, y, size, q, color, o = {}) => {
    if (q <= 0.001) return; const w = o.w ?? S.tw(s, size, o), dir = o.dir || 1, ax = o.align === 'center' ? w / 2 : o.align === 'right' ? w : 0;
    g.save(); g.beginPath(); g.rect(x - ax - size * .2, y - size * 1.05, w + size * .4, size * 1.42); g.clip();
    if (o.blur) g.filter = S.blurCss((1 - q) * size * o.blur);
    g.globalAlpha *= clamp(q * (o.fade ?? 1.6)); S.text(g, s, x, y + (1 - q) * size * 1.12 * dir, size, color, o); g.restore();
  };
  // palavras em sequência, cada uma com sua máscara; fn(i) → q (0..1). Devolve a largura total.
  S.words = (g, words, x, y, size, color, qOf, o = {}) => {
    const sp = S.tw(' ', size, o) || size * .26; const ws = words.map(w => S.tw(w, size, o)); const total = ws.reduce((a, b) => a + b, 0) + sp * (words.length - 1);
    let cx = o.align === 'center' ? x - total / 2 : o.align === 'right' ? x - total : x;
    words.forEach((w, i) => { S.rise(g, w, cx, y, size, qOf(i), (o.colors && o.colors[i]) || color, { ...o, align: 'left', w: ws[i] }); cx += ws[i] + sp; });
    return total;
  };
  // letra a letra: fn(i, n, ch) → { dx, dy, a, s, r, blur } em unidades de "em"
  S.letters = (g, s, x, y, size, color, fn, o = {}) => {
    const chars = [...s]; const total = S.tw(s, size, o); let cx = o.align === 'center' ? x - total / 2 : o.align === 'right' ? x - total : x;
    S.setFont(g, size, o); const ls = (o.ls ?? -0.02) * size;
    chars.forEach((ch, i) => {
      const w = S.tw(ch, size, o) + ls; const p = fn(i, chars.length, ch) || {}; const a = p.a ?? 1;
      if (a > 0.003 && ch !== ' ') {
        g.save(); g.translate(cx + w / 2 + (p.dx || 0) * size, y + (p.dy || 0) * size); g.rotate((p.r || 0) * Math.PI / 180); g.scale(p.s ?? 1, p.s ?? 1);
        if (o.mask) { g.beginPath(); g.rect(-w, -size * 1.05 - (p.dy || 0) * size, w * 2, size * 1.42); g.clip(); }
        g.globalAlpha *= clamp(a); if (p.blur) g.filter = S.blurCss(p.blur * size);
        S.text(g, ch, -w / 2, 0, size, p.color || color, { ...o, align: 'left' }); g.restore();
      }
      cx += w;
    });
    return total;
  };
  // digitação com ritmo humano e cursor; times = typingTimes(str, t0)
  S.typing = (g, str, times, t, x, y, size, color, o = {}) => {
    const n = typedCount(times, t); const s = str.slice(0, n); S.text(g, s, x, y, size, color, o);
    if (o.caret !== false) { const blink = n < str.length || Math.floor((t - (times.end || 0)) * 1.9) % 2 === 0; if (blink) { g.fillStyle = o.caretColor || color; g.fillRect(x + S.tw(s, size, o) + size * .06, y - size * .82, Math.max(2, size * .07), size * 1.0); } }
    return n;
  };
  S.typingTimes = typingTimes;

  // ---------- formas ----------
  S.rr = (g, x, y, w, h, r) => { r = Math.max(0, Math.min(r, w / 2, h / 2)); g.beginPath(); g.roundRect(x, y, Math.max(0, w), Math.max(0, h), r); };
  S.fillRR = (g, x, y, w, h, r, color) => { S.rr(g, x, y, w, h, r); g.fillStyle = color; g.fill(); };
  S.ring = (g, cx, cy, R, lw, q, color, track, start = -Math.PI / 2) => {
    g.lineCap = 'round'; if (track) { g.beginPath(); g.arc(cx, cy, R, 0, Math.PI * 2); g.strokeStyle = track; g.lineWidth = lw; g.stroke(); }
    if (q > 0.002) { g.beginPath(); g.arc(cx, cy, R, start, start + Math.PI * 2 * Math.min(q, 1)); g.strokeStyle = color; g.lineWidth = lw; g.stroke(); } g.lineCap = 'butt';
  };
  // marca-texto: retângulo de gesto que cresce da esquerda (q 0→1), leve inclinação e borda irregular
  S.marker = (g, x, y, w, h, q, color, seed = 1) => {
    if (q <= 0) return; const ww = w * clamp(q); g.save(); g.fillStyle = color; g.beginPath(); const n = 10;
    g.moveTo(x, y + h * .12); for (let i = 1; i <= n; i++) g.lineTo(x + ww * i / n, y + h * (.06 + hash(i + seed) * .1) - i * .3);
    for (let i = n; i >= 0; i--) g.lineTo(x + ww * i / n + (i === n ? h * .12 : 0), y + h * (.9 + hash(i + seed + 40) * .1) + i * .2);
    g.closePath(); g.fill(); g.restore();
  };
  const ICP = {}; const ipath = n => ICP[n] || (ICP[n] = (ICONS[n] || []).map(d => new Path2D(d)));
  S.icon = (g, n, x, y, size, color, lw = 2) => { if (!ICONS[n]) console.error('ícone inexistente: ' + n); g.save(); g.translate(x, y); g.scale(size / 24, size / 24); g.strokeStyle = color; g.lineWidth = lw; g.lineCap = 'round'; g.lineJoin = 'round'; for (const p of ipath(n)) g.stroke(p); g.restore(); };
  // sombra suave de cartão (barata: desenhada uma vez por tamanho e reaproveitada)
  S.shadow = (g, x, y, w, h, r, blur = 40, alpha = .16, dy = 18) => {
    const key = `sh${Math.round(w)}x${Math.round(h)}r${Math.round(r)}b${blur}`; let c = S.cache.get(key);
    if (!c) { const p = blur * 2; c = new OffscreenCanvas(Math.ceil((w + p * 2) * RES), Math.ceil((h + p * 2) * RES)); const cg = c.getContext('2d'); cg.scale(RES, RES); cg.filter = `blur(${blur / 2}px)`; cg.fillStyle = '#000'; cg.beginPath(); cg.roundRect(p, p, w, h, r); cg.fill(); S.cache.set(key, c); }
    const p = blur * 2; g.save(); g.globalAlpha *= alpha; g.drawImage(c, x - p, y - p + dy, w + p * 2, h + p * 2); g.restore();
  };

  // ---------- imagens ----------
  S.load = async (key, src) => (S.IMG[key] = await loadImage(src));
  S.cover = (g, img, x, y, w, h, fx = .5, fy = .5) => { if (!img) return; const k = Math.max(w / img.width, h / img.height), iw = img.width * k, ih = img.height * k; g.drawImage(img, x + (w - iw) * fx, y + (h - ih) * fy, iw, ih); };
  S.contain = (g, img, x, y, w, h) => { if (!img) return; const k = Math.min(w / img.width, h / img.height), iw = img.width * k, ih = img.height * k; g.drawImage(img, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih); };
  // desfoque é caro por quadro (ctx.filter ~40 ms sem GPU). Pré-renderize a versão desfocada uma vez e faça crossfade.
  S.blurCss = px => px > 0.25 ? `blur(${(px * RES).toFixed(2)}px)` : 'none';
  S.blurred = (src, px, key) => {
    key = key || `bl${px}:${src.src || src.width + 'x' + src.height}`; let c = S.cache.get(key); if (c) return c;
    const k = 0.25; const sw = Math.max(1, Math.round(src.width * k)), sh = Math.max(1, Math.round(src.height * k));
    c = new OffscreenCanvas(sw, sh); const cg = c.getContext('2d'); cg.filter = `blur(${px * k}px)`; cg.drawImage(src, 0, 0, sw, sh); S.cache.set(key, c); return c;
  };
  // sprite: desenha algo uma vez num canvas próprio (para reaproveitar, desfocar ou escalar sem refazer)
  S.sprite = (key, w, h, paint) => { let c = S.cache.get(key); if (!c) { c = new OffscreenCanvas(Math.ceil(w * RES), Math.ceil(h * RES)); const cg = c.getContext('2d'); cg.scale(RES, RES); paint(cg); S.cache.set(key, c); } return c; };

  // ---------- quadro ----------
  S.begin = g => { g.setTransform(RES, 0, 0, RES, 0, 0); g.globalAlpha = 1; g.filter = 'none'; g.shadowColor = 'transparent'; g.globalCompositeOperation = 'source-over'; };
  S.fill = (g, color) => { g.fillStyle = color; g.fillRect(0, 0, W, H); };
  // camada de câmera 2D: zoom em torno de (cx, cy), deslocamento e rolagem (graus)
  S.camera = (g, { x = 0, y = 0, z = 1, roll = 0, cx = W / 2, cy = H / 2 } = {}) => { g.translate(cx, cy); g.rotate(roll * Math.PI / 180); g.scale(z, z); g.translate(-cx + x, -cy + y); };
  // guia de área segura (só na prévia: ?safe=1)
  S.drawSafe = g => { const [t, r, b, l] = S.safe; g.save(); g.setTransform(RES, 0, 0, RES, 0, 0); g.strokeStyle = 'rgba(255,0,90,.8)'; g.setLineDash([12, 8]); g.lineWidth = 2; g.strokeRect(l, t, W - l - r, H - t - b); g.restore(); };
  return S;
}

// Renderiza o quadro t de um filme 2D com desfoque de movimento por subquadros (média acumulada).
// shutter: tabela [[a partir de t, obturador (0.5 = 180°), amostras]]. 1 amostra onde está parado = leitura nítida.
export function renderFrame2D(S, film, t, { mb = 1, ms = 1, fps = 60, safe = false } = {}) {
  const DUR = film.meta.DUR; t = clamp(t, 0, DUR - 1e-4);
  const [sh, n0] = film.meta.shutter ? shutterAt(film.meta.shutter, t) : [0.5, 1];
  const n = mb === 0 ? 1 : Math.max(1, Math.round(n0 * ms));
  if (n <= 1) { S.begin(S.out); film.draw(S, S.out, t); if (safe) S.drawSafe(S.out); return 1; }
  const o = S.out; o.setTransform(1, 0, 0, 1, 0, 0);
  for (let i = 0; i < n; i++) { S.begin(S.ag); film.draw(S, S.ag, t + ((i + .5) / n - .5) * sh / fps); o.globalAlpha = 1 / (i + 1); o.filter = 'none'; o.drawImage(S.acc, 0, 0); }
  o.globalAlpha = 1; if (safe) S.drawSafe(o); return n;
}
