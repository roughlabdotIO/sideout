extends SceneTree
## Visual tour of the wind: hard difficulty on the windy left court, then
## easy. Run it with --write-movie to get frames to look at:
##   godot --path godot -s res://tests/tour_wind.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: ~30 normal wind on the main court, ~150-250 strong wind on the
## left court (gauge, curving serves, landing mark), ~330 easy difficulty.

const STEPS := {
	40: "cycle_difficulty",   # → hard
	45: "court_left",
	280: "cycle_difficulty",  # → easy
}
const END := 340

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
