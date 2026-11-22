import { makeTex, flatPlane } from './textures.js';
import { CLEAN_ZONE, interceptPoint, ballComingTo, inCleanZone } from '../logic/aim.js';

/** Dots drawn between the player and the cursor. */
const TRAIL_DOTS = 6;
/** Height-charge bar size (world units). */
const BAR_W = 1.0, BAR_H = 0.14;

function reticleTex(color) {
  return makeTex(16, 16, (g) => {
    g.clearRect(0, 0, 16, 16);
    g.strokeStyle = color; g.lineWidth = 2;
    g.beginPath(); g.arc(8, 8, 5.5, 0, Math.PI * 2); g.stroke();
    g.fillStyle = color;
    g.fillRect(7, 0, 2, 4); g.fillRect(7, 12, 2, 4); g.fillRect(0, 7, 4, 2); g.fillRect(12, 7, 4, 2);
    g.fillStyle = '#ffffff'; g.fillRect(7, 7, 2, 2);
  });
}

function ringTex(stroke, fill) {
  return makeTex(64, 64, (g) => {
    g.clearRect(0, 0, 64, 64);
    g.beginPath(); g.arc(32, 32, 28, 0, Math.PI * 2);
    if (fill) { g.fillStyle = fill; g.fill(); }
    g.strokeStyle = stroke; g.lineWidth = 3; g.stroke();
    g.beginPath(); g.arc(32, 32, 4, 0, Math.PI * 2);
    g.fillStyle = stroke; g.fill();
  });
}

/**
 * Aim cursor + intercept radar: cyan/yellow return reticle while hooked,
 * a soft ring for the clean zone around the intercept, and a marker on
 * the spot the body is running to.
 * @param {THREE.Scene} scene
 */
export function createAimView(scene) {
  const texOwn = reticleTex('#5ee0ff');
  const texOpp = reticleTex('#ffe14d');
  const texDirty = reticleTex('#ff7a5c');
  const dotTex = makeTex(2, 2, (g) => { g.fillStyle = '#ffffff'; g.fillRect(0, 0, 2, 2); });
  const zoneTexClean = ringTex('#5ee0ff', 'rgba(94,224,255,0.12)');
  const zoneTexHot = ringTex('#7bff6e', 'rgba(123,255,110,0.18)');
  const zoneTexDirty = ringTex('#ff7a5c', 'rgba(255,122,92,0.14)');
  const interceptTex = ringTex('#ffffff', 'rgba(255,255,255,0.2)');

  const reticle = flatPlane(1.1, 1.1, texOwn);
  reticle.position.y = 0.07; reticle.visible = false; scene.add(reticle);
  const dots = [];
  for (let i = 0; i < TRAIL_DOTS; i++) {
    const d = flatPlane(0.12, 0.12, dotTex);
    d.position.y = 0.065; d.visible = false; d.material.opacity = 0.7; scene.add(d);
    dots.push(d);
  }

  const zone = flatPlane(1, 1, zoneTexClean);
  zone.position.y = 0.04; zone.visible = false; scene.add(zone);
  const intercept = flatPlane(0.55, 0.55, interceptTex);
  intercept.position.y = 0.05; intercept.visible = false; scene.add(intercept);

  // height charge bar beside the player: dark frame + fill growing left → right
  const solid = (c) => makeTex(2, 2, (g) => { g.fillStyle = c; g.fillRect(0, 0, 2, 2); });
  const fillTex = solid('#ffe14d'), fullTex = solid('#7bff6e');
  const barBg = flatPlane(BAR_W + 0.08, BAR_H + 0.08, solid('#101028'));
  const barFill = flatPlane(BAR_W, BAR_H, fillTex);
  barBg.position.y = 0.135; barFill.position.y = 0.14;
  barBg.visible = barFill.visible = false;
  scene.add(barBg); scene.add(barFill);

  return {
    /**
     * @param {object[]} players
     * @param {object} [ball]
     * @param {object} [court]
     * @param {object} [human] locked human player (for clean-zone preview)
     */
    sync(players, ball = null, court = null, human = null) {
      const p = players.find((q) => q.aim);
      reticle.visible = !!p;
      dots.forEach((d) => { d.visible = !!p; });
      barBg.visible = barFill.visible = !!p;

      // clean-zone / intercept radar (preview or while hooked)
      const preview = !p && human && ball && court && ballComingTo(human, ball, court);
      const mode = p?.aim?.mode || 'auto';
      let ix = 0, iz = 0, showZone = false, inside = false, dirty = false;
      if (p?.aim) {
        ix = p.aim.ix ?? p.x; iz = p.aim.iz ?? p.z;
        showZone = true;
        dirty = !p.aim.clean;
        inside = true;
      } else if (preview) {
        const ip = interceptPoint(ball, mode);
        ix = ip.x; iz = ip.z;
        showZone = true;
        inside = inCleanZone(human, ball, mode);
      }
      zone.visible = showZone;
      intercept.visible = showZone;
      if (showZone) {
        zone.material.map = dirty ? zoneTexDirty : (inside ? zoneTexHot : zoneTexClean);
        zone.material.needsUpdate = true;
        const zs = (CLEAN_ZONE * 2) / 1; // plane base size 1
        zone.scale.set(zs, zs, 1);
        zone.position.set(ix, 0.04, iz);
        intercept.position.set(ix, 0.05, iz);
        const pulse = 1 + Math.sin(performance.now() * 0.008) * 0.08;
        intercept.scale.set(0.55 * pulse, 0.55 * pulse, 1);
      }

      if (!p) return;
      const a = p.aim;
      reticle.material.map = !a.clean ? texDirty : (a.side === p.side ? texOwn : texOpp);
      reticle.material.needsUpdate = true;
      const pulse = a.charge >= 1 ? 0 : Math.sin(a.t * 10) * 0.08;
      const s = (1 + 0.45 * a.charge) * (1 + pulse);
      reticle.scale.set(s, s, 1);
      const bx = p.x - BAR_W / 2, bz = p.z - 1.25;
      barBg.position.set(p.x, 0.135, bz);
      const w = Math.max(0.001, a.charge);
      barFill.scale.set(w, 1, 1);
      barFill.position.set(bx + BAR_W * w / 2, 0.14, bz);
      barFill.material.map = a.charge >= 1 ? fullTex : fillTex;
      reticle.position.set(a.x, 0.07, a.z);
      dots.forEach((d, i) => {
        const k = (i + 1) / (TRAIL_DOTS + 1);
        d.position.set(p.x + (a.x - p.x) * k, 0.065, p.z + (a.z - p.z) * k);
      });
    },
  };
}
