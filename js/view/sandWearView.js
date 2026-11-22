import { WEAR_MAX } from '../logic/sandWear.js';

/**
 * Dynamic sand overlay: starts invisible (flat court), then shows
 * churned / darker scuffs as wear accumulates under the players.
 * @param {THREE.Scene} scene
 * @param {ReturnType<import('../logic/sandWear.js').createSandWear>} wear
 */
export function createSandWearView(scene, wear) {
  const canvas = document.createElement('canvas');
  canvas.width = wear.cols;
  canvas.height = wear.rows;
  const ctx = canvas.getContext('2d');
  const img = ctx.createImageData(wear.cols, wear.rows);
  // clear transparent
  for (let i = 0; i < img.data.length; i += 4) {
    img.data[i + 3] = 0;
  }
  ctx.putImageData(img, 0, 0);

  const tex = new THREE.CanvasTexture(canvas);
  tex.magFilter = THREE.NearestFilter;
  tex.minFilter = THREE.NearestFilter;
  tex.needsUpdate = true;

  const mesh = new THREE.Mesh(
    new THREE.PlaneGeometry(wear.worldW, wear.worldL),
    new THREE.MeshBasicMaterial({
      map: tex,
      transparent: true,
      depthWrite: false,
      side: THREE.DoubleSide,
    }),
  );
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.set(wear.centerX, 0.012, wear.centerZ);
  scene.add(mesh);

  // stable noise offsets so scuffs don't flicker every redraw
  const nA = new Float32Array(wear.cols * wear.rows);
  const nB = new Float32Array(wear.cols * wear.rows);
  for (let i = 0; i < nA.length; i++) {
    nA[i] = Math.random();
    nB[i] = Math.random();
  }

  function rebuild() {
    const { data, cols, rows } = wear;
    const px = img.data;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const i = r * cols + c;
        const w = Math.min(1, data[i] / WEAR_MAX);
        const o = i * 4;
        if (w < 0.02) {
          px[o + 3] = 0;
          continue;
        }
        // churned sand: slightly darker / cooler in hollows, warm highlights on ridges
        const n = nA[i];
        const m = nB[i];
        const hollow = w * (0.55 + n * 0.45);
        const ridge = w * m > 0.72;
        if (ridge) {
          px[o] = 242; px[o + 1] = 214; px[o + 2] = 140; // warm ridge
        } else {
          px[o] = (180 - hollow * 55) | 0;
          px[o + 1] = (150 - hollow * 48) | 0;
          px[o + 2] = (90 - hollow * 30) | 0;
        }
        // opacity grows with wear; keeps early court looking flat
        px[o + 3] = Math.min(210, (28 + w * 195) | 0);
      }
    }
    ctx.putImageData(img, 0, 0);
    tex.needsUpdate = true;
  }

  rebuild();

  return {
    mesh,
    /** Redraw only when the wear map changed. */
    sync() {
      if (wear.consumeDirty()) rebuild();
    },
    reset() {
      wear.reset();
      rebuild();
    },
  };
}
