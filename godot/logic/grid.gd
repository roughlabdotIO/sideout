class_name CourtGrid
extends RefCounted
## GRID — meter cells over the 8×16 beach court (8×8 per half).
## Port of js/logic/grid.js. Used for precise positioning and realistic
## movement targets. col 0 = left sideline (−X), row 0 = SWE end line (−Z).
## The grid follows its court's center (Court keeps it in step), so it holds
## no reference back to the court.

## Columns across the court width (X).
const COLS := 8   # roundi(COURT_W / GRID_CELL)
## Rows along the full court length (Z).
const ROWS := 16  # roundi(COURT_L / GRID_CELL)
## Rows on one team half.
const HALF_ROWS := 8  # roundi(HALF / GRID_CELL)

var cell := Consts.GRID_CELL
var cols := COLS
var rows := ROWS
var half_rows := HALF_ROWS
var center_x: float
var center_z: float
var half_w: float
var half_l: float

## Left sideline (world X).
var origin_x: float:
	get:
		return center_x - half_w
## SWE end line (world Z).
var origin_z: float:
	get:
		return center_z - half_l


func _init(p_center_x: float, p_center_z: float, width := Consts.COURT_W, length := Consts.COURT_L) -> void:
	center_x = p_center_x
	center_z = p_center_z
	half_w = width / 2.0
	half_l = length / 2.0


## World → cell, clamped onto the playing court: {col, row, side, on_court}.
func world_to_cell(x: float, z: float) -> Dictionary:
	var lx := x - center_x
	var lz := z - center_z
	var on_court := absf(lx) <= half_w + 1e-6 and absf(lz) <= half_l + 1e-6
	var col := clampi(floori((lx + half_w) / cell), 0, cols - 1)
	var row := clampi(floori((lz + half_l) / cell), 0, rows - 1)
	var side := Consts.SIDE_USA if lz >= 0.0 else Consts.SIDE_SWE
	return {"col": col, "row": row, "side": side, "on_court": on_court}


## Cell center in world coordinates: {x, z}. Out-of-range cells are clamped.
func cell_to_world(col: int, row: int) -> Dictionary:
	var c := clampi(col, 0, cols - 1)
	var r := clampi(row, 0, rows - 1)
	return {"x": origin_x + (c + 0.5) * cell, "z": origin_z + (r + 0.5) * cell}


## Snap a world point to its cell center (free-zone points are clamped).
func snap_world(x: float, z: float) -> Dictionary:
	var c := world_to_cell(x, z)
	return cell_to_world(c["col"], c["row"])


## Depth into a team's half in cells (0 = net cell, half_rows-1 = end line).
func depth_cell(row: int, side: int) -> int:
	if side > 0:
		return row - HALF_ROWS                 # USA: rows 8..15 → 0..7
	return (HALF_ROWS - 1) - row               # SWE: rows 7..0 → 0..7


## Half-local cell → world: col 0..cols-1 left→right; depth 0 = near the net,
## half_rows-1 = near the end line.
func half_cell_to_world(side: int, col: int, depth: int) -> Dictionary:
	var c := clampi(col, 0, cols - 1)
	var d := clampi(depth, 0, HALF_ROWS - 1)
	var row := HALF_ROWS + d if side > 0 else (HALF_ROWS - 1) - d
	return cell_to_world(c, row)


## Refresh a player's `cell` / `cell_key` from their world position.
## `p` is any object with x, z, cell and cell_key.
static func sync_player_cell(p: Object, grid: CourtGrid) -> Dictionary:
	var c := grid.world_to_cell(p.x, p.z)
	p.cell = c
	p.cell_key = "%d,%d" % [c["col"], c["row"]]
	return c
