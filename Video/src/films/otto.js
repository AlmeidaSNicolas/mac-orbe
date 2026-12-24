// "Mac Otto" (44,6 s, 16:9). Cortado na batida: 150 BPM, 1 tempo = 0,4 s, 1 compasso = 1,6 s. Tudo é função de t.
import { clamp, lerp, range, at, E, sp, pulse, keys, hash } from '../../engine/anim.js';
import { rgba } from '../../engine/stage2d.js';
import { makeMac, PT, K, TILT } from '../mac3d.js';
import { otto, eye, limb, shadow, YELLOW, RED, GREEN, INK, PAPER } from '../otto.js';

const B = .4, BAR = 1.6, bar = n => n * BAR;
const T = { side: 0, lidJump: 2.0, onLid: 2.4, turn: 3.2, dive: 4.4, home: 4.8, push: 6.5, flat: 8.1, touch: 12.0, open: 12.8, meet: 14.4, eye: 15.3,
  pull: 16.0, warn: 19.2, notice: 19.6, pages: [20.8, 21.6, 22.4], fall: 23.2, dark: 25.6, own: 27.2, again: 28.8, wall: 32.0, plate: 33.4, iris: 34.75, name: 35.2, kick: 36.8, flip: 37.2, eyes: 37.6, mac: 38.4, tag: 40.0, hit: 41.6 };
export const meta = {
  DUR: 44.6, fps: 60,
  SCENES: [['01 Chegada', 0], ['02 Casa', T.turn], ['03 Mouse', T.push], ['04 Virada', T.open], ['05 Corda', T.pull], ['06 Aviso', T.warn], ['07 Paginas', T.pages[0]], ['08 Danca', T.fall], ['09 Escuro', T.dark], ['10 Seu Otto', T.again], ['11 Parede', T.wall], ['12 Couto', T.name], ['13 Marca', T.mac]],
  CUES: [[T.onLid, 'tampa', 'Otto pousa na tampa'], [T.home, 'casa', 'Otto vira o recorte'], [T.touch, 'toque', 'cursor chega ao topo'], [T.open, 'abre', 'painel abre'], [T.eye + .4, 'mergulho', 'câmera entra no olho'],
    [T.notice, 'aviso', 'Claude terminou'], [T.fall + .2, 'queda', 'Otto cai no centro'], [T.kick, 'chute', 'chute no C'], [T.flip + .15, 'vira', 'U vira T'], [T.hit, 'fim', 'batida final']],
  shutter: [[0, .5, 5], [2.75, .4, 3], [3.2, .5, 7], [5.0, .4, 3], [6.5, .5, 5], [8.1, .5, 4], [12.7, .5, 8], [14.0, .5, 7], [16.0, .5, 7], [19.2, .5, 7], [23.1, .5, 8], [25.6, .4, 3], [28.7, .5, 6], [32, .5, 6], [33.6, .4, 3], [34.7, .5, 7], [38.4, .5, 6], [39.2, .4, 3], [41.6, .5, 6], [42.4, .4, 2]],
};
const PG = {
  inicio: { w: 1304, h: 243, ox: 618.5, cards: [[60, 39.7, 421.5, 98], [489.3, 39.7, 153.2, 98], [650.3, 39.7, 153.2, 98], [811.3, 39.7, 153.2, 98], [972.3, 39.7, 153.2, 98], [1133.5, 39.7, 206.5, 98], [60, 145.5, 1280, 85.8]] },
  foco: { w: 1090, h: 183, ox: 511.5, cards: [[167, 40, 207, 131.6], [381.7, 40, 207, 131.6], [596.3, 40, 207, 131.6], [811, 40, 421.6, 131.6]] },
  reuniao: { w: 768, h: 223, ox: 350.5, cards: [[328, 40, 743.5, 171.6]] },
  arquivos: { w: 1090, h: 183, ox: 511.5, cards: [[167, 40, 421.6, 131.6], [596.3, 40, 314.5, 131.6], [918.3, 40, 314.5, 131.6]] },
};
const D = { f: 'display', wt: 860, ls: -.055 };
const SOFT = { mass: 1, damping: 20, stiffness: 190 }, POP = { mass: 1, damping: 15, stiffness: 300 }, OUT = { mass: 1, damping: 24, stiffness: 260 };
const track = (t, ks, cfg) => { let v = ks[0][1]; for (let i = 1; i < ks.length; i++) if (t > ks[i][0]) v += (ks[i][1] - ks[i - 1][1]) * sp(t, ks[i][0], ks[i][2] || cfg); return v; };
const blinkAt = (t, ...ts) => Math.max(...ts.map(b => pulse(t, b, .17)));
const beatHit = (t, k = 9) => { const q = ((t % B) + B) % B; return Math.exp(-q * k); };
const hop = (t, a, b) => { const q = clamp((t - a) / (b - a)); return 4 * q * (1 - q); };
let S0, C3;

export async function setup(S) {
  S0 = S; await Promise.all(['inicio', 'foco', 'reuniao', 'arquivos', 'aviso'].map(k => S.load(k, `shots/${k}.png`)));
  C3 = makeMac(S.W, S.H, paintScreen);
}

// ---------- texto ----------
function say(g, s, x, y, size, a, b, color, o = {}) {
  const S = S0, t = say.t; if (t < a || t > b + .25) return; const qo = at(t, b, .2, E.exit);
  S.words(g, s.split(' '), x, y, size, color, i => qo > 0 ? 1 - qo : at(t, a + i * (o.st ?? .06), .4, E.fast), { ...D, align: 'center', dir: qo > 0 ? -1 : 1, ...o });
}
function slam(g, s, x, y, size, a, b, color, o = {}) { // entra grande e bate no tempo
  const t = say.t; if (t < a || t >= b) return; const q = sp(t, a, POP); g.save(); g.translate(x, y - size * .35); const k = lerp(1.45, 1, q); g.scale(k, k); g.globalAlpha *= clamp((t - a) / .05); S0.text(g, s, 0, size * .35, size, color, { ...D, align: 'center', ...o }); g.restore();
}

// ---------- painel ----------
function notchPath(g, w, h, rt, rb) {
  rb = Math.max(0, Math.min(rb, h - 1, w / 2)); rt = Math.min(rt, h / 2); const k = .38, x0 = -w / 2, x1 = w / 2;
  g.beginPath(); g.moveTo(x0 - rt, -900); g.lineTo(x0 - rt, 0); g.bezierCurveTo(x0 - rt * k, 0, x0, rt * k, x0, rt); g.lineTo(x0, h - rb);
  g.bezierCurveTo(x0, h - rb * k, x0 + rb * k, h, x0 + rb, h); g.lineTo(x1 - rb, h); g.bezierCurveTo(x1 - rb * k, h, x1, h - rb * k, x1, h - rb);
  g.lineTo(x1, rt); g.bezierCurveTo(x1, rt * k, x1 + rt * k, 0, x1 + rt, 0); g.lineTo(x1 + rt, -900); g.closePath();
}
const body = (g, w, h) => { notchPath(g, w, h, lerp(6, 16, clamp((h - 33) / 90)), lerp(10, 40, clamp((h - 33) / 150))); g.fillStyle = '#000'; g.fill(); };
const crop = (g, key, r, dx, dy) => { g.imageSmoothingQuality = 'high'; g.drawImage(S0.IMG[key], r[0] * 4, r[1] * 4, r[2] * 4, r[3] * 4, dx, dy, r[2], r[3]); };
function card(g, key, r, cx, cy, s, a = 1) { g.save(); g.globalAlpha *= a; g.translate(cx, cy); g.scale(s, s); S0.rr(g, -r[2] / 2 + .5, -r[3] / 2 + .5, r[2] - 1, r[3] - 1, 17.5); g.clip(); crop(g, key, r, -r[2] / 2, -r[3] / 2); g.restore(); }

// ---------- a tela do Mac, em pontos (serve ao 3D e ao plano fechado) ----------
const cursorAt = t => keys(t, [[4, [1120, 760]], [7.0, [1120, 760]], [8.4, [560, 470], E.cine], [9.2, [600, 450], E.cine], [10.4, [960, 330], E.cine], [11.0, [930, 300], E.cine], [T.touch, [768, 40], E.cine], [14, [768, 40]]]);
function homeNotch(t) { // medidas do recorte enquanto o Otto mora nele
  const land = t < T.home ? 0 : Math.exp(-(t - T.home) * 7) * Math.cos((t - T.home) * 19), sq = pulse(t, T.open - .34, .42);
  const near = Math.max(sp(t, T.touch, POP), (sp(t, 5.0, POP) - sp(t, 6.45, SOFT)) * 1.05);
  return { w: lerp(186, 250, near) + land * 46 + sq * 60, h: lerp(33, 70, near) - land * 13 - sq * 26, r: lerp(8.6, 17, near) * (1 - sq * .25), y: lerp(16.5, 37, near) - land * 5 - sq * 13, open: 0 };
}
function cursor(g, x, y, s, press = 0) { g.save(); g.translate(x, y); g.scale(s * (1 - press * .15), s * (1 - press * .15)); g.beginPath(); g.moveTo(0, 0); g.lineTo(0, 17); g.lineTo(4, 13.4); g.lineTo(6.7, 19.6); g.lineTo(9.5, 18.4); g.lineTo(6.9, 12.4); g.lineTo(12, 12.2); g.closePath(); g.fillStyle = '#000'; g.strokeStyle = '#fff'; g.lineWidth = 1.7; g.lineJoin = 'round'; g.stroke(); g.fill(); g.restore(); }
function paintScreen(g, t) {
  const S = S0, [PW, PH] = PT; say.t = t; g.fillStyle = YELLOW; g.fillRect(0, 0, PW, PH);
  const sway = Math.sin(t * .7) * 16; [['#FFB61A', 1010], ['#FFA70F', 760], ['#FF9500', 500]].forEach(([c, r], i) => { g.fillStyle = c; g.beginPath(); g.roundRect(PW / 2 - r / 2 + sway * (i + 1) * .5, PH - r * .52 + i * 20, r, 900, r * .42); g.fill(); });
  g.fillStyle = 'rgba(255,255,255,.28)'; g.fillRect(0, 0, PW, 33); ['Mac Otto', 'Arquivo', 'Editar', 'Exibir', 'Janela'].reduce((x, w, i) => { S.text(g, w, x, 21.5, 13.5, INK, { wt: i ? 500 : 750, ls: -.01 }); return x + S.tw(w, 13.5, { wt: i ? 500 : 750, ls: -.01 }) + 22; }, 26); S.text(g, 'sáb. 26 de dez.  09:00', PW - 24, 21.5, 13.5, INK, { wt: 560, ls: -.01, align: 'right' });
  g.fillStyle = 'rgba(20,20,22,.92)'; S.rr(g, PW / 2 - 330, PH - 78, 660, 62, 20); g.fill(); g.drawImage(S.IMG.inicio, 500 * 4, 186 * 4, 400 * 4, 28 * 4, PW / 2 - 304, PH - 68, 608, 42.6);
  say(g, 'Leva o mouse', PW / 2, 268, 92, 8.0, 11.55, INK); say(g, 'até o topo.', PW / 2, 358, 92, 8.4, 11.6, INK);
  const [cx, cy] = cursorAt(t);
  if (t >= T.home) { const n = homeNotch(t); g.save(); g.translate(PW / 2, 0); body(g, n.w, n.h); const dx = cx - PW / 2, dy = cy - 16, d = Math.hypot(dx, dy) || 1; const intro = t < 7.0; const lk = intro ? [Math.sin((t - T.home) * 2.4) * .9, .35] : [dx / d, dy / d]; const bl = blinkAt(t, 5.5, 6.3, 9.35, 11.1);
    const e = sp(t, T.home + .12, POP); if (e > .02) for (const k of [-1, 1]) eye(g, k * n.r * 1.18 + lk[0] * n.r * .3, n.y + lk[1] * n.r * .12, n.r * clamp(e, 0, 1.1), { blink: bl, look: lk }); g.restore(); }
  cursor(g, cx, cy, 1.9);
}

// ---------- atos ----------
function act3D(S, g, t) { // Mac de lado, Otto chega, a câmera gira, ele mergulha no recorte
  S.fill(g, RED); const M = C3; const wob = t < T.onLid ? 0 : Math.exp(-(t - T.onLid) * 5) * Math.sin((t - T.onLid) * 22) * 2.6; M.tilt(TILT + wob);
  const end = M.onScreen(PT[0] / 2, 284), D3 = 568 * K / (2 * Math.tan(12 * Math.PI / 180));
  const cam = keys(t, [[0, [0, 11.4, 4.5, 86, 90, 5, 24]], [T.turn, [0, 12.6, 1.5, 80, 84, 6, 24], E.linear], [T.home - .1, [0, 13.4, -9, 92, 0, 9, 24], E.cine], [T.push - .3, [0, 15.6, -13, 60, 0, 14, 24], E.reveal], [T.flat, [...end, D3, 0, TILT, 24], E.cine]]); M.view(cam);
  // palavras atrás do computador
  const drift = t * 14; say(g, 'Tem alguém', 130 - drift, 300, 184, .02, T.turn + .1, INK, { st: .4, align: 'left' }); say(g, 'no seu Mac.', 130 - drift, 470, 184, .82, T.turn + .15, INK, { st: .2, align: 'left' });
  say(g, 'Este é o Otto.', 960, 200, 170, T.home, T.push + .15, INK, { st: .1 });
  g.drawImage(M.render(t, true), 0, 0, S.W, S.H);
  if (t < T.home) { // Otto em 3D: posição no mundo, desenho plano
    const deck = 1.2, zs = [24, 17, 10.4, 4, -2.4]; let p, sq = 0, air = 0, rot = 0;
    if (t < 1.6) { const i = Math.floor(t / B), q = (t % B) / B; p = [0, lerp(i >= 2 ? deck : (i === 1 ? lerp(0, deck, q) : 0), i >= 1 ? deck : 0, q) + 4.4 * hop(t, i * B, (i + 1) * B), lerp(zs[i], zs[i + 1], q)]; air = Math.sin(Math.PI * q); sq = q < .16 ? .24 * (1 - q / .16) : -.12 * air; }
    else { const top = M.onLid(0, M.LH + .05, -.2); if (t < T.lidJump) { p = [0, deck, zs[4]]; sq = .36 * Math.sin(Math.PI * range(t, 1.6, 2.06)); } else if (t < T.onLid) { const q = range(t, T.lidJump, T.onLid); p = [0, lerp(deck, top[1], q) + 4.5 * 4 * q * (1 - q), lerp(zs[4], top[2], q)]; air = 1; sq = -.2; rot = -q * Math.PI * 2; }
      else if (t < T.dive) { p = top; const land = Math.exp(-(t - T.onLid) * 8) * Math.cos((t - T.onLid) * 22); sq = .3 * land + .3 * Math.sin(Math.PI * range(t, T.dive - .24, T.dive + .1)); }
      else { const q = range(t, T.dive, T.home), a = top, b = M.onScreen(PT[0] / 2, 26, .1); p = [0, lerp(a[1], b[1], q * q) + 3.6 * 4 * q * (1 - q), lerp(a[2] , b[2], q) + 1.5 * Math.sin(Math.PI * q)]; sq = -.22 * (1 - q) + .15 * q; air = 1; } }
    const [x, y, k] = M.project(p); const s = 5.4 * k * (t > T.dive ? lerp(1, .72, range(t, T.dive, T.home)) : 1);
    const lk = t < 2.45 ? [1, -.35] : t < 3.3 ? [0, 0] : [Math.sin(t * 5) * .5, .7]; otto(g, x, y, s, { color: INK, sq, air, rot, look: lk, blink: blinkAt(t, 2.75, 3.0, 3.9), walk: t * 16 * (t < 1.6) });
  }
}
function actScreen(S, g, t) { // plano fechado: mesma escala em que o 3D terminou
  const Z = lerp(1920 / 1010.8, 2.75, at(t, T.flat, T.touch - T.flat + .3, E.cine)); g.save(); g.translate(960 - 756 * Z, 0); g.scale(Z, Z); paintScreen(g, t); g.restore();
}
function corner(g, t, x, y, o = {}) { otto(g, x, y, 25, { color: YELLOW, look: [-.6, .5], ...o }); }

function actOpen(S, g, t) { // painel abre com um cartão por nota; a câmera acha o Otto no canto e entra no olho dele
  S.fill(g, YELLOW); const P = PG.inicio;
  slam(g, 'ABRE.', 960, 900, 460, T.open, T.meet + .1, INK);
  const w = track(t, [[T.open - .01, 250], [T.open, P.w]], { mass: 1, damping: 17, stiffness: 210 }), h = track(t, [[T.open - .01, 60], [T.open, P.h]], { mass: 1, damping: 15, stiffness: 190 });
  const z0 = lerp(2.75, 1.42, sp(t, T.open, { mass: 1, damping: 22, stiffness: 240 })), q1 = at(t, T.meet - .05, .75, E.slide), q2 = E.accel(range(t, T.eye, T.pull));
  const Z = z0 * Math.pow(15 / 1.42, q1) * Math.pow(620 / 15, q2); const ox = P.ox, oy = 33, er = 25 * .175, px = ox - er * 1.17, py = oy - 2.5 - 25 * .82 * .57;
  const fx = lerp(lerp(0, ox - 13, q1), px, at(t, T.eye - .1, .4, E.cine)), fy = lerp(lerp(540 / z0, 14, q1), py, at(t, T.eye - .1, .4, E.cine)); const shake = Math.exp(-(t - T.open) * 9) * 16;
  g.save(); g.translate(960 + Math.sin(t * 90) * shake, 540 + Math.cos(t * 77) * shake); g.scale(Z, Z); g.translate(-fx, -fy); body(g, w, h); g.save(); g.clip();
  g.globalAlpha = at(t, T.open + .1, .2, E.soft); crop(g, 'inicio', [300, 0, 800, 36], -400, 0); g.globalAlpha = 1;
  P.cards.forEach((r, i) => { const a = T.open + i * .2; if (t < a) return; const q = sp(t, a, POP); card(g, 'inicio', r, r[0] - 700 + r[2] / 2, r[1] + r[3] / 2, lerp(.55, 1, q), clamp((t - a) / .06)); });
  g.restore();
  const a = 14.0; if (t > a) { const q = sp(t, a, POP); corner(g, t, ox, oy + (1 - q) * 14, { sq: (1 - q) * -.3 + .16 * pulse(t, 14.9, .2), blink: blinkAt(t, 14.7), look: t < T.eye ? [-.9, .1] : [0, 0], mood: 'idle' }); }
  g.restore();
  if (t > T.meet + .3) { const o = at(t, T.eye, .18, E.exit); say(g, 'Oi, eu sou', 430, 560, 128, 14.8, T.eye - .02, PAPER, { st: .07 }); say(g, 'o Otto.', 430, 710, 128, 15.0, T.eye - .02, YELLOW, { st: .07 }); }
}
const HAUL = [0, .2, .4, .6, .8, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.4];
const TRAIN = [{ i: 0, w: 'Música', x: 1420, s: 2.5, y: 705 }, { i: 1, w: 'Claude', x: 2640, s: 3.6, y: 705 }, { i: 2, w: 'ChatGPT', x: 3800, s: 3.6, y: 705 }, { i: 6, w: 'Seus apps', x: 5130, s: 2.35, y: 700, r: [488, 181, 424, 39] }];
function actPull(S, g, t) { // cada nota é um puxão na corda
  S.fill(g, '#000'); const u = t - T.pull, step = 4960 / HAUL.length; let off = 0, eff = 0; HAUL.forEach(h => { const q = at(u, h, .26, E.fast); off += q * step; eff = Math.max(eff, u >= h ? Math.exp(-(u - h) * 9) : 0); });
  off += 1100 * E.accel(range(u, 2.75, 3.2)); const X = x => x - off + 260; const wall = X(6230);
  g.fillStyle = '#18181b'; g.fillRect(0, 975, S.W, 200);
  g.strokeStyle = '#8c6a2a'; g.lineWidth = 14; g.lineCap = 'round'; g.beginPath(); g.moveTo(-40, 720); g.quadraticCurveTo(1100, 726 + (1 - eff) * 46, 2000, 706); g.stroke(); g.strokeStyle = '#c99a45'; g.lineWidth = 5; g.stroke();
  TRAIN.forEach((c, k) => { const x = X(c.x), r = PG.inicio.cards[c.i]; if (x < -900 || x > 2900) return; S.text(g, c.w, x, 410, 270, [YELLOW, '#FF8A5C', PAPER, YELLOW][k], { ...D, align: 'center' }); g.save(); g.translate(x, c.y); g.rotate(-.03 * eff + .012 * Math.sin(u * 9 + k)); card(g, 'inicio', c.r || r, 0, 0, c.s); g.restore(); });
  if (wall < 1920) { g.fillStyle = GREEN; g.fillRect(wall, 0, 4000, S.H); }
  const lean = .06 + .16 * eff, hand = (x, y) => [(x * Math.cos(lean) - y * Math.sin(lean)), (x * Math.sin(lean) + y * Math.cos(lean))], h1 = hand(.80 - eff * .14, -.80), h2 = hand(.56 - eff * .14, -.80), ox = 300 - 40 * E.accel(range(u, 2.75, 3.2)); otto(g, ox, 985, 330, { color: YELLOW, rot: -lean, look: [1, -.15], sq: .1 * eff, walk: off / 90, blink: blinkAt(t, 17.35, 18.4), arms: [[1, ...h1, -.12], [.7, ...h2, .25]] });
}
function actWarn(S, g, t) {
  S.fill(g, GREEN); const h = track(t, [[0, -20], [T.warn + .02, 33.5], [T.notice, 95]], POP), w = track(t, [[0, 190], [T.notice, 380]], SOFT), Z = 3.9;
  say(g, 'Terminou?', 700, 700, 240, T.warn, T.pages[0] - .16, INK); say(g, 'Ele avisa.', 700, 930, 240, T.notice + .4, T.pages[0] - .12, INK);
  const j = hop(t, T.notice, T.notice + .4) + hop(t, T.notice + .4, T.notice + .8) * .9 + hop(t, T.notice + .8, T.notice + 1.2) * .8; shadow(g, 1610, 1010, 150 * (1 - j * .4)); const inq = sp(t, T.warn, POP);
  otto(g, 1610, 1000 - j * 170 + (1 - inq) * 420, 300, { color: INK, mood: t > T.notice ? 'happy' : 'idle', look: [-.6, -.9], air: j, sq: -.1 * j + .2 * Math.max(0, 1 - j * 8) * (t > T.notice ? 1 : 0), arms: t > T.notice ? [[-1, -.72, -.78 - j * .1, .1], [1, .72, -.78 - j * .1, -.1]] : null });
  g.save(); g.translate(960, 0); g.scale(Z, Z); body(g, w, Math.max(2, h)); g.clip(); const q = at(t, T.notice + .06, .25, E.reveal); if (q > 0) { g.globalAlpha = q; crop(g, 'aviso', [512, 40, 376, 48], -188, 40 - (1 - q) * 12); } g.restore();
}
const PAGES = [['foco', 'Foco', RED, 1.66], ['reuniao', 'Reunião', PAPER, 2.1], ['arquivos', 'Arquivos', YELLOW, 1.66]];
function actPages(S, g, t) { // a cor nova desce do painel, o painel muda de largura
  const k = PAGES.findLastIndex((_, i) => t >= T.pages[i]), base = k ? PAGES[k - 1][2] : GREEN; S.fill(g, base);
  const f = at(t, T.pages[k], .34, E.fast); g.save(); g.translate(960, 0); g.fillStyle = PAGES[k][2]; notchPath(g, lerp(1300, 2500, f), lerp(200, 1500, f), 0, 240); g.fill(); g.restore();
  const w = track(t, [[0, 380], [T.pages[0], PG.foco.w], [T.pages[1], PG.reuniao.w], [T.pages[2], PG.arquivos.w]], SOFT), h = track(t, [[0, 95], [T.pages[0], PG.foco.h], [T.pages[1], PG.reuniao.h], [T.pages[2], PG.arquivos.h]], SOFT), Z = track(t, [[0, 3.9], [T.pages[0], 1.66], [T.pages[1], 2.1], [T.pages[2], 1.66]], OUT);
  const [key, word] = PAGES[k], a0 = T.pages[k], up = at(t, T.fall - .16, .2, E.exit);
  slam(g, word, 960, 890, S.fit(word, 1640, 440, D), a0, T.pages[k + 1] ?? T.fall, INK);
  g.save(); g.translate(960, -up * 460); g.scale(Z, Z); body(g, w, h); g.save(); g.clip(); g.globalAlpha = at(t, a0 + .04, .15, E.soft); crop(g, key, [300, 0, 690, 36], -400, 0); g.globalAlpha = 1;
  PG[key].cards.forEach((r, i) => { const s0 = a0 + .04 + i * .05, q = sp(t, s0, POP); if (t > s0) card(g, key, r, r[0] - 700 + r[2] / 2 + (1 - q) * 90, r[1] + r[3] / 2, lerp(.9, 1, q), clamp((t - s0) / .08)); }); g.restore();
  corner(g, t, w / 2 - 33.5, 33 - hop(t, a0, a0 + .3) * 7, { look: [-.7, .6], blink: blinkAt(t, a0 + .45) }); g.restore();
}
const FLIP = [YELLOW, PAPER, RED, GREEN, PAPER, YELLOW];
function actDance(S, g, t) { // anel de letras girando, uma cor por tempo
  const u = t - T.fall, k = Math.min(5, Math.floor(u / B + 1e-6)), hit = beatHit(u); S.fill(g, FLIP[k]); const inq = sp(t, T.fall + .18, SOFT), cy = 540;
  g.save(); g.translate(960, cy); g.rotate(u * 1.15); const txt = 'MAC OTTO  MAC OTTO  MAC OTTO  ', R = lerp(150, 372, inq) + hit * 20, size = 142; const ws = [...txt].map(c => S.tw(c, size, D) + size * .012), tot = ws.reduce((a, b) => a + b, 0); let ac = 0; S.setFont(g, size, D);
  [...txt].forEach((c, i) => { const a = (ac + ws[i] / 2) / tot * Math.PI * 2; ac += ws[i]; g.save(); g.rotate(a); g.translate(0, -R); S.text(g, c, 0, 0, size, k % 2 ? (FLIP[k] === PAPER ? RED : PAPER) : INK, { ...D, align: 'center' }); g.restore(); }); g.restore();
  const fallq = range(t, T.fall, T.fall + .2), y0 = lerp(-200, cy + 150, fallq * fallq), q = (u % B) / B, j = u < .2 ? 0 : 4 * q * (1 - q), turn = [0, 0, 1, 0, 1, 0][k]; const sx = turn ? Math.cos(q * Math.PI * 2) : 1;
  otto(g, 960, y0 - j * 55, 330, { color: INK, sq: .22 * hit * (u > .2 ? 1 : 0) - .08 * j, sx: Math.abs(sx) < .08 ? .08 : sx, rot: (k % 2 ? 1 : -1) * .13 * j, look: [k % 2 ? .8 : -.8, -.1], mood: k === 3 ? 'happy' : 'idle', air: j, arms: k % 2 ? [[-1, -.78, -.95, .15], [1, .82, -.35, .1]] : [[-1, -.82, -.35, -.1], [1, .78, -.95, -.15]] });
}
function actDark(S, g, t) { // apagou a luz: só os olhos
  S.fill(g, INK); const u = t - T.dark, r0 = 440 * .175, wide = at(t, 28.0, .75, E.accel), lk = keys(t, [[25.6, [-.8, -.1]], [25.95, [-1, 0], E.fast], [26.2, [1, 0], E.fast], [26.42, [0, .95], E.fast], [27.9, [0, .95]], [28.05, [0, 0], E.fast], [40, [0, 0]]]);
  const up = at(t, 26.2, .35, E.cine) * (1 - at(t, 28.0, .3, E.cine)), tr = wide * 7; for (const k of [-1, 1]) eye(g, 960 + k * r0 * 1.17 * (1 + wide * .5) + lk[0] * 26 + Math.sin(t * 95 + k) * tr, 560 + 195 - 44 - 361 * .57 - up * 150 + Math.cos(t * 88) * tr, r0 * (1 + wide * .55) * (1 + .1 * up), { look: lk, blink: blinkAt(t, 25.72, 27.12), pupil: lerp(.52, .3, wide) });
  say(g, 'Meu código é aberto.', 960, 730, 170, 26.4, 27.12, PAPER, { st: .09 }); say(g, 'Faz o seu Otto.', 960, 730, 190, T.own, 28.05, YELLOW, { st: .09 });
}
const VAR = [{ c: INK, bg: YELLOW }, { c: '#2F6BFF', bg: PAPER, eyes: 'um' }, { c: '#FF7AC6', bg: INK }, { c: GREEN, bg: '#5B2BE0', eyes: 'tres' }, { c: INK, bg: RED, hat: 'cartola' }, { c: YELLOW, bg: '#2F6BFF', hat: 'oculos' }, { c: PAPER, bg: GREEN, hat: 'fone', pupil: .6 }, { c: RED, bg: PAPER, hat: 'festa' }, { c: '#5B2BE0', bg: '#FF7AC6', hat: 'bone' }, { c: GREEN, bg: YELLOW, hat: 'folha' }, { c: YELLOW, bg: INK, hat: 'fone' }, { c: INK, bg: GREEN, eyes: 'tres', hat: 'festa' }];
const pose = (t, i) => { const q = (((t + (i % 2) * B / 2) % B) + B) % B / B, j = 4 * q * (1 - q), m = i % 3; return { j, o: { sq: .2 * Math.exp(-q * 7) - .06 * j, rot: (Math.floor(t / B) + i) % 2 ? .1 * j : -.1 * j, air: j, look: [((Math.floor(t / (B * 2)) + i) % 3 - 1) * .8, .1], blink: blinkAt(t % 2.4, hash(i) * 2.1), arms: m === 0 ? [[-1, -.78, -.92, .15], [1, .78, -.92, -.15]] : m === 1 ? [[-1, -.78, -.3, -.1], [1, .78, -.92, -.15]] : null } }; };
function actVariants(S, g, t) {
  const u = t - T.again, k = Math.min(7, Math.floor(u / B + 1e-6)), v = VAR[k], p = pose(t, 0); S.fill(g, v.bg); const ink = [INK, '#5B2BE0', '#2F6BFF'].includes(v.bg) ? PAPER : INK;
  const w = k < 4 ? 'Muda a cor.' : 'Troca a roupa.', a = T.again + (k < 4 ? 0 : 1.6); say(g, w, 960, 1000, 210, a, a + 1.5, ink, { st: .05 });
  const pop = sp(t, T.again + k * B, POP); otto(g, 960, 760 - p.j * 60, 480 * lerp(1.12, 1, pop), { color: v.c, hat: v.hat, eyes: v.eyes, pupil: v.pupil, ...p.o, look: [0, 0], blink: 0, arms: k % 2 ? [[-1, -.78, -.92, .15], [1, .78, -.92, -.15]] : [[-1, -.8, -.3, -.1], [1, .8, -.3, .1]] });
}
function actWall(S, g, t) { // o recuo mostra que são centenas
  const z = keys(t, [[T.wall, 1], [T.wall + .4, .62, E.fast], [T.wall + .8, .42, E.fast], [T.wall + 1.2, .30, E.fast], [T.wall + 1.6, .215, E.fast], [T.name, .19, E.linear]]), CW = 960, CH = 800, cols = Math.ceil(960 / z / CW + .5), rows = Math.ceil(540 / z / CH + .7);
  S.fill(g, INK); g.save(); g.translate(960, 540); g.rotate(-.05 * range(t, T.wall, T.name)); g.scale(z, z);
  const slide = (t - T.wall) * 0; for (let r = -rows; r <= rows; r++) for (let c = -cols - 1; c <= cols + 1; c++) { const i = Math.abs((c * 5 + r * 7 + 1200) % 12), v = r === 0 && c === 0 ? VAR[7] : VAR[(i + 7) % 12]; const x = c * CW + slide, y = r * CH; g.fillStyle = v.bg; g.fillRect(x - CW / 2 - 1, y - CH / 2 - 1, CW + 2, CH + 2); const p = pose(t, Math.abs(c * 3 + r * 5)); otto(g, x, y + 270 - p.j * 70, 470, { color: v.c, hat: v.hat, eyes: v.eyes, pupil: v.pupil, ...p.o }); }
  g.restore();
  const q = sp(t, T.plate, POP), ir = E.accel(range(t, T.iris, T.name)); if (t > T.plate) { const w = lerp(1480 * lerp(.5, 1, q), 4200, ir), h = lerp(330 * lerp(.3, 1, q), 3000, ir); g.save(); g.translate(960, 540); g.rotate(-.05 * (1 - ir)); g.fillStyle = INK; g.beginPath(); g.roundRect(-w / 2, -h / 2, w, h, 165); g.fill(); const o = at(t, T.iris, .16, E.exit); g.globalAlpha = clamp((t - T.plate) / .06); g.save(); g.scale(1 - o * .3, 1 - o * .3); g.globalAlpha *= 1 - o; S.text(g, 'Código aberto.', 0, 66, 186, YELLOW, { ...D, align: 'center' }); g.restore(); g.restore(); }
}
// letras da marca: o "O" é um olho
function glyph(g, ch, x, y, em, color, o = {}) { // x = centro, y = base
  if (ch === 'O') { const r = em * .372; g.save(); g.translate(x, y - em * .363); g.scale(1, o.sy ?? 1); g.fillStyle = color; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill(); g.fillStyle = o.hole; g.beginPath(); g.arc(0, 0, r * .62, 0, 7); g.fill(); g.restore(); if (o.eye > 0 && !(o.blink > .55)) eye(g, x, y - em * .363, r * .64 * Math.min(1.05, o.eye), { look: o.look, blink: o.blink, pupil: .5, mood: 'idle' }); if (o.blink > .55) { g.fillStyle = color; g.save(); g.beginPath(); g.arc(x, y - em * .363, r * .66, 0, 7); g.fill(); g.restore(); g.strokeStyle = o.hole; g.lineWidth = em * .035; g.lineCap = 'round'; g.beginPath(); g.moveTo(x - r * .4, y - em * .363); g.lineTo(x + r * .4, y - em * .363); g.stroke(); } return; }
  S0.text(g, ch, x, y, em, color, { ...D, wt: 900, ls: 0, align: 'center' });
}
const LW = { C: .74, O: .775, U: .72, T: .665, M: .9, A: .75 };
function actName(S, g, t) { // COUTO perde o C, o U vira T: OTTO
  S.fill(g, INK); const em = 440, y = 720, L = ['C', 'O', 'U', 'T', 'O'], drop = at(t, T.kick, .4, E.fast), wid = L.map((c, i) => (i === 0 ? LW.C * (1 - drop) : i === 2 ? lerp(LW.U, LW.T, at(t, T.flip, .3, E.cine)) : LW[c]) * em); const tot = wid.reduce((a, b) => a + b, 0); let x = 960 - tot / 2;
  const hit = t < T.kick ? 0 : Math.exp(-(t - T.kick) * 8) * Math.sin((t - T.kick) * 30); const lk = keys(t, [[T.eyes, [0, 0]], [T.eyes + .15, [-1, 0], E.fast], [T.eyes + .4, [-1, 0]], [T.eyes + .55, [1, 0], E.fast], [T.mac, [0, -.9], E.fast]]);
  L.forEach((c, i) => { const a = T.name + i * .2, cx = x + wid[i] / 2; x += wid[i]; if (t < a) return; const q = sp(t, a, POP), k = lerp(1.7, 1, q); g.save(); g.globalAlpha = clamp((t - a) / .05);
    if (i === 0) { const f = Math.max(0, t - T.kick); if (f > .7) return g.restore(); g.translate(960 - (L.reduce((s, ch) => s + LW[ch], 0) * em) / 2 + LW.C * em / 2 + f * 300, y - 200 - f * 2300 + f * f * 1500); g.rotate(f * 9); g.scale(k, k); glyph(g, 'C', 0, 200, em, YELLOW); }
    else { g.translate(cx + hit * 26, y - 200); g.scale(k, k); let ch = c; if (i === 2) { const f = range(t, T.flip, T.flip + .32); g.scale(1, Math.max(.03, Math.abs(Math.cos(Math.PI * f)))); if (f > .5) ch = 'T'; } glyph(g, ch, 0, 200, em, YELLOW, { hole: INK, eye: t > T.eyes ? sp(t, T.eyes + (i > 2 ? .05 : 0), POP) : 0, look: lk, blink: blinkAt(t, T.eyes + .42) }); }
    g.restore(); });
  // Otto corre, chuta e sai andando
  if (t > 36.35) { const x0 = 960 - 3.6 * em / 2; const run = range(t, 36.35, T.kick), ex = at(t, T.kick + .12, .6, E.accel); const px = lerp(-200, x0 - 26, run) - ex * 500, kq = pulse(t, T.kick - .06, .3); otto(g, px, 728 - hop(t, T.kick - .24, T.kick + .14) * 150, 210, { color: PAPER, look: [ex > .02 ? -1 : 1, -.2], walk: t * 26, rot: .12 * run - .35 * kq, sq: -.08 * kq, arms: [[1, .7, -.25 - .3 * kq, 0]], mood: ex > 0 ? 'happy' : 'idle' }); }
}
function actMark(S, g, t) { // assinatura
  S.fill(g, YELLOW); const y1 = 505, y2 = 858, em = 440, DEP = '#D98200'; const u = t - T.hit, end = u < 0 ? 0 : Math.exp(-u * 6) * Math.sin(u * 30), rays = clamp((t - T.mac) / .5); // raios lentos atrás
  g.save(); g.translate(960, 560); g.rotate(t * .12); g.fillStyle = 'rgba(255,255,255,.17)'; for (let i = 0; i < 12; i++) { g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, 1500 * E.fast(rays), i * Math.PI / 6, i * Math.PI / 6 + .26); g.fill(); } g.restore();
  if (u > 0) { const q = at(t, T.hit, .7, E.fast); g.strokeStyle = rgba(PAPER, (1 - q)); g.lineWidth = 90 * (1 - q) + 1; g.beginPath(); g.arc(960, 560, 200 + q * 1100, 0, 7); g.stroke(); }
  const lk = keys(t, [[T.mac, [0, -.9]], [39.2, [0, -.9]], [39.35, [-.9, .2], E.fast], [40.0, [-.9, .2]], [40.15, [0, .9], E.fast], [41.5, [0, .9]], [41.62, [0, 0], E.fast], [42.5, [0, 0]], [42.62, [.9, -.5], E.fast], [43.1, [.9, -.5]], [43.2, [0, 0], E.fast], [50, [0, 0]]]);
  const rowL = (str, y, a0, st) => { const w = [...str].map(c => LW[c] * em), tot = w.reduce((a, b) => a + b, 0); let x = 960 - tot / 2; [...str].forEach((c, i) => { const a = a0 + i * st, cx = x + w[i] / 2; x += w[i]; if (t < a) return; const q = st ? sp(t, a, POP) : 1, k = lerp(1.8, 1, q) * (1 + end * .06), b = beatHit(t - T.mac, 10) * (t < T.hit ? 1 : 0); g.save(); g.translate(cx, y - em * .36 - b * 10); g.scale(k, k); g.globalAlpha = clamp((t - a) / .04 + (st ? 0 : 1));
      for (let d = 22; d > 0; d -= 1) { if (c === 'O') { g.fillStyle = DEP; g.beginPath(); g.arc(d, d, em * .372, 0, 7); g.fill(); } else S.text(g, c, d, em * .36 + d, em, DEP, { ...D, wt: 900, ls: 0, align: 'center' }); }
      glyph(g, c, 0, em * .36, em, INK, { hole: YELLOW, eye: 1, look: lk, blink: i === 3 ? blinkAt(t, 39.7, 41.2, 43.22, 43.6) : blinkAt(t, 39.7, 41.2, 43.22) }); g.restore(); }); };
  rowL('MAC', y1, T.mac, .1333); rowL('OTTO', y2, 0, 0);
  // Otto pequeno, sentado em cima do nome
  const a = T.mac + .8, q = sp(t, a, { mass: 1, damping: 13, stiffness: 190 }), topY = y1 - em * .727 + 8, hj = u > 0 ? hop(t, T.hit, T.hit + .45) : 0; if (t > a) otto(g, 960 + 1.0 * em, lerp(-60, topY, q) - hj * 34, 126, { color: RED, sq: .12 * beatHit(t - T.mac, 8) * (t < T.hit ? 1 : 0) - .1 * hj, look: [-.7, .6], blink: blinkAt(t, 40.6, 42.3), mood: t > 43.55 || (u > 0 && u < .8) ? 'happy' : 'idle', arms: u > 0 && u < 1.0 ? [[-1, -.78, -.92, .15], [1, .78, -.92, -.15]] : null });
  say(g, 'Código aberto no GitHub. Feito por Couto.', 960, 988, 60, T.tag, 60, INK, { wt: 700, ls: -.03, st: .05 });
}
export function draw(S, g, t) {
  t = clamp(t, 0, meta.DUR); say.t = t;
  if (t < T.flat) act3D(S, g, t); else if (t < T.open) actScreen(S, g, t); else if (t < T.pull) actOpen(S, g, t); else if (t < T.warn) actPull(S, g, t); else if (t < T.pages[0]) actWarn(S, g, t);
  else if (t < T.fall) actPages(S, g, t); else if (t < T.dark) actDance(S, g, t); else if (t < T.again) actDark(S, g, t); else if (t < T.wall) actVariants(S, g, t); else if (t < T.name) actWall(S, g, t); else if (t < T.mac) actName(S, g, t); else actMark(S, g, t);
  for (const f of [T.open, T.again]) { const q = t - f; if (q >= 0 && q < .1) { g.fillStyle = `rgba(255,255,255,${.75 * (1 - q / .1)})`; g.fillRect(0, 0, S.W, S.H); } }
}
