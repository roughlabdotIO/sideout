extends SceneTree
## Visual tour of the ball physics: each serve kind on the main court,
## seen from the side (arcs: jump topspin diving, plain) and from above
## (sidespin curving, float swerving), then real gravity. After every
## landing the ball bounces low and rolls to a stop. Run it with --write-movie:
##   godot --path godot -s res://tests/tour_ball.gd --write-movie <dir>/f.png --fixed-fps 60
## Frames: 1-300 jump topspin from the side; 300-520 plain from the side;
## 520-760 sidespin from above; 760-1000 float from above; 1000-1300 real
## gravity (P), random serves, 3/4 view.

## frame: [serve kind or "", camera framing index or -1, action or ""]
const STEPS := {
	2: ["topspin", 1, ""],
	300: ["plain", -1, ""],
	520: ["side", 6, ""],
	760: ["float", -1, ""],
	1000: ["auto", 4, "cycle_gravity"],
}
const END := 1300

var _frame := 0
var _main: Node3D


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if STEPS.has(_frame):
		var st: Array = STEPS[_frame]
		_main.serve_mode = st[0]
		_main._update_ball_info()
		if st[1] >= 0:
			_main.camera.use(st[1])
		if st[2] != "":
			var ev := InputEventAction.new()
			ev.action = st[2]
			ev.pressed = true
			Input.parse_input_event(ev)
	return _frame >= END
