import { makeTex, flatPlane } from './textures.js';
import { GRID_COLS, GRID_ROWS } from '../logic/grid.js';

/**
 * Debug overlay: 1 m cells on the active court (8×8 per half).
 * Can highlight current / target cells for movement tests.
 * @param {THREE.Scene} scene
 */
export function createGridView(scene) {
  const group = new THREE.Group();
  group.visible = false;
  scene.add(group);

  const lineTex = makeTex(4, 4, (g) => {
    g.clearRect(0, 0, 4, 4);
    g.fillStyle = 'rgba(255,255,255,0.55)';
    g.fillRect(0, 0, 4, 1);
    g.fillRect(0, 0, 1, 4);
  });
  lineTex.wrapS = lineTex.wrapT = THREE.RepeatWrapping;

  const netTex = makeTex(2, 2, (g) => {
    g.fillStyle = '#ffe14d'; g.fillRect(0, 0, 2, 2);
  });
  const curTex = makeTex(2, 2, (g) => {
    g.fillStyle = 'rgba(94,224,255,0.45)'; g.fillRect(0, 0, 2, 2);
  });
  const tgtTex = makeTex(2, 2, (g) => {
    g.fillStyle = 'rgba(123,255,110,0.4)'; g.fillRect(0, 0, 2, 2);
  });
  const boxTex = makeTex(2, 2, (g) => {
    g.fillStyle = 'rgba(255,225,77,0.12)'; g.fillRect(0, 0, 2, 2);
  });

  let lastKey = '';
  let gridRef = null;
  const curMark = flatPlane(0.95, 0.95, curTex);
  curMark.position.y = 0.042; curMark.visible = false; scene.add(curMark);
  const tgtMark = flatPlane(0.95, 0.95, tgtTex);
  tgtMark.position.y = 0.043; tgtMark.visible = false; scene.add(tgtMark);
  const boxMark = flatPlane(1, 1, boxTex);
  boxMark.position.y = 0.032; boxMark.visible = false; scene.add(boxMark);

  function clearGroup() {
    while (group.children.length) {
      const ch = group.children[0];
      group.remove(ch);
      ch.geometry?.dispose?.();
      ch.material?.map?.dispose?.();
      ch.material?.dispose?.();
    }
  }

  function rebuild(grid) {
    const key = `${grid.centerX},${grid.centerZ},${grid.cell},${grid.cols},${grid.rows}`;
    if (key === lastKey && group.children.length) return;
    lastKey = key;
    gridRef = grid;
    clearGroup();

    const tex = lineTex.clone();
    tex.needsUpdate = true;
    tex.repeat.set(GRID_COLS, GRID_ROWS);
    const mesh = flatPlane(grid.cols * grid.cell, grid.rows * grid.cell, tex);
    mesh.position.set(grid.centerX, 0.035, grid.centerZ);
    mesh.material.opacity = 0.55;
    group.add(mesh);

    const netLine = flatPlane(grid.cols * grid.cell, 0.06, netTex);
    netLine.position.set(grid.centerX, 0.038, grid.centerZ);
    group.add(netLine);
  }

  function placeMark(mark, col, row, visible) {
    if (!gridRef || col == null || row == null) { mark.visible = false; return; }
    const w = gridRef.cellToWorld(col, row);
    mark.position.set(w.x, mark.position.y, w.z);
    mark.scale.set(gridRef.cell * 0.95, gridRef.cell * 0.95, 1);
    mark.visible = !!visible && group.visible;
  }

  return {
    get visible() { return group.visible; },
    setVisible(v) {
      group.visible = !!v;
      if (!v) { curMark.visible = false; tgtMark.visible = false; boxMark.visible = false; }
    },
    toggle() {
      group.visible = !group.visible;
      if (!group.visible) { curMark.visible = false; tgtMark.visible = false; boxMark.visible = false; }
      return group.visible;
    },
    /** Sync grid lines to the active court. */
    sync(court) {
      if (!court?.grid) return;
      rebuild(court.grid);
    },
    /**
     * Highlight current / target cells and optional movement box (half or full).
     * @param {{ col:number, row:number }|null} cur
     * @param {{ col:number, row:number }|null} tgt
     * @param {{ side?:number, mode?:'half'|'full' }|null} box
     */
    highlight(cur, tgt = null, box = null) {
      if (!group.visible || !gridRef) {
        curMark.visible = tgtMark.visible = boxMark.visible = false;
        return;
      }
      placeMark(curMark, cur?.col, cur?.row, !!cur);
      placeMark(tgtMark, tgt?.col, tgt?.row, !!tgt);

      if (box?.mode === 'half' && box.side) {
        const halfH = gridRef.halfRows * gridRef.cell;
        const fullW = gridRef.cols * gridRef.cell;
        boxMark.scale.set(fullW, halfH, 1);
        const z = gridRef.centerZ + box.side * (halfH / 2);
        boxMark.position.set(gridRef.centerX, 0.032, z);
        boxMark.visible = true;
      } else if (box?.mode === 'full') {
        boxMark.scale.set(gridRef.cols * gridRef.cell, gridRef.rows * gridRef.cell, 1);
        boxMark.position.set(gridRef.centerX, 0.032, gridRef.centerZ);
        boxMark.visible = true;
      } else {
        boxMark.visible = false;
      }
    },
  };
}
