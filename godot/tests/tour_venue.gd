extends SceneTree
## Visual tour of the main scene, for checking it without hands on the keys:
## grid on, then the left and the right court. Run it with --write-movie to
## get frames to look at:
##   godot --path godot -s res://tests/tour_venue.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: ~80 main court with the grid, ~140 left court, ~200 right court.

const STEPS := {
	30: "toggle_grid",
	90: "court_left",
	150: "court_right",
}
const END := 210

var _frame := 0


func _initialize() -> void:
	root.add_child(load("res://scenes/main.tscn").instantiate())


func _process(_delta: float) -> bool:
	_frame += 1
	if STEPS.has(_frame):
		var ev := InputEventAction.new()
		ev.action = STEPS[_frame]
		ev.pressed = true
		Input.parse_input_event(ev)
	return _frame >= END
