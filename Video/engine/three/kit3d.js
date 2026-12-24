// kit3d.js — peças de motion 3D: palavra letra a letra com máscara, marca-texto, setor de anel extrudado,
// cartão com volume recortado de uma captura real, plano de canvas, placa com volume e planos chapados.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { rrShape } from './device.js';
import { blobShadow } from './world.js';
import { clamp, rng } from '../anim.js';

export const D2R = Math.PI / 180;
const mcv = document.createElement('canvas').getContext('2d');
// cor crua sRGB, para uniforms de ShaderMaterial. Em MeshBasicMaterial passe o hex direto (o three converte) e toneMapped: false
export const srgb = hex => { const n = parseInt(hex.slice(1), 16); const c = new THREE.Color(); c.r = (n >> 16) / 255; c.g = ((n >> 8) & 255) / 255; c.b = (n & 255) / 255; return c; };

// Palavra: cada letra é um plano (unidade = 1 em). Origem no centro (align .5) da linha de base.
export class Word {
  constructor(str, { family = 'Inter', w = 800, color = '#ffffff', ls = 0, px = 300, align = 0.5 } = {}) {
    this.group = new THREE.Group(); this.group.visible = false; this.chars = []; this.str = str;
    const font = `${w} ${px}px "${family}"`; mcv.font = font; mcv.letterSpacing = ls * px + 'px';
    const pad = Math.round(px * 0.14), chH = Math.round(px * 1.5), base = Math.round(px * 1.08);
    const adv = i => mcv.measureText(str.slice(0, i)).width; this.width = adv(str.length) / px - ls;
    [...str].forEach((ch, i) => {
      const x0 = adv(i) / px - this.width * align, gw = mcv.measureText(ch).width; if (ch === ' ') return;
      const cv = document.createElement('canvas'); cv.width = Math.ceil(gw + pad * 2); cv.height = chH; const g = cv.getContext('2d');
      g.font = font; g.fillStyle = color; g.textBaseline = 'alphabetic'; g.fillText(ch, pad, base);
      const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 8;
      const mat = new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, toneMapped: false, side: THREE.DoubleSide });
      const geo = new THREE.PlaneGeometry(cv.width / px, chH / px); geo.translate((cv.width / 2 - pad) / px, (base - chH / 2) / px, 0);
      const mesh = new THREE.Mesh(geo, mat); mesh.position.x = x0; mesh.renderOrder = 3; this.group.add(mesh); this.chars.push({ mesh, mat, x0, w: gw / px, ch, i });
    });
    this.lo = new THREE.Plane(); this.hi = new THREE.Plane();
  }
  put(x, y, z, em, rot = [0, 0, 0]) { const g = this.group; g.visible = true; g.position.set(x, y, z); g.scale.setScalar(em); g.rotation.set(rot[0] * D2R, rot[1] * D2R, rot[2] * D2R, 'YXZ'); this.em = em; this.anim(() => ({})); this.mask(null, null); return this; }
  hide() { this.group.visible = false; return this; }
  // fn(i, n, char) → { dx, dy, dz, a, s, r } em "em"
  anim(fn) { const n = this.chars.length; this.chars.forEach((c, k) => { const o = fn(k, n, c) || {}; c.mesh.position.set(c.x0 + (o.dx || 0), o.dy || 0, o.dz || 0); c.mat.opacity = o.a == null ? 1 : clamp(o.a); c.mesh.visible = c.mat.opacity > 0.004; const s = o.s == null ? 1 : o.s; c.mesh.scale.set(s, s, 1); c.mesh.rotation.z = (o.r || 0) * D2R; }); return this; }
  // subir por máscara: q 0→1, defasagem entre letras 'stag' (fração)
  rise(q, stag = 0.35) { const n = this.chars.length; this.mask(-0.3, 1.02); return this.anim((i) => { const k = clamp((q * (1 + stag) - (i / Math.max(1, n - 1)) * stag)); return { dy: (1 - k) * -1.1 }; }); }
  // máscara: só aparece entre lo e hi (em, em relação à linha de base)
  mask(lo, hi) {
    const g = this.group; g.updateMatrixWorld(); const up = new THREE.Vector3(0, 1, 0).applyQuaternion(g.quaternion).normalize(); const planes = [];
    if (lo != null) { this.lo.setFromNormalAndCoplanarPoint(up, g.position.clone().addScaledVector(up, lo * this.em)); planes.push(this.lo); }
    if (hi != null) { this.hi.setFromNormalAndCoplanarPoint(up.clone().negate(), g.position.clone().addScaledVector(up, hi * this.em)); planes.push(this.hi); }
    this.chars.forEach(c => { c.mat.clippingPlanes = planes.length ? planes : null; }); return this;
  }
  cx(i) { const c = this.chars[i]; return c.x0 + c.w / 2; }
}

// marca-texto: contorno irregular de gesto de mão; revela-se por um plano de corte inclinado (q 0→1)
export class Marker {
  constructor(wCm, hCm, color = '#FFE14D', seed = 3) {
    const pw = 1600, ph = Math.round(pw * hCm / wCm) + 80; const cv = document.createElement('canvas'); cv.width = pw; cv.height = ph; const g = cv.getContext('2d'); const r = rng(seed);
    const m = 40, top = [], bot = [], n = 28, a1 = r() * 6, a2 = r() * 6;
    for (let i = 0; i <= n; i++) { const q = i / n, x = m + q * (pw - 2 * m), bow = Math.sin(q * Math.PI) * -6; top.push([x + (r() - .5) * 6, m + bow + Math.sin(q * 5 + a1) * 7 + (r() - .5) * 5 + q * 10]); bot.push([x + (r() - .5) * 6, ph - m + bow + Math.sin(q * 4 + a2) * 8 + (r() - .5) * 5 - q * 14]); }
    g.fillStyle = color; g.beginPath(); g.moveTo(top[0][0] + 14, top[0][1]); top.forEach(p => g.lineTo(p[0], p[1])); g.lineTo(pw - m + 26, m + (ph - 2 * m) * 0.3); g.lineTo(pw - m + 8, ph - m - 30);
    bot.reverse().forEach(p => g.lineTo(p[0], p[1])); g.quadraticCurveTo(m - 22, ph * 0.6, top[0][0] + 14, top[0][1]); g.fill();
    g.globalCompositeOperation = 'destination-out'; g.lineCap = 'round';
    for (let i = 0; i < 4; i++) { const y = m + 14 + r() * (ph - 2 * m - 28), x0 = pw * (0.9 + r() * 0.06); g.lineWidth = 2 + r() * 4; g.beginPath(); g.moveTo(x0, y); g.lineTo(pw - m + 30, y + (r() - .5) * 8); g.stroke(); }
    const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 8;
    this.plane = new THREE.Plane(); this.mat = new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, toneMapped: false, side: THREE.DoubleSide });
    this.mesh = new THREE.Mesh(new THREE.PlaneGeometry(wCm, wCm * ph / pw), this.mat); this.mesh.visible = false; this.mesh.renderOrder = 2; this.w = wCm;
  }
  put(x, y, z, q, rotZ = -2, sc = 1) {
    const m = this.mesh; m.visible = q > 0.002; m.position.set(x, y, z); m.rotation.set(0, 0, rotZ * D2R); m.scale.setScalar(sc);
    if (q < 0.999) { const n = new THREE.Vector3(-1, 0.22, 0).applyAxisAngle(new THREE.Vector3(0, 0, 1), rotZ * D2R).normalize(); const w = this.w * sc; this.plane.setFromNormalAndCoplanarPoint(n, new THREE.Vector3(x - w * 0.56 + q * w * 1.16, y, z)); this.mat.clippingPlanes = [this.plane]; } else this.mat.clippingPlanes = null;
  }
}

// setor de anel extrudado (cronômetro, progresso, símbolo de marca). Frente na cor exata, lateral mais escura.
function arcShape(R, lw, a0, a1) { const s = new THREE.Shape(); s.absarc(0, 0, R + lw / 2, a0, a1, false); s.absarc(0, 0, R - lw / 2, a1, a0, true); return s; }
export class Arc {
  constructor(face, side) {
    this.mf = new THREE.MeshBasicMaterial({ color: face, toneMapped: false }); this.ms = new THREE.MeshBasicMaterial({ color: side, toneMapped: false });
    this.mesh = new THREE.Mesh(new THREE.BufferGeometry(), [this.mf, this.ms]); this.key = '';
    this.capGeo = new THREE.CylinderGeometry(1, 1, 1, 40); this.capGeo.rotateX(Math.PI / 2);
    this.caps = [0, 1].map(() => { const c = new THREE.Mesh(this.capGeo, [this.ms, this.mf, this.mf]); c.visible = false; this.mesh.add(c); return c; });
  }
  // ângulos em graus (anti-horário); round = pontas redondas
  set(R, lw, a0, a1, depth, round = false) {
    if (a1 < a0) [a0, a1] = [a1, a0]; const full = a1 - a0 >= 359.99; const key = [R, lw, a0, a1, depth].map(v => v.toFixed(3)).join();
    if (key !== this.key) {
      this.key = key; this.mesh.geometry.dispose(); let shape;
      if (full) { shape = new THREE.Shape(); shape.absarc(0, 0, R + lw / 2, 0, Math.PI * 2, false); const h = new THREE.Path(); h.absarc(0, 0, R - lw / 2, 0, Math.PI * 2, true); shape.holes.push(h); }
      else shape = arcShape(R, lw, a0 * D2R, Math.max(a1, a0 + 0.05) * D2R);
      const geo = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: false, curveSegments: Math.max(8, Math.round((a1 - a0) / 3)) }); geo.translate(0, 0, -depth / 2); this.mesh.geometry = geo;
    }
    this.caps.forEach((c, i) => { c.visible = round && !full; if (c.visible) { const a = (i ? a1 : a0) * D2R; c.position.set(Math.cos(a) * R, Math.sin(a) * R, 0); c.scale.set(lw / 2, lw / 2, depth); } });
  }
  color(face, side) { this.mf.color.set(face); this.ms.color.set(side); }
}

// Cartão com volume recortado de uma captura real. crop = [imagem, x, y, w, h, raio] em pontos da captura (captura a 'px' px por ponto)
export class Card {
  constructor(crop, wCm, { depth = 0.14, body = '#ffffff', px = 3 } = {}) {
    const [img, x, y, cw, ch, rad] = crop; const hCm = wCm * ch / cw, r = rad * wCm / cw; Object.assign(this, { w: wCm, h: hCm, crop, px });
    this.group = new THREE.Group(); this.group.visible = false;
    const geo = new THREE.ExtrudeGeometry(rrShape(wCm, hCm, Math.max(0.001, r)), { depth, bevelEnabled: false, curveSegments: 12 }); geo.translate(0, 0, -depth);
    this.body = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: body, toneMapped: false })); this.body.material.color.multiplyScalar(0.86); this.group.add(this.body);
    this.cv = document.createElement('canvas'); this.cv.width = Math.round(cw * px); this.cv.height = Math.round(ch * px); this.g = this.cv.getContext('2d');
    this.tex = new THREE.CanvasTexture(this.cv); this.tex.colorSpace = THREE.SRGBColorSpace; this.tex.anisotropy = 8;
    this.mat = new THREE.MeshBasicMaterial({ map: this.tex, transparent: true, toneMapped: false });
    this.face = new THREE.Mesh(new THREE.PlaneGeometry(wCm, hCm), this.mat); this.face.position.z = 0.004; this.group.add(this.face);
    this.sh = blobShadow(1); this.sh.visible = false; this.paint();
  }
  // mix = [imagem2, x2, y2, q] funde com outro recorte do mesmo tamanho (estado antes/depois); extra(g) desenha por cima em pontos
  paint(mix = null, extra = null) {
    const [img, x, y, cw, ch, rad] = this.crop, g = this.g, k = this.px; g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, this.cv.width, this.cv.height); g.save();
    g.beginPath(); g.roundRect(0, 0, cw * k, ch * k, rad * k); g.clip(); if (img) g.drawImage(img, x * k, y * k, cw * k, ch * k, 0, 0, cw * k, ch * k);
    if (mix && mix[3] > 0) { g.globalAlpha = clamp(mix[3]); g.drawImage(mix[0], mix[1] * k, mix[2] * k, cw * k, ch * k, 0, 0, cw * k, ch * k); g.globalAlpha = 1; }
    if (extra) { g.scale(k, k); g.translate(-x, -y); extra(g); } g.restore(); this.tex.needsUpdate = true;
  }
  put(pos, rot = [0, 0, 0], sc = 1, alpha = 1) { const g = this.group; g.visible = sc > 0.003 && alpha > 0.003; g.position.set(...pos); g.rotation.set(rot[0] * D2R, rot[1] * D2R, rot[2] * D2R, 'YXZ'); g.scale.setScalar(Math.max(sc, 0.0001)); this.mat.opacity = alpha; this.body.material.transparent = alpha < 1; this.body.material.opacity = alpha; return this; }
  shadow(scene, op, dz = 1.4) { if (!this.sh.parent) scene.add(this.sh); const g = this.group; this.sh.visible = g.visible && op > 0.01; this.sh.position.set(g.position.x + 0.35, g.position.y - 0.6, g.position.z - dz); this.sh.scale.set(this.w * 1.3 * g.scale.x, this.h * 1.8 * g.scale.x, 1); this.sh.rotation.z = g.rotation.z; this.sh.material.opacity = op; }
}

// plano de canvas no espaço 3D (tipografia em bloco, gráficos, cartões desenhados)
export class CanvasPlane {
  constructor(pxW, pxH, worldW) {
    this.canvas = document.createElement('canvas'); this.canvas.width = pxW; this.canvas.height = pxH; this.ctx = this.canvas.getContext('2d');
    this.tex = new THREE.CanvasTexture(this.canvas); this.tex.colorSpace = THREE.SRGBColorSpace; this.tex.anisotropy = 8;
    this.mat = new THREE.MeshBasicMaterial({ map: this.tex, transparent: true, depthWrite: false, toneMapped: false, side: THREE.DoubleSide });
    this.mesh = new THREE.Mesh(new THREE.PlaneGeometry(worldW, worldW * pxH / pxW), this.mat); Object.assign(this, { pxW, pxH, worldW });
  }
  paint(fn) { const g = this.ctx; g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, this.pxW, this.pxH); g.save(); fn(g); g.restore(); this.tex.needsUpdate = true; }
}

// placa com volume e face de canvas (linhas de ranking, dias de calendário, cartões desenhados)
export class Slab {
  constructor(w, h, depth, r, color = '#ffffff', pxPerUnit = 220) {
    this.group = new THREE.Group();
    this.body = new THREE.Mesh(new RoundedBoxGeometry(w, h, depth, 5, Math.min(r, depth / 2 - 0.001)), new THREE.MeshPhysicalMaterial({ color, roughness: 0.55, clearcoat: 0.3, clearcoatRoughness: 0.4, envMapIntensity: 0.6 }));
    this.body.castShadow = true; this.group.add(this.body);
    this.face = new CanvasPlane(Math.round(w * pxPerUnit), Math.round(h * pxPerUnit), w); this.face.mesh.position.z = depth / 2 + 0.003; this.group.add(this.face.mesh);
    Object.assign(this, { w, h, d: depth });
  }
}

// plano ou disco chapado na cor exata: fundos, íris, faixas que cobrem o quadro num corte
export function flat(color, disc = false) {
  const m = new THREE.Mesh(disc ? new THREE.CircleGeometry(1, 128) : new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ color, toneMapped: false, depthTest: false, depthWrite: false }));
  m.renderOrder = -5; m.visible = false; m.frustumCulled = false; return m;
}
export { THREE };
