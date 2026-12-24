// world.js — mundo 3D: renderizador, câmera com lente em mm, luz de estúdio, fundo preso à câmera e sombra de contato.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

// cor crua (sRGB sem conversão) para uniforms de shader que escrevem direto na tela
const raw = hex => { const n = parseInt(hex.replace('#', ''), 16); const c = new THREE.Color(); c.r = (n >> 16) / 255; c.g = ((n >> 8) & 255) / 255; c.b = (n & 255) / 255; return c; };

export function makeWorld(width, height, { bg = ['#ffffff', '#e9e6dc'], exposure = 1 } = {}) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true, alpha: false });
  renderer.setPixelRatio(1); renderer.setSize(width, height); renderer.localClippingEnabled = true;
  renderer.outputColorSpace = THREE.SRGBColorSpace; renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = exposure;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.domElement.id = 'stage'; document.body.appendChild(renderer.domElement);
  const scene = new THREE.Scene();
  const pm = new THREE.PMREMGenerator(renderer); scene.environment = pm.fromScene(new RoomEnvironment(), 0.03).texture;
  const camera = new THREE.PerspectiveCamera(30, width / height, 0.5, 400); scene.add(camera);
  // luz de estúdio de três pontos + ambiente
  const key = new THREE.DirectionalLight('#ffffff', 2.2); key.position.set(-8, 12, 14); key.castShadow = true;
  key.shadow.mapSize.set(1024, 1024); Object.assign(key.shadow.camera, { left: -14, right: 14, top: 14, bottom: -14 }); key.shadow.radius = 8; key.shadow.bias = -0.0004;
  const fill = new THREE.DirectionalLight('#dfe6ff', 0.7); fill.position.set(10, 2, 8);
  const rim = new THREE.DirectionalLight('#ffffff', 1.6); rim.position.set(6, 8, -12);
  const amb = new THREE.HemisphereLight('#ffffff', '#c8cbe0', 0.35);
  scene.add(key, fill, rim, amb);
  // fundo preso à câmera: degradê radial discreto + brilho opcional + pontilhado anti-banding
  const bgm = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    depthWrite: false, depthTest: false,
    uniforms: { cA: { value: raw(bg[0]) }, cB: { value: raw(bg[1]) }, cG: { value: new THREE.Color('#ffffff') }, gp: { value: new THREE.Vector2(.5, .55) }, gs: { value: 0 }, asp: { value: width / height } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=vec4(position.xy,0.9999,1.); }',
    fragmentShader: `varying vec2 vUv; uniform vec3 cA,cB,cG; uniform vec2 gp; uniform float gs,asp;
      float h(vec2 p){ return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453); }
      void main(){ vec2 p=vUv-.5; p.x*=asp; float r=length(p); vec3 c=mix(cA,cB,smoothstep(0.,1.1,r));
        vec2 q=vUv-gp; q.x*=asp; c+=cG*gs*exp(-dot(q,q)*3.2); c+=(h(vUv*1000.)-.5)/255.*2.; gl_FragColor=vec4(c,1.); }`,
  }));
  bgm.frustumCulled = false; bgm.renderOrder = -10; scene.add(bgm);
  const W = { renderer, scene, camera, key, fill, rim, amb, bg: bgm, width, height, vertical: height > width };
  // cor chapada exata: passe a mesma cor em a e b (o shader não passa pelo tone mapping)
  W.setBg = (a, b = a, glow = '#ffffff', gs = 0, gp = [.5, .55]) => { const u = bgm.material.uniforms; u.cA.value.copy(raw(a)); u.cB.value.copy(raw(b)); u.cG.value.copy(raw(glow)); u.gs.value = gs; u.gp.value.set(...gp); };
  // lente em mm (sensor full frame, 24 mm na menor dimensão do quadro)
  W.lens = mm => { const sensor = W.vertical ? 24 * (height / width) : 24; camera.fov = 2 * Math.atan(sensor / (2 * mm)) * 180 / Math.PI; camera.updateProjectionMatrix(); };
  W.look = (pos, target, roll = 0) => { camera.position.set(...pos); camera.up.set(Math.sin(roll), Math.cos(roll), 0); camera.lookAt(...target); };
  // câmera orbital: [alvo x, y, z, distância, giro°, elevação°, rolagem°, lente mm]
  W.orbit = ([x, y, z, dist, yaw, pitch, roll, mm]) => {
    const a = yaw * Math.PI / 180, e = pitch * Math.PI / 180;
    const pos = [x + Math.sin(a) * Math.cos(e) * dist, y + Math.sin(e) * dist, z + Math.cos(a) * Math.cos(e) * dist];
    if (mm) W.lens(mm); W.look(pos, [x, y, z], roll * Math.PI / 180); return { pos, tgt: [x, y, z], roll: roll * Math.PI / 180 };
  };
  // tamanho visível (largura, altura em cm) num plano a 'dist' da câmera: use para caber texto no quadro
  W.view = dist => { const h = 2 * dist * Math.tan(camera.fov * Math.PI / 360); return [h * camera.aspect, h]; };
  W.add = o => { scene.add(o); return o; };
  return W;
}

// sombra de contato: disco suave
export function blobShadow(size = 1, color = '20,22,43') {
  const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d');
  const gr = g.createRadialGradient(128, 128, 10, 128, 128, 128); gr.addColorStop(0, `rgba(${color},.55)`); gr.addColorStop(.5, `rgba(${color},.18)`); gr.addColorStop(1, `rgba(${color},0)`); g.fillStyle = gr; g.fillRect(0, 0, 256, 256);
  return new THREE.Mesh(new THREE.PlaneGeometry(size, size), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(c), transparent: true, depthWrite: false, toneMapped: false }));
}
export { THREE };
