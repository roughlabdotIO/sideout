extends Node3D
## First playable scene of the port: the venue (main court and two side
## courts) and the ported ball physics serving back and forth on its own.
##   1 / 2 / 3   play on the main / left / right court (the camera follows)
##   G           meter grid on/off
##   V           difficulty (for now: how strong the wind blows)
##   C / F / K   camera framing / follow the action / print the framing
##   B / P / T   ball (light / medium / heavy) / gravity (arcade / real) /
##               serve (random, plain, jump topspin, float, sidespin)
##               (mouse wheel and right drag tune the camera live)
## The scene's nodes (camera, light, venue, ball, HUD) live in
## scenes/main.tscn and are edited in the editor; this script only runs the
## game loop.

## Share of what bends the flight (wind, spin, float, ball mass) the
## automatic serve corrects for (the shots will set it from the touch quality).
const SERVE_COMPENSATION := 0.8
## Serve kinds for the cycle_serve action; "auto" picks one at random.
const SERVE_ORDER := ["auto", "plain", "topspin", "float", "side"]
const SERVE_LABELS := {"auto": "CASUALE", "plain": "NORMALE", "topspin": "IN SALTO (TOPSPIN)",
	"float": "FLOAT", "side": "A EFFETTO"}
## Court ids for the court_main / court_left / court_right actions.
const COURT_KEYS := {"court_main": "main", "court_left": "side-left", "court_right": "side-right"}

@onready var venue_view: VenueView = $Venue
@onready var ball_view: BallView = $Ball
@onready var grid_view: GridView = $Grid
@onready var camera: CameraRig = $Camera
@onready var toast: Label = $HUD/Toast
@onready var wind_indicator: WindIndicator = $HUD/Wind
@onready var ball_info: Label = $HUD/BallInfo

var ball := Ball.new(Consts.SIDE_USA)
var rng := RandomNumberGenerator.new()
var serve_side := Consts.SIDE_USA
var wait := 0.5
var difficulty := "normal"
var gravity_mode := "arcade"
var serve_mode := "auto"
## The kind of the serve in the air.
var _last_serve := ""
## The wind of the active court (its profile × the difficulty).
var wind: Wind

var _toast_tween: Tween


func _ready() -> void:
	var court := venue_view.venue.active
	wind = Wind.for_court(court.id, difficulty, rng.randi())
	ball_view.ball = ball
	ball_view.wind = wind
	wind_indicator.wind = wind
	wind_indicator.at = Vector2(court.center_x, court.center_z)
	camera.ball = ball
	camera.court_center = _court_center(court)
	camera.snap()
	camera.announce.connect(show_toast.bind(2.5))
	venue_view.active_changed.connect(_on_court_changed)
	grid_view.show_on(venue_view.venue.active)
	toast.text = ""
	_update_ball_info()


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
	elif event.is_action_pressed("cycle_ball"):
		ball.use_ball(ball.ball_index + 1)
		show_toast("PALLONE: " + Consts.BALLS[ball.ball_index]["label"].to_upper())
		_update_ball_info()
	elif event.is_action_pressed("cycle_gravity"):
		var order := Consts.GRAVITY_ORDER
		gravity_mode = order[(order.find(gravity_mode) + 1) % order.size()]
		ball.gravity = Consts.GRAVITY[gravity_mode]["g"]
		show_toast("GRAVITÀ: %s (%.1f m/s²)" % [Consts.GRAVITY[gravity_mode]["label"], ball.gravity])
		_update_ball_info()
	elif event.is_action_pressed("cycle_serve"):
		serve_mode = SERVE_ORDER[(SERVE_ORDER.find(serve_mode) + 1) % SERVE_ORDER.size()]
		show_toast("SERVIZIO: " + SERVE_LABELS[serve_mode])
		_update_ball_info()


func _physics_process(delta: float) -> void:
	wind.step(delta)
	var active := venue_view.venue.active
	active.net.step(delta, wind, active.center_x, active.center_z)
	active.lines.step(delta, wind, active.center_x, active.center_z)
	if not ball.live:
		if ball.rolling:   # dead ball bouncing and rolling on the sand
			var wr := wind.velocity_at(ball.x, ball.z)
			ball.step(delta, active, 0.0, wr["x"], wr["z"])
		wait -= delta
		if wait <= 0.0:
			_serve()
		return
	var w := wind.velocity_at(ball.x, ball.z)
	var ev := ball.step(delta, venue_view.venue.active, 0.0, w["x"], w["z"])
	ball.record_trail()
	if ev["landed"] or ev["net"] == "body":
		wait = 1.4


## Serve from behind the end line to a random spot in the other half.
## The kind (serve_mode, or a random one) sets the contact height, the arc
## and the spin: plain from the hand, a jump serve with heavy topspin, a
## float with no spin, or a sidespin that curves.
func _serve() -> void:
	var court := venue_view.venue.active
	var kind := serve_mode
	if kind == "auto":
		kind = SERVE_ORDER[rng.randi_range(1, SERVE_ORDER.size() - 1)]
	_last_serve = kind
	ball.reset()
	ball.x = court.center_x + rng.randf_range(-2.5, 2.5)
	ball.z = court.local_side_z(serve_side, court.half + 0.5)
	ball.vx = 0.0
	ball.vz = 0.0
	var tgt := Court.pick_target_local(serve_side, rng)
	var w := court.to_world(tgt["x"], tgt["z"])
	# kind: [contact height, lowest rise (m/s, arcade gravity), net clearance range (m)]
	var top := 0.0
	var side := 0.0
	var shape: Array = [1.0, 6.0, 0.5, 1.4]
	match kind:
		"topspin":   # struck at the top of the jump, low and fast over the tape
			shape = [2.8, 1.5, 0.15, 0.5]
			top = rng.randf_range(30.0, 45.0)
		"float":
			shape = [2.3, 2.5, 0.25, 0.7]
		"side":
			side = rng.randf_range(18.0, 28.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	ball.y = shape[0]
	var start := Vector2(ball.x, ball.z)
	# the same rise feels the same under either gravity: scale it by √(g/16)
	var vy_up: float = shape[1] * sqrt(ball.gravity / Ball.G)
	var clearance := rng.randf_range(shape[2], shape[3])
	# raise the arc until it clears the tape by the clearance (the server's eye)
	for i in 20:
		ball.x = start.x
		ball.z = start.y
		ball.vx = 0.0
		ball.vz = 0.0
		ball.launch(ball.x, ball.z, w["x"], w["z"], vy_up, kind == "topspin",
			1.0, 0.0, wind, SERVE_COMPENSATION, top, side, kind == "float")
		var h := ball.height_crossing(court.center_z, wind)
		if not is_nan(h) and h >= court.net_h + clearance:
			break
		vy_up += 0.5 * sqrt(ball.gravity / Ball.G)
	serve_side = -serve_side
	_update_ball_info()


## The ball line at the bottom of the screen.
func _update_ball_info() -> void:
	var b: Dictionary = Consts.BALLS[ball.ball_index]
	var serve: String = SERVE_LABELS[serve_mode]
	if serve_mode == "auto" and _last_serve != "":
		serve += " → " + SERVE_LABELS[_last_serve]
	ball_info.text = "PALLONE %s (%d g) [B]  ·  GRAVITÀ %s %.1f [P]  ·  SERVIZIO %s [T]" % [
		b["label"].to_upper(), roundi(b["mass"] * 1000.0),
		Consts.GRAVITY[gravity_mode]["label"], ball.gravity, serve]


func _on_court_changed(court: Court) -> void:
	ball.reset()
	wait = 0.5
	grid_view.show_on(court)
	wind.apply(court.id, difficulty)
	wind_indicator.at = Vector2(court.center_x, court.center_z)
	camera.court_center = _court_center(court)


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
