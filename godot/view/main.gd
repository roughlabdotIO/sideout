extends Node3D
## First playable scene of the port: the main court and the ported ball
## physics (logic/ball.gd) serving back and forth on its own.
## The scene's nodes (camera, light, court, ball) live in scenes/main.tscn
## and are edited in the editor; this script only runs the game loop.

@onready var court_view: CourtView = $Court
@onready var ball_view: BallView = $Ball

var ball := Ball.new(Consts.SIDE_USA)
var rng := RandomNumberGenerator.new()
var serve_side := Consts.SIDE_USA
var wait := 0.5


func _ready() -> void:
	ball_view.ball = ball


func _physics_process(delta: float) -> void:
	if not ball.live:
		wait -= delta
		if wait <= 0.0:
			_serve()
		return
	var ev := ball.step(delta, court_view.court)
	ball.record_trail()
	if ev["landed"] or ev["net"] == "body":
		wait = 0.8


## Serve from behind the end line to a random spot in the other half.
func _serve() -> void:
	var court := court_view.court
	ball.reset()
	ball.x = court.center_x + rng.randf_range(-2.5, 2.5)
	ball.y = 1.0
	ball.z = court.local_side_z(serve_side, court.half + 0.5)
	ball.vx = 0.0
	ball.vz = 0.0
	var tgt := Court.pick_target_local(serve_side, rng)
	var w := court.to_world(tgt["x"], tgt["z"])
	ball.launch(ball.x, ball.z, w["x"], w["z"], rng.randf_range(5.0, 8.0), false)
	serve_side = -serve_side
