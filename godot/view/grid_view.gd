class_name GridView
extends Node3D
## Debug overlay of the meter grid (logic/grid.gd) on the active court:
## 1 m cells, the net line, and optional highlights of the current cell,
## a target cell and a movement box. Port of js/view/gridView.js.
## Hidden by default; toggle() shows it.

@export var line_color := Color(1, 1, 1, 0.3)
@export var net_color := Color(1, 0.88, 0.3)
@export var current_color := Color(0.37, 0.88, 1, 0.45)
@export var target_color := Color(0.48, 1, 0.43, 0.4)
@export var box_color := Color(1, 0.88, 0.3, 0.12)

var _grid: CourtGrid
var _key := ""
var _lines: Node3D
var _cur: MeshInstance3D
var _tgt: MeshInstance3D
var _box: MeshInstance3D


func _ready() -> void:
	visible = false
	_lines = Node3D.new()
	add_child(_lines)
	_cur = _plane(current_color, 0.042)
	_tgt = _plane(target_color, 0.043)
	_box = _plane(box_color, 0.032)


## Show it if hidden, hide it if shown. Returns the new state.
func toggle() -> bool:
	visible = not visible
	return visible


## Draw the grid of this court (rebuilt only when the court changes).
func show_on(court: Court) -> void:
	var g := court.grid
	var key := "%s,%s,%s,%d,%d" % [g.center_x, g.center_z, g.cell, g.cols, g.rows]
	if key == _key:
		return
	_key = key
	_grid = g
	for ch in _lines.get_children():
		ch.queue_free()
	var w := g.cols * g.cell
	var l := g.rows * g.cell
	for i in g.cols + 1:
		_line(Vector3(g.origin_x + i * g.cell, 0.035, g.center_z), Vector3(0.03, 0.002, l), line_color)
	for j in g.rows + 1:
		_line(Vector3(g.center_x, 0.035, g.origin_z + j * g.cell), Vector3(w, 0.002, 0.03), line_color)
	_line(Vector3(g.center_x, 0.038, g.center_z), Vector3(w, 0.002, 0.06), net_color)
	highlight({}, {}, {})


## Highlight the current and target cells ({col, row}, empty = none) and a
## movement box ({mode: "half" | "full", side}, empty = none).
func highlight(cur: Dictionary, tgt := {}, box := {}) -> void:
	_place(_cur, cur)
	_place(_tgt, tgt)
	if not _grid or box.is_empty():
		_box.visible = false
		return
	var w := _grid.cols * _grid.cell
	if box.get("mode") == "half" and box.get("side", 0) != 0:
		var h := _grid.half_rows * _grid.cell
		_box.scale = Vector3(w, 1, h)
		_box.position = Vector3(_grid.center_x, 0.032, _grid.center_z + box["side"] * h / 2.0)
		_box.visible = true
	elif box.get("mode") == "full":
		_box.scale = Vector3(w, 1, _grid.rows * _grid.cell)
		_box.position = Vector3(_grid.center_x, 0.032, _grid.center_z)
		_box.visible = true
	else:
		_box.visible = false


func _place(mark: MeshInstance3D, cell: Dictionary) -> void:
	if not _grid or not cell.has("col") or not cell.has("row"):
		mark.visible = false
		return
	var w := _grid.cell_to_world(cell["col"], cell["row"])
	mark.position = Vector3(w["x"], mark.position.y, w["z"])
	mark.scale = Vector3(_grid.cell * 0.95, 1, _grid.cell * 0.95)
	mark.visible = true


func _line(pos: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.position = pos
	_lines.add_child(mi)


## A 1×1 flat square at height y, scaled to size when placed.
func _plane(color: Color, y: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = _material(color)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position.y = y
	mi.visible = false
	add_child(mi)
	return mi


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat
