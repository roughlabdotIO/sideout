import { COURT_W, COURT_L } from './constants.js';

// ============================================================
// SAND WEAR — how churned the court surface is.
// Starts flat; player traffic stamps disturbance that accumulates
// over the match. Pure data: js/view/sandWearView.js draws it.
// ============================================================

/** Extra sand around the lines that can still get worn (run-off). */
const WEAR_PAD = 1.6;
/** Wear map resolution (pixels across court width / length). */
export const WEAR_COLS = 64;
export const WEAR_ROWS = 128;
/** Max wear stored per cell (0..1). */
export const WEAR_MAX = 1;

/**
 * @param {{ centerX:number, centerZ:number, width?:number, length?:number }} court
 */
export function createSandWear(court) {
  const cols = WEAR_COLS;
  const rows = WEAR_ROWS;
  const halfW = (court.width ?? COURT_W) / 2 + WEAR_PAD;
  const halfL = (court.length ?? COURT_L) / 2 + WEAR_PAD;
  const originX = court.centerX - halfW;
  const originZ = court.centerZ - halfL;
  const worldW = halfW * 2;
  const worldL = halfL * 2;
  const data = new Float32Array(cols * rows);
  let dirty = true;
  let total = 0;

  function idx(c, r) {
    return r * cols + c;
  }

  function worldToCell(x, z) {
    const u = (x - originX) / worldW;
    const v = (z - originZ) / worldL;
    if (u < 0 || u >= 1 || v < 0 || v >= 1) return null;
    return {
      c: Math.min(cols - 1, (u * cols) | 0),
      r: Math.min(rows - 1, (v * rows) | 0),
    };
  }

  /**
   * Soft stamp at world position.
   * @param {number} amount 0..1 contribution
   * @param {number} [radius] meters
   * @param {number} [dirX] optional streak direction
   * @param {number} [dirZ]
   */
  function stamp(x, z, amount, radius = 0.45, dirX = 0, dirZ = 0) {
    if (amount <= 0) return;
    const cell = worldToCell(x, z);
    if (!cell) return;
    const radC = Math.max(1, Math.ceil((radius / worldW) * cols));
    const radR = Math.max(1, Math.ceil((radius / worldL) * rows));
    const hasDir = Math.hypot(dirX, dirZ) > 0.15;
    const nd = hasDir ? Math.hypot(dirX, dirZ) : 1;
    const nx = hasDir ? dirX / nd : 0;
    const nz = hasDir ? dirZ / nd : 0;

    for (let dr = -radR; dr <= radR; dr++) {
      for (let dc = -radC; dc <= radC; dc++) {
        const c = cell.c + dc;
        const r = cell.r + dr;
        if (c < 0 || c >= cols || r < 0 || r >= rows) continue;
        const dx = dc / radC;
        const dz = dr / radR;
        let w = 1 - Math.hypot(dx, dz);
        if (w <= 0) continue;
        // stretch a little along movement for scuff marks
        if (hasDir) {
          const along = dx * nx + dz * nz;
          w *= 0.55 + 0.45 * Math.max(0, along + 0.35);
        }
        const i = idx(c, r);
        const before = data[i];
        const add = amount * w * w;
        data[i] = Math.min(WEAR_MAX, before + add);
        total += data[i] - before;
        dirty = true;
      }
    }
  }

  /**
   * Continuous wear from a moving player (call every frame).
   * Idle ≈ nothing; run/shuffle leave a trail; plant/land heavier.
   */
  function stampPlayer(p, dt) {
    const spd = Math.hypot(p.vx, p.vz);
    if (p.diveT > 0) {
      stamp(p.x, p.z, 0.55 * Math.min(1, dt * 8), 0.85, p.diveDx, p.diveDz);
      return;
    }
    if (p.downT > 0) {
      stamp(p.x, p.z, 0.08 * dt, 0.7);
      return;
    }
    if (p.approach || p.atkRun) {
      stamp(p.x, p.z, 0.22 * Math.min(1, dt * 10), 0.55, p.vx, p.vz);
      return;
    }
    if (spd < 0.6) return;
    // trail strength scales with speed; shuffle digs a bit more than a light jog
    const gaitMul = p.gait === 'shuffle' || p.gait === 'sideRun' ? 1.25
      : p.gait === 'backpedal' ? 1.1
      : 1;
    const amt = (0.04 + spd * 0.035) * gaitMul * Math.min(1, dt * 12);
    stamp(p.x, p.z, amt, 0.38 + Math.min(0.25, spd * 0.04), p.vx, p.vz);
  }

  /** Heavier scuff for a discrete event (land, plant, dive end). */
  function stampEvent(x, z, kind = 'land') {
    if (kind === 'land') stamp(x, z, 0.42, 0.7);
    else if (kind === 'plant') stamp(x, z, 0.28, 0.55);
    else if (kind === 'dive') stamp(x, z, 0.65, 1.0);
    else stamp(x, z, 0.25, 0.5);
  }

  function reset() {
    data.fill(0);
    total = 0;
    dirty = true;
  }

  return {
    cols,
    rows,
    originX,
    originZ,
    worldW,
    worldL,
    centerX: court.centerX,
    centerZ: court.centerZ,
    data,
    stamp,
    stampPlayer,
    stampEvent,
    reset,
    /** Average wear 0..1 across the map (for HUD / tuning). */
    average() {
      return total / (cols * rows * WEAR_MAX);
    },
    consumeDirty() {
      if (!dirty) return false;
      dirty = false;
      return true;
    },
    markDirty() { dirty = true; },
  };
}
