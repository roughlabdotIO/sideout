@tool
class_name LinesView
extends Node3D
## Draws the boundary tapes of a CourtLines (logic/court_lines.gd) in
## court-local coordinates: each line a ribbon following its nodes, lying
## inside the court (its outer edge on the boundary), lifting where the wind
## makes it flutter. Redrawn only when the lines have stepped. Runs in the
## editor too, showing straight lines.

## Points drawn per meter of tape, between the simulated nodes.
const SUB := 4

var color := Color(0.12, 0.35, 0.85)
var width := 0.05

## The lines to draw (set by the court view; without them: straight lines at rest).
var lines: CourtLines:
	set(v):
		lines = v
		_drawn_version = -1

var _drawn_version := -1
var _mesh: ImmediateMesh
var _mat: StandardMaterial3D


func _ready() -> void:
	if not lines:
		lines = CourtLines.new()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = color
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi, false, INTERNAL_MODE_FRONT)


func _process(_delta: float) -> void:
	if lines and lines.version != _drawn_version:
		_redraw()


func _redraw() -> void:
	_drawn_version = lines.version
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for line in lines.lines:
		var n := CourtLines.normal(line["side"])
		var inward := Vector3(-n["x"], 0.0, -n["z"]) * width
		var seg: int = line["seg"]
		var prev := Vector3.ZERO
		for k in seg * SUB + 1:
			var p := _at(line, float(k) / SUB)
			if k > 0:
				var a := prev
				var b := p
				for v in [a, b, b + inward, a, b + inward, a + inward]:
					_mesh.surface_add_vertex(v)
			prev = p
	_mesh.surface_end()


## Point on the outer edge of a line at node position u (fractional), lifted
## by the flutter; 5 mm above the sand so it never flickers against it.
func _at(line: Dictionary, u: float) -> Vector3:
	var seg: int = line["seg"]
	var i := mini(int(u), seg - 1)
	var f := u - i
	var a := lines.point(line, i)
	var b := lines.point(line, i + 1)
	return Vector3(lerpf(a["x"], b["x"], f), 0.005 + lerpf(a["h"], b["h"], f), lerpf(a["z"], b["z"], f))
