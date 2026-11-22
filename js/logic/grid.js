import { COURT_W, COURT_L, HALF, GRID_CELL } from './constants.js';

// ============================================================
// GRID — meter cells over the 8×16 beach court (8×8 per half).
// Used for precise positioning / realistic movement targets.
// World units = meters. Pure logic: no Three.js.
// ============================================================

export { GRID_CELL };

/** Columns across the court width (X). */
export const GRID_COLS = Math.round(COURT_W / GRID_CELL);
/** Rows along the full court length (Z). */
export const GRID_ROWS = Math.round(COURT_L / GRID_CELL);
/** Rows on one team half. */
export const GRID_HALF_ROWS = Math.round(HALF / GRID_CELL);

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/**
 * Build the grid descriptor bound to a court center.
 * @param {{ centerX:number, centerZ:number, width?:number, length?:number, half?:number }} court
 */
export function createCourtGrid(court) {
  const cell = GRID_CELL;
  const cols = GRID_COLS;
  const rows = GRID_ROWS;
  const halfW = (court.width ?? COURT_W) / 2;
  const halfL = (court.length ?? COURT_L) / 2;
  const originX = court.centerX - halfW; // left sideline
  const originZ = court.centerZ - halfL; // SWE end line (−Z)

  return {
    cell,
    cols,
    rows,
    halfRows: GRID_HALF_ROWS,
    originX,
    originZ,
    centerX: court.centerX,
    centerZ: court.centerZ,

    /**
     * World → cell. col 0 = left sideline, row 0 = SWE end.
     * Clamped onto the playing court.
     * @returns {{ col:number, row:number, side:number, onCourt:boolean }}
     */
    worldToCell(x, z) {
      const lx = x - court.centerX;
      const lz = z - court.centerZ;
      const onCourt = Math.abs(lx) <= halfW + 1e-6 && Math.abs(lz) <= halfL + 1e-6;
      const col = clamp(Math.floor((lx + halfW) / cell), 0, cols - 1);
      const row = clamp(Math.floor((lz + halfL) / cell), 0, rows - 1);
      const side = lz >= 0 ? 1 : -1; // SIDE_USA / SIDE_SWE
      return { col, row, side, onCourt };
    },

    /**
     * Cell center in world coordinates.
     * @returns {{ x:number, z:number }}
     */
    cellToWorld(col, row) {
      const c = clamp(col | 0, 0, cols - 1);
      const r = clamp(row | 0, 0, rows - 1);
      return {
        x: originX + (c + 0.5) * cell,
        z: originZ + (r + 0.5) * cell,
      };
    },

    /** Snap a world point to its cell center (keeps free-zone points clamped). */
    snapWorld(x, z) {
      const { col, row } = this.worldToCell(x, z);
      return this.cellToWorld(col, row);
    },

    /**
     * Depth into a team's half in cells (0 = net cell, halfRows-1 = end line).
     * @param {number} side ±1
     */
    depthCell(row, side) {
      if (side > 0) return row - GRID_HALF_ROWS;           // USA: rows 8..15 → 0..7
      return (GRID_HALF_ROWS - 1) - row;                   // SWE: rows 7..0 → 0..7
    },

    /**
     * Half-local cell → world. col 0..cols-1 left→right;
     * depth 0 = near net, depth halfRows-1 = near end line.
     * @param {number} side ±1
     */
    halfCellToWorld(side, col, depth) {
      const c = clamp(col | 0, 0, cols - 1);
      const d = clamp(depth | 0, 0, GRID_HALF_ROWS - 1);
      const row = side > 0 ? GRID_HALF_ROWS + d : (GRID_HALF_ROWS - 1) - d;
      return this.cellToWorld(c, row);
    },
  };
}

/**
 * Refresh a player's `cell` / `cellKey` from their world position.
 * @param {object} p player with x,z
 * @param {ReturnType<typeof createCourtGrid>} grid
 */
export function syncPlayerCell(p, grid) {
  const c = grid.worldToCell(p.x, p.z);
  p.cell = c;
  p.cellKey = `${c.col},${c.row}`;
  return c;
}
