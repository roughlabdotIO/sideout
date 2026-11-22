import { APPROACH, POSE_T, faceAngle } from './players.js';
import { clampCellToHalf, seekCellVelocity, CELL_ARRIVE } from './cellMove.js';

// ============================================================
// CELL APPROACH — attack run-up anchored to court meter cells.
// 1) Hook the cell under the player
// 2) Run cell→cell toward a takeoff cell (toward the net)
// 3) Jump: release move stick, hook attack-aim target instead
// ============================================================

/** Cells covered toward the net during a standard run-up. */
export const APPROACH_CELLS = 2;
/** How fast the attack aim cursor moves (world units / s). */
export const ATK_AIM_SPEED = 10;
/**
 * Jump height scale for the attack take-off.
 * high (C+V): taller jump → longer hang → more aim time.
 */
export const JUMP_SCALE = { normal: 1, high: 1.38 };

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/**
 * First court cell under the player (hook), then takeoff cell toward the net.
 * Stick biases the takeoff column left/right.
 */
export function planApproachCells(p, grid, mx = 0, mz = 0, box = 'half') {
  let hook = grid.worldToCell(p.x, p.z);
  if (box === 'half') hook = clampCellToHalf(hook.col, hook.row, p.side, grid);

  // toward net only (diagonal via column bias OK; never back / pure side)
  const towardNet = p.side > 0 ? -1 : 1;
  let steps = APPROACH_CELLS;
  const along = -mz * p.side; // >0 toward net
  // forward stick lengthens; back stick is ignored (still go forward, short path)
  if (along > 0.55) steps = 3;
  else if (along < -0.35) steps = Math.max(1, APPROACH_CELLS - 1);

  let col = hook.col;
  // lateral only as diagonal bias while moving forward — not a side-step approach
  if (Math.abs(mx) > 0.35 && along > -0.2) {
    col = clamp(col + Math.sign(mx), 0, grid.cols - 1);
  }

  let row = hook.row + towardNet * steps;
  if (p.side > 0) row = Math.max(grid.halfRows, row);          // stay on USA half
  else row = Math.min(grid.halfRows - 1, row);                 // stay on SWE half
  row = clamp(row, 0, grid.rows - 1);

  // if takeoff == hook (already at net), takeoff stays hook (plant jump)
  const takeoff = box === 'half'
    ? clampCellToHalf(col, row, p.side, grid)
    : { col, row };

  return { hook, takeoff };
}

/**
 * Start a cell-anchored approach. Snaps intent to hook cell; body seeks it then takeoff.
 * @param {boolean} [highJump] C held with V → taller jump / more air time to aim
 * @returns {boolean}
 */
export function startCellApproach(p, grid, mx = 0, mz = 0, box = 'half', highJump = false) {
  if (p.air || p.approach || p.atkRun) return false;
  const plan = planApproachCells(p, grid, mx, mz, box);
  p.aim = null;
  p.labTouch = null;
  p.cellTarget = null;
  p.swingQueued = true;
  p.attackAim = null;
  // kill run-in slide; tiny forward bleed only
  const spd = Math.hypot(p.vx, p.vz);
  if (spd > 0.2) {
    const s = Math.min(0.7, spd * 0.15);
    p.vx = (p.vx / spd) * s;
    p.vz = (p.vz / spd) * s;
  } else {
    p.vx = 0; p.vz = 0;
  }
  p.atkRun = {
    phase: 'hook',          // hook → run → plant → (jump clears atkRun, air uses attackAim)
    hook: plan.hook,
    takeoff: plan.takeoff,
    t: 0,
    jumpScale: highJump ? JUMP_SCALE.high : JUMP_SCALE.normal,
    highJump: !!highJump,
  };
  // first seek: center of the hooked cell
  p.cellTarget = { ...plan.hook };
  return true;
}

/**
 * Default attack aim point in the opponent half (deep-ish center).
 */
export function defaultAttackAim(p, court) {
  return {
    x: court.centerX,
    z: court.localSideZ(-p.side, court.half * 0.55),
    side: -p.side,
  };
}

/**
 * Clamp attack aim inside the opponent half.
 */
export function clampAttackAim(aim, court) {
  const halfW = court.width / 2 - 0.35;
  aim.x = clamp(aim.x, court.centerX - halfW, court.centerX + halfW);
  const depth = clamp((aim.z - court.centerZ) * aim.side, 0.8, court.half - 0.35);
  aim.z = court.localSideZ(aim.side, depth);
}

/**
 * One frame of cell approach on the sand.
 * @returns {'hooked'|'step'|'jump'|null}
 */
export function stepCellApproach(p, grid, court, dt, movePlayer) {
  const run = p.atkRun;
  if (!run || p.air) return null;
  run.t += dt;

  const want = run.phase === 'hook' ? run.hook
    : (run.phase === 'run' || run.phase === 'plant') ? run.takeoff
    : run.takeoff;

  const world = grid.cellToWorld(want.col, want.row);
  const seek = seekCellVelocity(p, world, APPROACH.speed * (run.phase === 'plant' ? 0.55 : 1));
  p.gait = seek.gait === 'idle' ? 'run' : seek.gait;

  if (seek.arrived || Math.hypot(world.x - p.x, world.z - p.z) <= CELL_ARRIVE * 1.4) {
    p.x = world.x; p.z = world.z; p.vx = 0; p.vz = 0;
    movePlayer(p, 0, 0, dt, court);

    if (run.phase === 'hook') {
      // locked onto the first cell — develop toward takeoff
      const same = run.hook.col === run.takeoff.col && run.hook.row === run.takeoff.row;
      run.phase = same ? 'plant' : 'run';
      run.plantT = 0.16;
      p.cellTarget = { ...run.takeoff };
      return 'hooked';
    }
    if (run.phase === 'run') {
      run.phase = 'plant';
      run.plantT = 0.16;
      p.cellTarget = { ...run.takeoff };
      return 'step';
    }
  } else if (run.phase !== 'plant') {
    movePlayer(p, seek.vx, seek.vz, dt, court);
    p.faceA = faceAngle(p, world.x, world.z);
    p.turnX = world.x; p.turnZ = world.z;
  }

  // plant: load on the takeoff cell, then jump (stick already irrelevant)
  if (run.phase === 'plant') {
    p.gait = 'idle';
    p.x = world.x; p.z = world.z; p.vx = 0; p.vz = 0;
    movePlayer(p, 0, 0, dt, court);
    run.plantT = (run.plantT ?? 0.16) - dt;
    if (run.plantT <= 0) return takeOffFromCell(p, court, run);
  }
  return null;
}

function takeOffFromCell(p, court, run) {
  const scale = run.jumpScale ?? JUMP_SCALE.normal;
  p.atkRun = null;
  p.cellTarget = null;
  p.approach = null;
  p.air = true;
  p.jumpV = APPROACH.jumpV * scale; // V+C → higher apex, longer aim window
  // freeze footprint: in air the stick aims the shot, it must not slide the body
  p.vx = 0;
  p.vz = 0;
  p.airLockX = p.x;
  p.airLockZ = p.z;
  p.attackAim = defaultAttackAim(p, court);
  p.faceA = faceAngle(p, p.attackAim.x, p.attackAim.z);
  p.turnX = p.attackAim.x; p.turnZ = p.attackAim.z;
  return 'jump';
}

/**
 * Airborne attack: stick moves ONLY the attack aim.
 * Body XZ is locked at take-off — arrows must not translate the player.
 */
export function stepAttackAim(p, court, mx, mz, dt, movePlayer) {
  if (!p.air || !p.attackAim) {
    if (p.air) {
      p.vx = 0; p.vz = 0;
      movePlayer(p, 0, 0, dt, court);
    }
    return;
  }
  p.attackAim.x += mx * ATK_AIM_SPEED * dt;
  p.attackAim.z += mz * ATK_AIM_SPEED * dt;
  clampAttackAim(p.attackAim, court);
  p.faceA = faceAngle(p, p.attackAim.x, p.attackAim.z);
  p.turnX = p.attackAim.x; p.turnZ = p.attackAim.z;
  // hard lock: no residual carry, no stick influence on body
  p.vx = 0;
  p.vz = 0;
  if (p.airLockX != null) { p.x = p.airLockX; p.z = p.airLockZ; }
  // jump height is stepped elsewhere (stepJumps); do not call movePlayer here
}

/**
 * Fire the simulated spike toward the attack aim (lab / no-ball).
 * @returns {boolean}
 */
export function tryAttackSwing(p) {
  if (!p.air || !p.swingQueued || p.poseT > 0) return false;
  // near apex / starting to drop
  if (p.jumpV > 1.5) return false;
  p.swingQueued = false;
  if (p.attackAim) {
    p.turnX = p.attackAim.x;
    p.turnZ = p.attackAim.z;
    p.faceA = faceAngle(p, p.attackAim.x, p.attackAim.z);
  }
  p.poseKind = 'spikeHit';
  p.poseT = POSE_T.spikeHit;
  return true;
}

/** Clear attack aim / air lock when back on sand. */
export function clearAttackAimOnLand(p) {
  if (!p.air) {
    p.attackAim = null;
    p.airLockX = null;
    p.airLockZ = null;
  }
}
