import { makeTex, flatPlane } from './textures.js';
import { ballComingTo } from '../logic/aim.js';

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

/** Anchor colours, one per grade (js/logic/anchor.js). */
const ANCHOR_COLORS = { green: '#7bff6e', orange: '#ffa53a', red: '#ff4d4d' };

/**
 * Anchor marker: a ring with four ticks pointing in, like a sight on the
 * ball's playable spot. `locked`: the grade is fixed (the ball is hooked),
 * drawn as a filled centre and a thicker ring.
 */
function anchorTex(color, locked) {
  return makeTex(32, 32, (g) => {
    g.clearRect(0, 0, 32, 32);
    g.strokeStyle = color; g.lineWidth = locked ? 4 : 2;
    g.beginPath(); g.arc(16, 16, 11, 0, Math.PI * 2); g.stroke();
    g.fillStyle = color;
    g.fillRect(15, 0, 2, 7); g.fillRect(15, 25, 2, 7); g.fillRect(0, 15, 7, 2); g.fillRect(25, 15, 7, 2);
    if (locked) { g.beginPath(); g.arc(16, 16, 4, 0, Math.PI * 2); g.fill(); }
    else { g.fillStyle = '#ffffff'; g.fillRect(15, 15, 2, 2); }
    g.fillStyle = color;                              // soft halo in the same hue
    g.globalAlpha = 0.16; g.beginPath(); g.arc(16, 16, 11, 0, Math.PI * 2); g.fill(); g.globalAlpha = 1;
  });
}

/** Thin radar ring, closing in on the anchor as the flight goes by. */
function radarTex(color) {
  return makeTex(64, 64, (g) => {
    g.clearRect(0, 0, 64, 64);
    g.strokeStyle = color; g.lineWidth = 2;
    g.setLineDash?.([6, 4]);
    g.beginPath(); g.arc(32, 32, 29, 0, Math.PI * 2); g.stroke();
  });
}

/** Radar ring size: this many times the anchor at the AI's touch, 1 at contact. */
const RADAR_START = 2.6;

/**
 * Aim cursor + ball anchor: the ANCHOR sits on the spot where the ball will
 * be playable, coloured by its grade (green comfortable, orange tight, red
 * at the limit) — live while the ball comes, locked once the player hooks
 * it — and the cyan/yellow return reticle the stick moves while hooked.
 * @param {THREE.Scene} scene
 */
export function createAimView(scene) {
  const texOwn = reticleTex('#5ee0ff');
  const texOpp = reticleTex('#ffe14d');
  const texDirty = reticleTex(ANCHOR_COLORS.red);
  const dotTex = makeTex(2, 2, (g) => { g.fillStyle = '#ffffff'; g.fillRect(0, 0, 2, 2); });
  const anchorTexs = {};
  for (const [grade, color] of Object.entries(ANCHOR_COLORS)) {
    anchorTexs[grade] = { live: anchorTex(color, false), locked: anchorTex(color, true), radar: radarTex(color) };
  }

  const reticle = flatPlane(1.1, 1.1, texOwn);
  reticle.position.y = 0.07; reticle.visible = false; scene.add(reticle);
  const dots = [];
  for (let i = 0; i < TRAIL_DOTS; i++) {
    const d = flatPlane(0.12, 0.12, dotTex);
    d.position.y = 0.065; d.visible = false; d.material.opacity = 0.7; scene.add(d);
    dots.push(d);
  }

  const anchor = flatPlane(1, 1, anchorTexs.green.live);
  anchor.position.y = 0.05; anchor.visible = false; scene.add(anchor);
  const radar = flatPlane(1, 1, anchorTexs.green.radar);
  radar.position.y = 0.048; radar.visible = false; scene.add(radar);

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
     * @param {object} [human] the human player (whose anchor is shown)
     */
    sync(players, ball = null, court = null, human = null) {
      const p = players.find((q) => q.aim);
      reticle.visible = !!p;
      dots.forEach((d) => { d.visible = !!p; });
      barBg.visible = barFill.visible = !!p;

      // the human's anchor on the incoming ball: live grade while it comes,
      // locked (filled) once hooked; it pulses faster as it turns red
      const an = human && ball && court && ballComingTo(human, ball, court) ? human.anchor : null;
      anchor.visible = radar.visible = !!an;
      if (an) {
        const hooked = !!human.aim;
        const grade = hooked ? (human.aim.grade ?? an.grade) : an.grade;
        anchor.material.map = anchorTexs[grade][hooked ? 'locked' : 'live'];
        anchor.material.needsUpdate = true;
        const ax = hooked ? (human.aim.ix ?? an.x) : an.x, az = hooked ? (human.aim.iz ?? an.z) : an.z;
        anchor.position.set(ax, 0.05, az);
        const rate = grade === 'red' ? 0.02 : grade === 'orange' ? 0.012 : 0.006;
        const s = 1.05 * (1 + Math.sin(performance.now() * rate) * (hooked ? 0.04 : 0.1));
        anchor.scale.set(s, s, 1);
        // radar: wide at the AI's touch, closing on the anchor as the ball
        // flies; it stops where it was when the player hooked the ball
        if (!hooked) radar.userData.phase = an.phase ?? 0;
        const r = 1.05 * (RADAR_START - (RADAR_START - 1) * Math.min(1, radar.userData.phase ?? 0));
        radar.material.map = anchorTexs[grade].radar;
        radar.material.needsUpdate = true;
        radar.position.set(ax, 0.048, az);
        radar.scale.set(r, r, 1);
      }

      if (!p) return;
      const a = p.aim;
      reticle.material.map = a.grade === 'red' ? texDirty : (a.side === p.side ? texOwn : texOpp);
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
