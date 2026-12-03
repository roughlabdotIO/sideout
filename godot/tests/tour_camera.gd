extends SceneTree
## Visual tour of the camera framings (view/camera_rig.gd): starts on the
## default (5, 3/4 balanced), then presses C every PER_PRESET frames through
## 6, 7, 8, 1, 2, 3, 4 while the serves fly. Run it with --write-movie:
##   godot --path godot -s res://tests/tour_camera.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: preset k (in the order above) is on screen from k*PER_PRESET+1;
## look at k*PER_PRESET + 60 (5 at ~60, Dynamic at ~180, ...).

const PER_PRESET := 120
const PRESETS := 8

var _frame := 0
var _main: Node3D


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame % PER_PRESET == 0 and _frame < PER_PRESET * PRESETS:
		var ev := InputEventAction.new()
		ev.action = "camera_next"
		ev.pressed = true
		Input.parse_input_event(ev)
	return _frame >= PER_PRESET * PRESETS
