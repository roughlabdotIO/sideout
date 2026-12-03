extends SceneTree
## Visual tour of the net: the main court from the game camera, then the
## windy left court at hard difficulty seen from close up beside the net
## (bulging in the wind, serves hitting it). Run it with --write-movie:
##   godot --path godot -s res://tests/tour_net.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: ~50 main court; ~150-400 close-up of the net on the left court.

const STEPS := {
	60: "cycle_difficulty",   # → hard
	62: "court_left",
}
## From this frame on the camera stands beside the net.
const CLOSE_UP := 110
const END := 400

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
		cam.position = Vector3(court.center_x + 7.5, 2.6, court.center_z + 4.5)
		cam.look_at(Vector3(court.center_x + 0.5, 1.6, court.center_z))
	return _frame >= END
