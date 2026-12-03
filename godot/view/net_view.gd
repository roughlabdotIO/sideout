@tool
class_name NetView
extends Node3D
## Draws a NetCloth (logic/net_cloth.gd) in court-local coordinates: the
## netting as fine mesh lines, the white top and bottom tapes, the cables out
## to the poles and the two antennas riding on the tapes. Redrawn only when
## the cloth has stepped. Runs in the editor too, showing the net at rest.

## Mesh lines per simulated cell, along and up the net (the real mesh is
## about 10 cm; the simulation grid is coarser).
const SUB_X := 3
const SUB_Y := 2
const TOP_TAPE_H := 0.07
const BOTTOM_TAPE_H := 0.05
const ANTENNA_R := 0.012

@export var mesh_color := Color(0.08, 0.08, 0.1, 0.85)
@export var tape_color := Color(0.97, 0.97, 0.95)
@export var cable_color := Color(0.75, 0.75, 0.78)
@export var antenna_color := Color(0.9, 0.15, 0.15)

## The cloth to draw (set by the court view; without one it draws a net at rest).
var cloth: NetCloth:
	set(v):
		cloth = v
		_drawn_version = -1

var _drawn_version := -1
var _lines: ImmediateMesh
var _tapes: ImmediateMesh
var _antennas: Array[MeshInstance3D] = []
var _line_mat: StandardMaterial3D
var _tape_mat: StandardMaterial3D
var _cable_mat: StandardMaterial3D
## Node positions of the cloth, read once per redraw.
var _pts := PackedVector3Array()


func _ready() -> void:
	if not cloth:
		cloth = NetCloth.new()
	_line_mat = _material(mesh_color, true)
	_tape_mat = _material(tape_color, false)
	_cable_mat = _material(cable_color, true)
	_lines = ImmediateMesh.new()
	_tapes = ImmediateMesh.new()
	for m in [_lines, _tapes]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m == _lines else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi, false, INTERNAL_MODE_FRONT)
	for i in 2:
		var cyl := CylinderMesh.new()
		cyl.top_radius = ANTENNA_R
		cyl.bottom_radius = ANTENNA_R
		cyl.height = 1.0
		cyl.radial_segments = 8
		cyl.material = _material(antenna_color, false)
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		add_child(mi, false, INTERNAL_MODE_FRONT)
		_antennas.append(mi)


func _process(_delta: float) -> void:
	if cloth and cloth.version != _drawn_version:
		_redraw()


func _redraw() -> void:
	_drawn_version = cloth.version
	var cols := cloth.cols
	var rows := cloth.rows
	_pts.resize(cols * rows)
	for r in rows:
		for c in cols:
			var p := cloth.node(c, r)
			_pts[r * cols + c] = Vector3(p["x"], p["y"], p["z"])

	# netting: lines up and along the net, interpolated between the nodes
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_LINES, _line_mat)
	var nu := NetCloth.SEG_X * SUB_X
	var nv := NetCloth.SEG_Y * SUB_Y
	for i in nu + 1:
		var u := float(i) / SUB_X
		var last := _at(u, 0.0)
		for j in range(1, nv + 1):
			var p := _at(u, float(j) / SUB_Y)
			_lines.surface_add_vertex(last)
			_lines.surface_add_vertex(p)
			last = p
	for j in nv + 1:
		var v := float(j) / SUB_Y
		var last := _at(0.0, v)
		for i in range(1, nu + 1):
			var p := _at(float(i) / SUB_X, v)
			_lines.surface_add_vertex(last)
			_lines.surface_add_vertex(p)
			last = p
	_lines.surface_end()

	# cables: from each pole to the tape's end, top and bottom
	_lines.surface_begin(Mesh.PRIMITIVE_LINES, _cable_mat)
	for s in [-1, 1]:
		for top in [true, false]:
			var r := rows - 1 if top else 0
			var end := _pts[r * cols + (0 if s < 0 else cols - 1)]
			var pole := Vector3(s * cloth.pole_x, cloth.rest_y(r, s * cloth.pole_x), 0.0)
			_lines.surface_add_vertex(pole)
			_lines.surface_add_vertex(end)
	_lines.surface_end()

	# tapes: white ribbons hanging from the top row and along the bottom row
	_tapes.clear_surfaces()
	_tapes.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _tape_mat)
	for top in [true, false]:
		var r := rows - 1 if top else 0
		var h := TOP_TAPE_H if top else BOTTOM_TAPE_H
		for c in cols - 1:
			var a := _pts[r * cols + c]
			var b := _pts[r * cols + c + 1]
			var a2 := a - Vector3(0, h, 0)
			var b2 := b - Vector3(0, h, 0)
			for v in [a, b, b2, a, b2, a2]:
				_tapes.surface_add_vertex(v)
	_tapes.surface_end()

	# antennas: on the sidelines, from the bottom tape to above the top tape
	for k in 2:
		var x := (-1.0 if k == 0 else 1.0) * Consts.COURT_W / 2.0
		var b: Dictionary = cloth.band_point(x, false)
		var t: Dictionary = cloth.band_point(x, true)
		var bottom := Vector3(b["x"], b["y"], b["z"])
		var top := Vector3(t["x"], t["y"] + Consts.ANTENNA_ABOVE, t["z"])
		var dir := top - bottom
		var len := dir.length()
		var up := dir / len
		var side := up.cross(Vector3.FORWARD).normalized()
		var fwd := side.cross(up)
		_antennas[k].transform = Transform3D(Basis(side, up * len, fwd), (top + bottom) / 2.0)


## Interpolated point of the netting at grid position (u along, v up).
func _at(u: float, v: float) -> Vector3:
	var cols := cloth.cols
	var c0 := mini(int(u), NetCloth.SEG_X - 1)
	var r0 := mini(int(v), NetCloth.SEG_Y - 1)
	var fu := u - c0
	var fv := v - r0
	var a := _pts[r0 * cols + c0]
	var b := _pts[r0 * cols + c0 + 1]
	var c := _pts[(r0 + 1) * cols + c0]
	var d := _pts[(r0 + 1) * cols + c0 + 1]
	return a.lerp(b, fu).lerp(c.lerp(d, fu), fv)


func _material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
