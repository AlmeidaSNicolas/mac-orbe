// Notebook 3D genérico (sem marca), com a tela pintada em pontos. Fundo transparente: o cenário é 2D.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { rrShape } from '../engine/three/device.js';
export const PT = [1512, 982], SW = 30.2, SH = SW * PT[1] / PT[0], K = SW / PT[0];
export const TILT = 18; // inclinação da tampa para trás, em graus
export function makeMac(W, H, paint) {
  const r = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true }); r.setPixelRatio(1); r.setSize(W, H);
  r.outputColorSpace = THREE.SRGBColorSpace; r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 1.05;
  const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(24, W / H, 1, 500);
  scene.environment = new THREE.PMREMGenerator(r).fromScene(new RoomEnvironment(), .03).texture;
  const key = new THREE.DirectionalLight('#fff', 2.4); key.position.set(-20, 40, 30); scene.add(key, new THREE.HemisphereLight('#fff', '#ff8a80', .5));
  const alu = new THREE.MeshPhysicalMaterial({ color: '#b9bcc4', metalness: .92, roughness: .34, envMapIntensity: 1.1 });
  const BW = 31.3, BD = 22.2, BH = 1.05, LT = .42;
  const base = new THREE.Mesh(new RoundedBoxGeometry(BW, BH, BD, 6, .45), alu); base.position.y = BH / 2 + .12; scene.add(base);
  // teclado e trackpad como textura
  const kc = document.createElement('canvas'); kc.width = 1600; kc.height = 1130; const g = kc.getContext('2d'); g.fillStyle = '#101114'; g.beginPath(); g.roundRect(130, 70, 1340, 560, 26); g.fill();
  for (let y = 0; y < 6; y++) { const n = [14, 14, 14, 13, 12, 9][y]; for (let x = 0; x < n; x++) { const w = 1300 / n; let a = 150 + x * w, b = w - 12; if (y === 5) { a = 150 + [0, 95, 190, 290, 400, 880, 990, 1090, 1190][x]; b = [83, 83, 88, 98, 468, 98, 88, 88, 98][x]; } g.fillStyle = '#25272c'; g.beginPath(); g.roundRect(a, 86 + y * 90, b, 76, 12); g.fill(); } }
  g.strokeStyle = 'rgba(0,0,0,.28)'; g.lineWidth = 4; g.beginPath(); g.roundRect(520, 680, 560, 400, 24); g.stroke();
  const kt = new THREE.CanvasTexture(kc); kt.colorSpace = THREE.SRGBColorSpace; kt.anisotropy = 8;
  const deck = new THREE.Mesh(new THREE.PlaneGeometry(BW - .6, BD - .6), new THREE.MeshStandardMaterial({ map: kt, transparent: true, roughness: .7 })); deck.rotation.x = -Math.PI / 2; deck.position.y = BH + .125; scene.add(deck);
  const lid = new THREE.Group(); lid.position.set(0, BH + .05, -BD / 2 + .35); scene.add(lid); const LH = SH + 1.5;
  const back = new THREE.Mesh(new THREE.ExtrudeGeometry(rrShape(BW - .1, LH - .1, .85), { depth: LT - .1, bevelEnabled: true, bevelSize: .05, bevelThickness: .05, bevelSegments: 4, curveSegments: 32 }), alu); back.position.set(0, LH / 2, -LT + .05); lid.add(back);
  const bez = new THREE.Mesh(new THREE.ShapeGeometry(rrShape(BW - .08, LH - .08, .86), 32), new THREE.MeshBasicMaterial({ color: '#050506' })); bez.position.set(0, LH / 2, .012); lid.add(bez);
  const sc = document.createElement('canvas'); sc.width = PT[0] * 2; sc.height = PT[1] * 2; const sg = sc.getContext('2d'); const tex = new THREE.CanvasTexture(sc); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 16;
  const geo = new THREE.ShapeGeometry(rrShape(SW, SH, .35), 32), p = geo.attributes.position, uv = geo.attributes.uv; for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / SW + .5, p.getY(i) / SH + .5);
  const screen = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ map: tex, toneMapped: false })); const SY = LH - .55 - SH / 2; screen.position.set(0, SY, .03); lid.add(screen);
  // sombra de contato
  const shc = document.createElement('canvas'); shc.width = shc.height = 256; const s2 = shc.getContext('2d'); s2.filter = 'blur(16px)'; s2.fillStyle = 'rgba(60,0,0,.8)'; s2.fillRect(44, 58, 168, 140);
  const sh = new THREE.Mesh(new THREE.PlaneGeometry(BW * 1.55, BD * 1.62), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(shc), transparent: true, depthWrite: false })); sh.rotation.x = -Math.PI / 2; sh.position.y = .01; scene.add(sh);
  const v = new THREE.Vector3(), d2 = Math.PI / 180;
  const M = { canvas: r.domElement, LH, topY: LH };
  M.tilt = deg => { lid.rotation.x = -deg * d2; lid.updateMatrixWorld(true); };
  M.onLid = (x, y, z = 0) => { v.set(x, y, z); lid.localToWorld(v); return [v.x, v.y, v.z]; };           // cm na tampa
  M.onScreen = (px, py, z = 0) => M.onLid((px - PT[0] / 2) * K, SY + SH / 2 - py * K, .03 + z);            // pontos da tela
  M.view = ([x, y, z, dist, yaw, pitch, fov]) => { const a = yaw * d2, e = pitch * d2; cam.fov = fov; cam.updateProjectionMatrix(); cam.position.set(x + Math.sin(a) * Math.cos(e) * dist, y + Math.sin(e) * dist, z + Math.cos(a) * Math.cos(e) * dist); cam.lookAt(x, y, z); cam.updateMatrixWorld(true); };
  M.project = ([x, y, z]) => { v.set(x, y, z); const depth = -v.clone().applyMatrix4(cam.matrixWorldInverse).z; v.project(cam); return [(v.x * .5 + .5) * W, (.5 - v.y * .5) * H, H / (2 * depth * Math.tan(cam.fov * d2 / 2))]; }; // x, y, px por cm
  let last = null;
  M.render = (t, live) => { if (live || last === null) { sg.setTransform(2, 0, 0, 2, 0, 0); sg.save(); paint(sg, t); sg.restore(); tex.needsUpdate = true; last = t; } r.render(scene, cam); return r.domElement; };
  return M;
}
