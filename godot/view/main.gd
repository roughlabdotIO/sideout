extends Node3D
## First playable scene of the port: the venue (main court and two side
## courts) and the ported ball physics serving back and forth on its own.
##   1 / 2 / 3   play on the main / left / right court (the camera follows)
##   G           meter grid on/off
##   V           difficulty (for now: how strong the wind blows)
## The scene's nodes (camera, light, venue, ball, HUD) live in
## scenes/main.tscn and are edited in the editor; this script only runs the
## game loop.

## Seconds the camera takes to glide to another court.
const CAMERA_GLIDE := 0.35
## Share of the wind's push the automatic serve corrects for (the shots
## will set it from the touch quality).
const SERVE_WIND_COMPENSATION := 0.8
## Court ids for the court_main / court_left / court_right actions.
const COURT_KEYS := {"court_main": "main", "court_left": "side-left", "court_right": "side-right"}

@onready var venue_view: VenueView = $Venue
@onready var ball_view: BallView = $Ball
@onready var grid_view: GridView = $Grid
@onready var camera: Camera3D = $Camera3D
@onready var toast: Label = $HUD/Toast
@onready var wind_indicator: WindIndicator = $HUD/Wind

var ball := Ball.new(Consts.SIDE_USA)
var rng := RandomNumberGenerator.new()
var serve_side := Consts.SIDE_USA
var wait := 0.5
var difficulty := "normal"
## The wind of the active court (its profile × the difficulty).
var wind: Wind

## Camera position relative to the active court's center, taken from the scene.
var _camera_offset: Vector3
var _toast_tween: Tween


func _ready() -> void:
	var court := venue_view.venue.active
	wind = Wind.for_court(court.id, difficulty, rng.randi())
	ball_view.ball = ball
	ball_view.wind = wind
	wind_indicator.wind = wind
	wind_indicator.at = Vector2(court.center_x, court.center_z)
	_camera_offset = camera.position - _court_center(venue_view.venue.active)
	venue_view.active_changed.connect(_on_court_changed)
	grid_view.show_on(venue_view.venue.active)
	toast.text = ""


func _unhandled_input(event: InputEvent) -> void:
	for action in COURT_KEYS:
		if event.is_action_pressed(action):
			if venue_view.set_active(COURT_KEYS[action]):
				show_toast("COURT · " + COURT_KEYS[action].to_upper().replace("-", " "))
			return
	if event.is_action_pressed("toggle_grid"):
		show_toast("GRID ON (1m)" if grid_view.toggle() else "GRID OFF", 1.2)
	elif event.is_action_pressed("cycle_difficulty"):
		var order := Consts.DIFFICULTY_ORDER
		difficulty = order[(order.find(difficulty) + 1) % order.size()]
		wind.apply(venue_view.venue.active.id, difficulty)
		show_toast("DIFFICULTY: %s · %s" % [Consts.DIFFICULTY[difficulty]["label"], wind.label()])


func _physics_process(delta: float) -> void:
	wind.step(delta)
	var active := venue_view.venue.active
	active.net.step(delta, wind, active.center_x, active.center_z)
	active.lines.step(delta, wind, active.center_x, active.center_z)
	if not ball.live:
		wait -= delta
		if wait <= 0.0:
			_serve()
		return
	var w := wind.velocity_at(ball.x, ball.z)
	var ev := ball.step(delta, venue_view.venue.active, 0.0, w["x"], w["z"])
	ball.record_trail()
	if ev["landed"] or ev["net"] == "body":
		wait = 0.8


## Serve from behind the end line to a random spot in the other half.
func _serve() -> void:
	var court := venue_view.venue.active
	ball.reset()
	ball.x = court.center_x + rng.randf_range(-2.5, 2.5)
	ball.y = 1.0
	ball.z = court.local_side_z(serve_side, court.half + 0.5)
	ball.vx = 0.0
	ball.vz = 0.0
	var tgt := Court.pick_target_local(serve_side, rng)
	var w := court.to_world(tgt["x"], tgt["z"])
	ball.launch(ball.x, ball.z, w["x"], w["z"], rng.randf_range(5.0, 8.0), false,
		1.0, 0.0, wind, SERVE_WIND_COMPENSATION)
	serve_side = -serve_side


func _on_court_changed(court: Court) -> void:
	ball.reset()
	wait = 0.5
	grid_view.show_on(court)
	wind.apply(court.id, difficulty)
	wind_indicator.at = Vector2(court.center_x, court.center_z)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(camera, "position", _court_center(court) + _camera_offset, CAMERA_GLIDE)


## Short message at the top of the screen.
func show_toast(msg: String, secs := 1.6) -> void:
	toast.text = msg
	toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(secs)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.3)


func _court_center(c: Court) -> Vector3:
	return Vector3(c.center_x, 0, c.center_z)
