import { PLAYER_SPEED } from './players.js';

// ============================================================
// CELL MOVE — seek / step between meter cells (neutral sandbox
// and later AI positioning). Pure logic.
// ============================================================

/** Arrive when this close to the cell center (m). */
export const CELL_ARRIVE = 0.12;
/** Stick must exceed this to commit a cell step. */
export const CELL_STICK = 0.45;

/**
 * Pick the neighbor cell from stick on the court plane.
 * mx/mz are world-ish stick (−1..1); commits to one cardinal step.
 * @returns {{ col:number, row:number } | null}
 */
export function neighborFromStick(col, row, mx, mz, grid) {
  if (Math.hypot(mx, mz) < CELL_STICK) return null;
  let dCol = 0, dRow = 0;
  if (Math.abs(mx) >= Math.abs(mz)) dCol = Math.sign(mx);
  else dRow = Math.sign(mz);
  const ncol = Math.max(0, Math.min(grid.cols - 1, col + dCol));
  const nrow = Math.max(0, Math.min(grid.rows - 1, row + dRow));
  if (ncol === col && nrow === row) return null;
  return { col: ncol, row: nrow };
}

/**
 * Restrict a cell to one team half (neutral box = that half).
 * @param {number} side ±1
 */
export function clampCellToHalf(col, row, side, grid) {
  const c = Math.max(0, Math.min(grid.cols - 1, col));
  let r = row;
  if (side > 0) r = Math.max(grid.halfRows, Math.min(grid.rows - 1, row));
  else r = Math.max(0, Math.min(grid.halfRows - 1, row));
  return { col: c, row: r };
}

/**
 * Velocity that seeks the target cell center. Stops when arrived.
 * @returns {{ vx:number, vz:number, arrived:boolean, gait:string }}
 */
export function seekCellVelocity(p, target, speed = PLAYER_SPEED) {
  const dx = target.x - p.x;
  const dz = target.z - p.z;
  const d = Math.hypot(dx, dz);
  if (d <= CELL_ARRIVE) {
    return { vx: 0, vz: 0, arrived: true, gait: 'idle' };
  }
  // ease near the center so footwork plants cleanly
  const s = speed * Math.min(1, d / 0.85);
  let gait = 'run';
  if (d < 0.55) gait = 'shuffle';
  return { vx: (dx / d) * s, vz: (dz / d) * s, arrived: false, gait };
}

/**
 * One frame of cell-step movement:
 * - if idle and stick commits → set target neighbor (clamped to box);
 * - while seeking, stick does not retarget until arrived (clean steps).
 *
 * @param {object} p player; uses p.cellTarget {col,row}|null
 * @param {'full'|'half'} box full court or own half only
 */
export function stepCellMove(p, grid, mx, mz, dt, movePlayer, court, box = 'half') {
  if (!p.cell) syncNeeded(p, grid);
  const cur = p.cell;

  if (!p.cellTarget) {
    const n = neighborFromStick(cur.col, cur.row, mx, mz, grid);
    if (n) {
      const clamped = box === 'half'
        ? clampCellToHalf(n.col, n.row, p.side, grid)
        : { col: n.col, row: n.row };
      if (clamped.col !== cur.col || clamped.row !== cur.row) {
        p.cellTarget = clamped;
      }
    }
  }

  if (!p.cellTarget) {
    p.gait = 'idle';
    movePlayer(p, 0, 0, dt, court);
    return { moved: false, arrived: true };
  }

  const tgt = grid.cellToWorld(p.cellTarget.col, p.cellTarget.row);
  const seek = seekCellVelocity(p, tgt);
  p.gait = seek.gait;
  if (seek.arrived) {
    // plant on the cell center
    p.x = tgt.x; p.z = tgt.z; p.vx = 0; p.vz = 0;
    p.cellTarget = null;
    p.gait = 'idle';
    movePlayer(p, 0, 0, dt, court);
    return { moved: false, arrived: true };
  }
  movePlayer(p, seek.vx, seek.vz, dt, court);
  return { moved: true, arrived: false, target: p.cellTarget };
}

function syncNeeded(p, grid) {
  const c = grid.worldToCell(p.x, p.z);
  p.cell = c;
  p.cellKey = `${c.col},${c.row}`;
}
