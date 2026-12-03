extends Node3D
## First playable scene of the port: the main court in 3D and the ported
## ball physics (logic/ball.gd) serving back and forth on its own.
## Placeholder visuals built in code: players, the venue, the real camera
## and the art come later.

const SAND := Color(0.93, 0.82, 0.6)
const LINE := Color(0.12, 0.35, 0.85)
const BALL_R := 0.2   # drawn larger than a real ball (0.105) so it reads from afar

var court := Court.new(Consts.COURT_MAIN, "main")
var ball := Ball.new(Consts.SIDE_USA)
var rng := RandomNumberGenerator.new()
var serve_side := Consts.SIDE_USA
var wait := 0.5

var ball_mesh: MeshInstance3D
var land_mark: MeshInstance3D


func _ready() -> void:
	_build_environment()
	_build_court()
	ball_mesh = _mesh(SphereMesh.new(), Color(1, 0.95, 0.3))
	(ball_mesh.mesh as SphereMesh).radius = BALL_R
	(ball_mesh.mesh as SphereMesh).height = BALL_R * 2.0
	land_mark = _flat_ring(Color(1, 0.3, 0.2))
	land_mark.visible = false


func _physics_process(delta: float) -> void:
	if not ball.live:
		wait -= delta
		if wait <= 0.0:
			_serve()
		return
	var ev := ball.step(delta, court)
	ball.record_trail()
	if ev["landed"] or ev["net"] == "body":
		wait = 0.8


func _process(_delta: float) -> void:
	ball_mesh.position = Vector3(ball.x, ball.y + BALL_R, ball.z)
	land_mark.visible = ball.live
	if ball.live:
		var lp := ball.landing_point()
		land_mark.position = Vector3(lp["x"], 0.02, lp["z"])


## Serve from behind the end line to a random spot in the other half.
func _serve() -> void:
	var start_z := court.local_side_z(serve_side, court.half + 0.5)
	ball.reset()
	ball.x = court.center_x + rng.randf_range(-2.5, 2.5)
	ball.y = 1.0
	ball.z = start_z
	ball.vx = 0.0
	ball.vz = 0.0
	var tgt := Court.pick_target_local(serve_side, rng)
	var w := court.to_world(tgt["x"], tgt["z"])
	ball.launch(ball.x, ball.z, w["x"], w["z"], rng.randf_range(5.0, 8.0), false)
	serve_side = -serve_side


# ---------- placeholder scene ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.78, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 40
	cam.position = Vector3(0, 17, 17)
	add_child(cam)
	cam.look_at(Vector3(0, 0, 0.5))


func _build_court() -> void:
	var sand := _mesh(BoxMesh.new(), SAND)
	(sand.mesh as BoxMesh).size = Vector3(court.footprint_w, 0.1, court.footprint_l)
	sand.position = Vector3(court.center_x, -0.05, court.center_z)

	# boundary lines (5 cm wide), drawn inside the court
	var hw := court.width / 2.0
	var hl := court.half
	_line(Vector3(0, 0, -hl + 0.025), Vector3(court.width, 0, 0.05))
	_line(Vector3(0, 0, hl - 0.025), Vector3(court.width, 0, 0.05))
	_line(Vector3(-hw + 0.025, 0, 0), Vector3(0.05, 0, court.length))
	_line(Vector3(hw - 0.025, 0, 0), Vector3(0.05, 0, court.length))

	# net: mesh band below the tape, white tape, posts outside the court
	var net := _mesh(BoxMesh.new(), Color(0.1, 0.1, 0.1, 0.45))
	(net.mesh as BoxMesh).size = Vector3(court.width + 0.5, 0.9, 0.02)
	net.position = Vector3(court.center_x, court.net_h - 0.45, court.center_z)
	var tape := _mesh(BoxMesh.new(), Color.WHITE)
	(tape.mesh as BoxMesh).size = Vector3(court.width + 0.5, 0.07, 0.03)
	tape.position = Vector3(court.center_x, court.net_h - 0.035, court.center_z)
	for s in [-1, 1]:
		var post := _mesh(CylinderMesh.new(), Color(0.85, 0.2, 0.2))
		(post.mesh as CylinderMesh).top_radius = 0.06
		(post.mesh as CylinderMesh).bottom_radius = 0.06
		(post.mesh as CylinderMesh).height = court.net_h + 0.3
		post.position = Vector3(court.center_x + s * (hw + 0.9), (court.net_h + 0.3) / 2.0, court.center_z)


func _line(center: Vector3, size: Vector3) -> void:
	var m := _mesh(BoxMesh.new(), LINE)
	(m.mesh as BoxMesh).size = Vector3(size.x, 0.01, size.z)
	m.position = Vector3(court.center_x + center.x, 0.005, court.center_z + center.z)


func _flat_ring(color: Color) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.25
	torus.outer_radius = 0.32
	return _mesh(torus, color)


func _mesh(mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	return mi
