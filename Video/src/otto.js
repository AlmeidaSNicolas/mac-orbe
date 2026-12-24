// Otto: o recorte da câmera com pernas. Os olhos são os dois "o" de "otto". Desenho original do projeto.
import { clamp, lerp } from '../engine/anim.js';
export const YELLOW = '#FFC42A', RED = '#FF5A4F', GREEN = '#2BC84A', INK = '#0B0B0D', PAPER = '#FFF8EA';
export function eye(g, x, y, r, { blink = 0, look = [0, 0], mood = 'idle', white = '#fff', ink = '#000', pupil = .52 } = {}) {
  if (mood === 'happy') { g.strokeStyle = ink === '#000' ? white : ink; g.lineWidth = r * .42; g.lineCap = 'round'; g.beginPath(); g.arc(x, y + r * .38, r * .72, Math.PI * 1.12, Math.PI * 1.88); g.stroke(); g.lineCap = 'butt'; return; }
  g.save(); g.translate(x, y); g.scale(1 + blink * .12, Math.max(.09, 1 - blink)); g.fillStyle = white; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill();
  g.fillStyle = ink; g.beginPath(); g.arc(look[0] * r * .4, look[1] * r * .4, r * pupil, 0, 7); g.fill(); g.restore();
}
export function limb(g, x0, y0, x1, y1, w, color, bend = 0) { g.strokeStyle = color; g.lineWidth = w; g.lineCap = 'round'; const mx = (x0 + x1) / 2 + (y1 - y0) * bend, my = (y0 + y1) / 2 - (x1 - x0) * bend; g.beginPath(); g.moveTo(x0, y0); g.quadraticCurveTo(mx, my, x1, y1); g.stroke(); g.lineCap = 'butt'; }
// x, y = ponto entre os pés; s = largura do corpo; sq > 0 achata, < 0 estica
export function otto(g, x, y, s, o = {}) {
  const { color = INK, blink = 0, look = [0, 0], sq = 0, rot = 0, mood = 'idle', walk = 0, air = 0, arms = null, hat = null, eyes = 'normal', white, pupil, flip = 1, sx = 1 } = o;
  g.save(); g.translate(x, y); g.rotate(rot); g.scale(flip * sx, 1);
  const w = s * (1 + sq * .5), h = s * .82 * (1 - sq), foot = s * .15, by = -s * .1;
  g.fillStyle = color; // pés
  for (const k of [-1, 1]) { const lift = Math.max(0, Math.sin(walk + (k > 0 ? Math.PI : 0))) * s * .1; g.beginPath(); g.roundRect(k * s * .17 - s * .1, by - foot * .4 - lift + air * s * .05, s * .2, foot + air * s * .06, foot * .5); g.fill(); }
  const top = by - h, r1 = s * .15, r2 = Math.min(w * .45, h * .66);
  if (arms) for (const a of arms) if (a) limb(g, a[0] * w * .47, by - h * .42, a[1] * s, a[2] * s, s * .12, color, a[3] || 0);
  if (hat === 'fone') { g.strokeStyle = '#1c1c20'; g.lineWidth = s * .08; g.beginPath(); g.arc(0, top + h * .45, w * .56, Math.PI * 1.02, Math.PI * 1.98); g.stroke(); }
  g.fillStyle = color; g.beginPath(); g.roundRect(-w / 2, top, w, h, [r1, r1, r2, r2]); g.fill();
  const er = s * .175, ey = top + h * .43; const e = { blink, look, mood, white: white || '#fff', ink: '#000', pupil: pupil ?? .52 }; const lx = look[0] * s * .05, ly = look[1] * s * .04;
  if (mood === 'happy' && color !== INK) { e.white = INK; }
  if (eyes === 'um') eye(g, lx, ey + ly, er * 1.45, e); else if (eyes === 'tres') for (const k of [-1, 0, 1]) eye(g, k * er * 1.75 + lx, ey + ly, er * .82, e);
  else { eye(g, -er * 1.17 + lx, ey + ly, er, e); eye(g, er * 1.17 + lx, ey + ly, er, e); }
  if (hat === 'oculos') { g.strokeStyle = '#1c1c20'; g.lineWidth = s * .05; for (const k of [-1, 1]) { g.beginPath(); g.roundRect(k * er * 1.17 - er * 1.15 + lx, ey - er * 1.1 + ly, er * 2.3, er * 2.2, er * .6); g.stroke(); } }
  if (hat === 'fone') { g.fillStyle = '#1c1c20'; for (const k of [-1, 1]) { g.beginPath(); g.roundRect(k * w * .54 - s * .08, top + h * .25, s * .16, s * .32, s * .08); g.fill(); } }
  if (hat === 'bone') { g.fillStyle = '#2F6BFF'; g.beginPath(); g.arc(0, top + s * .04, w * .43, Math.PI, 0); g.fill(); g.beginPath(); g.roundRect(-w * .05, top - s * .03, w * .78, s * .1, s * .05); g.fill(); }
  if (hat === 'cartola') { g.fillStyle = '#1c1c20'; g.beginPath(); g.roundRect(-w * .3, top - s * .42, w * .6, s * .45, s * .04); g.fill(); g.beginPath(); g.roundRect(-w * .5, top - s * .04, w, s * .09, s * .045); g.fill(); g.fillStyle = RED; g.fillRect(-w * .3, top - s * .14, w * .6, s * .09); }
  if (hat === 'festa') { g.fillStyle = '#FF7AC6'; g.beginPath(); g.moveTo(-w * .24, top + s * .03); g.lineTo(0, top - s * .5); g.lineTo(w * .24, top + s * .03); g.fill(); g.fillStyle = '#fff'; g.beginPath(); g.arc(0, top - s * .5, s * .07, 0, 7); g.fill(); }
  if (hat === 'folha') { g.fillStyle = GREEN; limb(g, 0, top, s * .02, top - s * .2, s * .05, GREEN); g.beginPath(); g.ellipse(s * .13, top - s * .22, s * .14, s * .07, -.4, 0, 7); g.fill(); }
  g.restore();
}
export function shadow(g, x, y, w, a = .22) { g.fillStyle = `rgba(0,0,0,${a})`; g.beginPath(); g.ellipse(x, y, Math.max(1, w), Math.max(1, w * .13), 0, 0, 7); g.fill(); }
