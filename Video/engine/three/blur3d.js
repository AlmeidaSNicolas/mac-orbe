// blur3d.js — desfoque de movimento e profundidade de campo para cenas Three.js por subquadros.
// pose(t) monta a cena inteira para o tempo t (sem estado). track() devolve pontos de referência na tela
// (ex.: cantos do aparelho projetados) para medir a velocidade e decidir quantas amostras usar.
import * as THREE from 'three';
import { clamp } from '../anim.js';

export function makeBlurRenderer(W, { pose, track, shutter = () => 180, aperture = () => 0, focus = () => null, maxSamples = 24, fps = 60 }) {
  const cv = document.createElement('canvas'); cv.width = W.width; cv.height = W.height; cv.id = 'stage-mb';
  Object.assign(cv.style, { position: 'absolute', left: 0, top: 0, display: 'none' }); document.body.appendChild(cv); const g = cv.getContext('2d');
  const _r = new THREE.Vector3(), _u = new THREE.Vector3(), _v = new THREE.Vector3();
  const speed = (a, b) => a.reduce((m, p, i) => Math.max(m, Math.hypot(p[0] - b[i][0], p[1] - b[i][1])), 0);
  return function render(t, { mb = 1, ms = 1 } = {}) {
    const sh = shutter(t) / 360 / fps, ap = aperture(t); let N = 1;
    if (mb) { pose(t - sh / 2); const a = track(); pose(t + sh / 2); const b = track(); const d = Math.min(speed(a, b), 900); N = d < 1.3 ? 1 : clamp(Math.ceil(d / 2.4 * ms), 5, maxSamples * ms); if (ap > 0.004) N = Math.max(N, 16); }
    if (N === 1) { pose(t); W.renderer.render(W.scene, W.camera); cv.style.display = 'none'; W.renderer.domElement.style.display = 'block'; return 1; }
    for (let i = 0; i < N; i++) {
      const cam = pose(t + ((i + 0.5) / N - 0.5) * sh) || focus(t);
      if (ap > 0.004 && cam) { // lente amostrada em disco (espiral de Vogel); foco no alvo da câmera
        const r = Math.sqrt((i + 0.5) / N) * ap, th = i * 2.399963; W.camera.matrixWorld.extractBasis(_r, _u, _v); const dx = Math.cos(th) * r, dy = Math.sin(th) * r;
        W.look([cam.pos[0] + _r.x * dx + _u.x * dy, cam.pos[1] + _r.y * dx + _u.y * dy, cam.pos[2] + _r.z * dx + _u.z * dy], cam.tgt, cam.roll);
      }
      W.renderer.render(W.scene, W.camera); g.globalAlpha = 1 / (i + 1); g.drawImage(W.renderer.domElement, 0, 0);
    }
    g.globalAlpha = 1; cv.style.display = 'block'; W.renderer.domElement.style.display = 'none'; return N;
  };
}
