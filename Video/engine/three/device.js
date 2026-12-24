// device.js — aparelhos 3D procedurais com a tela como textura viva (desenhada em Canvas 2D em pontos).
// Phone: smartphone com moldura metálica, vidro, botões, câmeras e reflexo que responde ao ângulo.
// Screen: monitor/notebook/navegador simplificado (placa com tela) para sites e produtos web.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';

export function rrShape(w, h, r) {
  const s = new THREE.Shape(), x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.absarc(x + w - r, y + r, r, -Math.PI / 2, 0); s.lineTo(x + w, y + h - r); s.absarc(x + w - r, y + h - r, r, 0, Math.PI / 2);
  s.lineTo(x + r, y + h); s.absarc(x + r, y + h - r, r, Math.PI / 2, Math.PI); s.lineTo(x, y + r); s.absarc(x + r, y + r, r, Math.PI, Math.PI * 1.5); return s;
}
function planeUV(geo, w, h) { const p = geo.attributes.position, uv = geo.attributes.uv; for (let i = 0; i < p.count; i++) uv.setXY(i, (p.getX(i) + w / 2) / w, (p.getY(i) + h / 2) / h); uv.needsUpdate = true; return geo; }
const glareMat = () => new THREE.ShaderMaterial({
  transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
  uniforms: { uPhase: { value: 0 }, uStr: { value: 0.1 }, uAngle: { value: 0.6 } },
  vertexShader: 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
  fragmentShader: `varying vec2 vUv; uniform float uPhase,uStr,uAngle;
    void main(){ vec2 p=vUv-.5; float d=p.x*cos(uAngle)+p.y*sin(uAngle)*0.48 - uPhase;
      float band=exp(-d*d*90.)*0.9 + exp(-(d+0.13)*(d+0.13)*900.)*0.5; gl_FragColor=vec4(vec3(1.), band*uStr); }`,
});

class ScreenDevice {
  // tela em pontos (ptW x ptH) desenhada a 'scale' px por ponto
  initScreen(ptW, ptH, scale, sw, sh, sr, z) {
    this.ptW = ptW; this.ptH = ptH; this.scale = scale; this.sw = sw; this.sh = sh; this.k = sw / ptW; this.zs = z;
    this.canvas = document.createElement('canvas'); this.canvas.width = Math.round(ptW * scale); this.canvas.height = Math.round(ptH * scale); this.ctx = this.canvas.getContext('2d');
    this.tex = new THREE.CanvasTexture(this.canvas); this.tex.colorSpace = THREE.SRGBColorSpace; this.tex.anisotropy = 8; this.tex.minFilter = THREE.LinearMipmapLinearFilter;
    this.screenMat = new THREE.MeshBasicMaterial({ map: this.tex, toneMapped: false, transparent: true });
    this.screen = new THREE.Mesh(planeUV(new THREE.ShapeGeometry(rrShape(sw, sh, sr), 64), sw, sh), this.screenMat); this.screen.position.z = z; this.group.add(this.screen);
  }
  // desenha a tela: fn(ctx) em pontos; brightness < 1 escurece (vista explodida, foco em camadas)
  paint(fn, brightness = 1) {
    const g = this.ctx; g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, this.canvas.width, this.canvas.height);
    g.setTransform(this.scale, 0, 0, this.scale, 0, 0); g.save(); fn(g); g.restore();
    if (brightness < 1) { g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = `rgba(0,0,0,${1 - brightness})`; g.fillRect(0, 0, this.canvas.width, this.canvas.height); }
    this.tex.needsUpdate = true;
  }
  // ponto da interface (pt) → coordenadas locais / do mundo (para prender texto, cartões e câmera a um botão real)
  local(x, y, z = 0) { return new THREE.Vector3(-this.sw / 2 + x * this.k, this.sh / 2 - y * this.k, this.zs + 0.002 + z); }
  world(x, y, z = 0) { this.group.updateMatrixWorld(); return this.local(x, y, z).applyMatrix4(this.group.matrixWorld); }
  // pose: [x, y, z] cm e [rx, ry, rz] graus
  set(pos, rot = [0, 0, 0]) { const d = Math.PI / 180; this.group.position.set(...pos); this.group.rotation.set(rot[0] * d, rot[1] * d, rot[2] * d, 'YXZ'); return this; }
}

export class Phone extends ScreenDevice {
  // pt: tamanho da tela em pontos (ex.: 393x852 iPhone 15/16, 412x915 Android). frameColor: cor da moldura.
  constructor({ pt = [393, 852], scale = 3, frameColor = '#8E939E', backColor = '#2A2F3D', width = 7.06 } = {}) {
    super(); this.group = new THREE.Group();
    const bez = width * 0.024, sw = width - 2 * bez, sh = sw * pt[1] / pt[0], w = width, h = sh + 2 * bez, d = width * 0.116, r = width * 0.157;
    this.dims = { w, h, d, r }; const bev = 0.07;
    const frameGeo = new THREE.ExtrudeGeometry(rrShape(w - bev * 2, h - bev * 2, r - bev), { depth: d - bev * 2, bevelEnabled: true, bevelSize: bev, bevelThickness: bev, bevelSegments: 8, curveSegments: 56 });
    frameGeo.translate(0, 0, -(d - bev * 2) / 2);
    this.frameMat = new THREE.MeshPhysicalMaterial({ color: frameColor, metalness: 1, roughness: 0.22, clearcoat: 0.6, clearcoatRoughness: 0.15, envMapIntensity: 1.25 });
    this.group.add(new THREE.Mesh(frameGeo, this.frameMat));
    const glass = new THREE.Mesh(new THREE.ShapeGeometry(rrShape(w - 0.07, h - 0.07, r - 0.035), 64), new THREE.MeshPhysicalMaterial({ color: '#030306', roughness: 0.03, clearcoat: 1, clearcoatRoughness: 0.02, envMapIntensity: 1.6 }));
    glass.position.z = d / 2 + 0.002; this.group.add(glass);
    this.initScreen(pt[0], pt[1], scale, sw, sh, r - bez, d / 2 + 0.004);
    this.glare = new THREE.Mesh(planeUV(new THREE.ShapeGeometry(rrShape(w - 0.08, h - 0.08, r - 0.04), 48), w, h), glareMat()); this.glare.position.z = d / 2 + 0.006; this.group.add(this.glare);
    const back = new THREE.Mesh(new THREE.ShapeGeometry(rrShape(w - 0.07, h - 0.07, r - 0.035), 48), new THREE.MeshPhysicalMaterial({ color: backColor, roughness: 0.42, metalness: 0.1, clearcoat: 0.4 }));
    back.position.z = -d / 2 - 0.002; back.rotation.y = Math.PI; this.group.add(back);
    const pS = w * 0.47, plat = new THREE.Mesh(new RoundedBoxGeometry(pS, pS, 0.12, 6, pS * 0.23), new THREE.MeshPhysicalMaterial({ color: '#333948', roughness: 0.2, metalness: 0.2, clearcoat: 1 }));
    plat.position.set(w / 2 - 0.35 - pS / 2, h / 2 - 0.35 - pS / 2, -d / 2 - 0.06); plat.rotation.y = Math.PI; this.group.add(plat);
    const lensMat = new THREE.MeshPhysicalMaterial({ color: '#05060a', roughness: 0.05, metalness: 0.3, clearcoat: 1, envMapIntensity: 2 });
    const ringMat = new THREE.MeshPhysicalMaterial({ color: '#9aa0ab', metalness: 1, roughness: 0.25 });
    const o = pS * 0.236; [[-o, o], [-o, -o], [o, 0]].forEach(([lx, ly]) => {
      const rg = new THREE.Mesh(new THREE.CylinderGeometry(pS * .19, pS * .2, 0.16, 48), ringMat); rg.rotation.x = Math.PI / 2; rg.position.set(plat.position.x - lx, plat.position.y + ly, -d / 2 - 0.16); this.group.add(rg);
      const ln = new THREE.Mesh(new THREE.CylinderGeometry(pS * .15, pS * .15, 0.18, 48), lensMat); ln.rotation.x = Math.PI / 2; ln.position.copy(rg.position); ln.position.z -= 0.012; this.group.add(ln);
    });
    const btnMat = new THREE.MeshPhysicalMaterial({ color: frameColor, metalness: 1, roughness: 0.3 });
    const btn = (len, x, y) => { const b = new THREE.Mesh(new RoundedBoxGeometry(0.12, len, 0.3, 4, 0.05), btnMat); b.position.set(x, y, 0); this.group.add(b); };
    btn(h * .104, w / 2 + 0.035, h * .148); btn(h * .037, -w / 2 - 0.035, h * .259); btn(h * .07, -w / 2 - 0.035, h * .165); btn(h * .07, -w / 2 - 0.035, h * .077);
    this.group.traverse(m => { if (m.isMesh) m.castShadow = true; }); this.screen.castShadow = false; this.glare.castShadow = false;
  }
  updateGlare(camera, str = 0.09) {
    const q = this.group.getWorldQuaternion(new THREE.Quaternion()); const n = new THREE.Vector3(0, 0, 1).applyQuaternion(q);
    const toCam = camera.position.clone().sub(this.group.getWorldPosition(new THREE.Vector3())).normalize(); const side = new THREE.Vector3(1, 0, 0).applyQuaternion(q);
    this.glare.material.uniforms.uPhase.value = side.dot(toCam) * 1.6 + n.y * 0.4; this.glare.material.uniforms.uStr.value = str;
  }
}

export class Screen extends ScreenDevice {
  // monitor/janela de navegador: pt = tamanho da página (ex.: 1440x900). chrome = altura da barra do navegador em pt (0 = sem barra)
  constructor({ pt = [1440, 900], scale = 1.5, width = 24, bezel = 0.5, depth = 0.6, color = '#1d1f24', radius = 0.6 } = {}) {
    super(); this.group = new THREE.Group();
    const sw = width, sh = width * pt[1] / pt[0];
    const body = new THREE.Mesh(new RoundedBoxGeometry(sw + bezel * 2, sh + bezel * 2, depth, 6, Math.min(radius, depth / 2 - 0.01)), new THREE.MeshPhysicalMaterial({ color, roughness: 0.35, metalness: 0.6, clearcoat: 0.5 }));
    body.castShadow = true; this.group.add(body);
    this.initScreen(pt[0], pt[1], scale, sw, sh, Math.max(0.05, radius - bezel * .6), depth / 2 + 0.004);
  }
}
export { THREE };
