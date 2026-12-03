@tool
class_name VenueView
extends Node3D
## Draws the venue (logic/venue.gd): hands each child CourtView its court
## from the logic (matched by court_id, which also sets its position) and
## lays the beach sand under all of them. Runs in the editor too.
## Court positions come from the logic: moving a court node by hand is undone
## on the next load.

signal active_changed(court: Court)

@export var ground_color := Color(0.88, 0.76, 0.55):
	set(v):
		ground_color = v
		_build_ground()
## Sand beyond the outer courts' footprints (m).
@export_range(0.0, 40.0, 1.0) var ground_margin := 12.0:
	set(v):
		ground_margin = v
		_build_ground()

var venue := Venue.new()

var _ground: MeshInstance3D


func _ready() -> void:
	for cv in court_views():
		var c := venue.get_court(cv.court_id)
		if c:
			cv.bind(c)
		else:
			push_warning("VenueView: no court '%s' in the venue" % cv.court_id)
	_build_ground()


## The CourtView children.
func court_views() -> Array[CourtView]:
	var out: Array[CourtView] = []
	for ch in get_children():
		if ch is CourtView:
			out.append(ch)
	return out


## Switch the court being played on. Returns false for an unknown or unplayable court.
func set_active(id: String) -> bool:
	if not venue.set_active(id):
		return false
	active_changed.emit(venue.active)
	return true


func _build_ground() -> void:
	if not is_node_ready():
		return
	if _ground:
		_ground.queue_free()
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for c in venue.courts:
		min_x = minf(min_x, c.center_x - c.footprint_w / 2.0)
		max_x = maxf(max_x, c.center_x + c.footprint_w / 2.0)
		min_z = minf(min_z, c.center_z - c.footprint_l / 2.0)
		max_z = maxf(max_z, c.center_z + c.footprint_l / 2.0)
	var box := BoxMesh.new()
	box.size = Vector3(max_x - min_x + 2.0 * ground_margin, 0.1, max_z - min_z + 2.0 * ground_margin)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground_color
	box.material = mat
	_ground = MeshInstance3D.new()
	_ground.name = "Ground"
	_ground.mesh = box
	# top 1 cm below the courts' sand, so they never flicker against it
	_ground.position = Vector3((min_x + max_x) / 2.0, -0.06, (min_z + max_z) / 2.0)
	add_child(_ground, false, INTERNAL_MODE_FRONT)
