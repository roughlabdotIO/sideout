@tool
class_name CourtView
extends Node3D
## Draws a court from the logic (logic/court.gd): sand, boundary lines,
## posts, and the net through a NetView of the court's cloth. Runs in the
## editor too (@tool), so the court shows in the 3D
## view while editing; colors and sizes are tweaked from the Inspector.
## The court's center is this node's position: move the node, move the court.
## The meshes are internal children, rebuilt from the logic and never saved
## into the scene.

@export_enum("main", "side") var court_type := "main":
	set(v):
		court_type = v
		_rebuild()
@export var court_id := "main"

@export_group("Colors")
@export var sand_color := Color(0.93, 0.82, 0.6):
	set(v):
		sand_color = v
		_rebuild()
@export var line_color := Color(0.12, 0.35, 0.85):
	set(v):
		line_color = v
		_rebuild()
@export var post_color := Color(0.85, 0.2, 0.2):
	set(v):
		post_color = v
		_rebuild()

@export_group("Sizes")
## Width of the boundary lines (m). FIVB: 5 to 8 cm.
@export_range(0.03, 0.12, 0.005) var line_width := 0.05:
	set(v):
		line_width = v
		_rebuild()

## The logic court this node draws: its own, built from the node's position,
## or one handed over by bind() (the venue's).
var court: Court

var _bound := false
var _root: Node3D
## Draws the net cloth (the court's, or one at rest for a court of its own).
var net_view: NetView


func _ready() -> void:
	_rebuild()


## Draw a court owned by someone else (the venue): the node moves to its center.
func bind(c: Court) -> void:
	_bound = true
	court = c
	court_id = c.id
	court_type = c.type   # rebuilds
	position = Vector3(c.center_x, position.y, c.center_z)


func _notification(what: int) -> void:
	# keep the logic court in step when the node is moved in the editor
	if what == NOTIFICATION_TRANSFORM_CHANGED and court:
		court.center_x = global_position.x
		court.center_z = global_position.z


func _rebuild() -> void:
	if not is_node_ready():
		return
	set_notify_transform(true)
	if not _bound:
		court = Court.new(court_type, court_id, global_position.x, global_position.z)
	if _root:
		_root.queue_free()
	_root = Node3D.new()
	_root.name = "Generated"
	add_child(_root, false, INTERNAL_MODE_FRONT)

	var sand := _box(Vector3(court.footprint_w, 0.1, court.footprint_l), sand_color)
	sand.position.y = -0.05

	# boundary lines, drawn inside the court
	var hw := court.width / 2.0
	var hl := court.half
	var lw := line_width
	_box(Vector3(court.width, 0.01, lw), line_color).position = Vector3(0, 0.005, -hl + lw / 2.0)
	_box(Vector3(court.width, 0.01, lw), line_color).position = Vector3(0, 0.005, hl - lw / 2.0)
	_box(Vector3(lw, 0.01, court.length), line_color).position = Vector3(-hw + lw / 2.0, 0.005, 0)
	_box(Vector3(lw, 0.01, court.length), line_color).position = Vector3(hw - lw / 2.0, 0.005, 0)

	# posts where the net's cables end, and the net itself
	for s in [-1, 1]:
		var post := CylinderMesh.new()
		post.top_radius = 0.06
		post.bottom_radius = 0.06
		post.height = court.net_h + 0.3
		_mesh(post, post_color).position = Vector3(s * (hw + Consts.NET_POLE_OFFSET), post.height / 2.0, 0)
	net_view = NetView.new()
	net_view.cloth = court.net if court.net else NetCloth.new(court.net_h, court.width)
	_root.add_child(net_view)


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(box, color)


func _mesh(mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	_root.add_child(mi)
	return mi
