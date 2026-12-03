// ============================================================
// GOLDEN DATA — court geometry, meter grid and venue as the JS version
// computes them. Checked by godot/tests/test_court.gd.
//
//   node --experimental-detect-module tools/golden/court.mjs > godot/tests/golden/court.json
// ============================================================

const root = new URL('../../js/logic/', import.meta.url);
const C = await import(new URL('constants.js', root));
const { inCourt, courtSideAtZ, isOnCourtSide, clampPlayerOnCourt } = await import(new URL('court.js', root));
const { syncPlayerCell } = await import(new URL('grid.js', root));
const { createVenue } = await import(new URL('venue.js', root));

const venue = createVenue();

// points across the court, its edges, the free zone and far outside (court-local)
const LOCAL_POINTS = [
  [0, 0], [0.01, 0.01], [-0.01, -0.01], [3.99, 7.99], [-4, -8], [4, 8], [4.1, 8.1], [4.2, 0],
  [-4.16, 3], [2.5, -3.7], [-1.5, 5.25], [0.5, 0.5], [3.5, -0.5], [-3.5, 7.5], [6, -9.5],
  [-12, 20], [1, -8.16], [0, 8.149], [2.999999, 1], [-2.0, 5.2],
];
const CELLS = [[0, 0], [7, 15], [3, 8], [4, 7], [-2, 3], [9, 20], [5, -1], [0, 15], [7, 0]];
const HALF_CELLS = [[1, 0, 0], [1, 7, 7], [1, 3, 4], [-1, 0, 0], [-1, 7, 7], [-1, 2, 5], [1, -1, 9], [-1, 9, -3]];

const courts = venue.courts.map((c) => {
  const g = c.grid;
  const pts = LOCAL_POINTS.map(([lx, lz]) => [c.centerX + lx, c.centerZ + lz]);
  return {
    id: c.id,
    type: c.type,
    centerX: c.centerX,
    centerZ: c.centerZ,
    footprintW: c.footprintW,
    footprintL: c.footprintL,
    playable: c.playable,
    hasOfficials: c.hasOfficials,
    homes: c.getPlayerHomesWorld(),
    points: pts.map(([x, z]) => ({
      x, z,
      contains: c.containsWorld(x, z),
      inCourt: inCourt(x, z, c),
      sideAtZ: courtSideAtZ(z, c),
      onUsaSide: isOnCourtSide(z, C.SIDE_USA, c),
      toLocal: c.toLocal(x, z),
      cell: g.worldToCell(x, z),
      snap: g.snapWorld(x, z),
    })),
    toWorld: LOCAL_POINTS.slice(0, 6).map(([lx, lz]) => ({ lx, lz, w: c.toWorld(lx, lz) })),
    grid: {
      originX: g.originX,
      originZ: g.originZ,
      cells: CELLS.map(([col, row]) => ({ col, row, w: g.cellToWorld(col, row) })),
      depth: [0, 3, 7, 8, 12, 15].flatMap((row) => [1, -1].map((side) => ({ row, side, d: g.depthCell(row, side) }))),
      halfCells: HALF_CELLS.map(([side, col, depth]) => ({ side, col, depth, w: g.halfCellToWorld(side, col, depth) })),
    },
    clamp: [[0, 0.1, 1], [9, 12, 1], [-9, -0.2, 1], [1, -3, 1], [0, 0.1, -1], [-7, -12, -1], [2, 3, -1], [0.5, -5, -1]]
      .map(([lx, lz, side]) => {
        const p = { x: c.centerX + lx, z: c.centerZ + lz, side };
        clampPlayerOnCourt(p, c);
        return { lx, lz, side, x: p.x, z: p.z };
      }),
  };
});

// sync a player's cell
const synced = [[0.3, 0.4], [-3.2, 6.9], [5, -10]].map(([x, z]) => {
  const p = { x, z };
  syncPlayerCell(p, venue.main.grid);
  return { x, z, cell: p.cell, cellKey: p.cellKey };
});

// venue helpers on each active court
const playerX = 1.3;
const active = ['main', 'side-left', 'side-right'].map((id) => {
  const ok = venue.setActive(id);
  return {
    id, ok,
    wx: [0, 2.5, -3.9].map((lx) => venue.wx(lx)),
    wz: [[1, 0], [1, 6.5], [-1, 3.2], [-1, 8.5]].map(([side, off]) => venue.wz(side, off)),
    lz: [0, 4.2, -7.7].map((z) => venue.lz(venue.active.centerZ + z)),
    txFrom: [[0.5, -5, 5], [9, -5, 5], [-9, -3, 3]].map(([dx, lo, hi]) =>
      venue.txFrom({ x: venue.active.centerX + playerX }, dx, lo, hi)),
  };
});
const badId = venue.setActive('nope');

console.log(JSON.stringify({
  constants: {
    sideScenePad: C.SIDE_SCENE_PAD,
    protectionNet: C.protectionNetHalfExtents(),
    gridCols: venue.main.grid.cols, gridRows: venue.main.grid.rows, gridHalfRows: venue.main.grid.halfRows,
  },
  inCourtDefault: LOCAL_POINTS.map(([x, z]) => ({ x, z, in: inCourt(x, z) })),
  courts, synced, active, badId,
}, null, 1));
