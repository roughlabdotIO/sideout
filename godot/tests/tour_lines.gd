extends SceneTree
## Visual tour of the movable lines: the right court (crosswind) at hard
## difficulty, the camera low at the end line looking along the left
## sideline, which the wind bows outward. Run it with --write-movie:
##   godot --path godot -s res://tests/tour_lines.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: ~60 the straight line; then the line lifting, fluttering and
## bowing as the gusts come (~200-480).

const STEPS := {
	10: "cycle_difficulty",   # → hard
	12: "court_right",
}
const CLOSE_UP := 50
const END := 480

var _frame := 0
var _main: Node3D


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if STEPS.has(_frame):
		var ev := InputEventAction.new()
		ev.action = STEPS[_frame]
		ev.pressed = true
		Input.parse_input_event(ev)
	if _frame == CLOSE_UP:
		var court: Court = _main.venue_view.venue.active
		var cam: CameraRig = _main.camera
		cam.manual = true   # a scripted close-up: the rig lets go
		cam.position = Vector3(court.center_x - 2.6, 1.3, court.center_z + 9.5)
		cam.look_at(Vector3(court.center_x - 4.0, 0.0, court.center_z - 1.0))
	return _frame >= END
