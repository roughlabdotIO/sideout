class_name Wind
extends RefCounted
## WIND — the air moving over a court. New in the Godot version (the JS
## prototype has none); the gust shape comes from the Sideout prototype.
##
## Each court has its own wind profile (Consts.WIND_PROFILES: direction,
## mean speed, gustiness, how much the direction swings) and the difficulty
## level scales it (Consts.DIFFICULTY). The wind is a pure function of
## position and time, so the same seed always blows the same way: that is
## what lets the landing prediction be exact.
##
## Direction: the angle the wind blows TOWARD, in degrees on the XZ plane:
## 0 = +X (across the court, left → right), 90 = +Z (toward the USA end line).
## Speeds in m/s.

## Speed at which gust fronts travel downwind across the court (m/s).
const GUST_TRAVEL := 6.0
## Strongest gustiness allowed: gusts swing the speed at most ±60%.
const MAX_GUSTINESS := 0.6
## Peak of the three gust waves summed (0.6 + 0.35 + 0.2), to normalize them.
const _GUST_PEAK := 1.15

var direction_deg := 0.0
## Mean speed before gusts (m/s), profile × difficulty.
var mean_speed := 0.0
## How far gusts swing the speed around the mean, at most: 0 = steady,
## 0.5 = between half and one and a half times the mean.
var gustiness := 0.0
## How far the direction swings either way (degrees).
var veer_deg := 0.0
## Seconds since the wind started blowing (advanced by step()).
var time := 0.0

var _phase := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])


func _init(rng_seed := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in _phase.size():
		_phase[i] = rng.randf() * TAU


## The wind of a court at a difficulty level (keys of Consts.WIND_PROFILES
## and Consts.DIFFICULTY).
static func for_court(court_id: String, difficulty := "normal", rng_seed := 0) -> Wind:
	var w := Wind.new(rng_seed)
	w.apply(court_id, difficulty)
	return w


## Set the profile of a court at a difficulty level (keeps the time and the seed).
func apply(court_id: String, difficulty := "normal") -> void:
	var p: Dictionary = Consts.WIND_PROFILES.get(court_id, Consts.WIND_PROFILES[Consts.COURT_MAIN])
	var d: Dictionary = Consts.DIFFICULTY[difficulty]
	direction_deg = p["direction_deg"]
	mean_speed = p["speed"] * d["wind_scale"]
	gustiness = clampf(p["gustiness"] * d["wind_gust"], 0.0, MAX_GUSTINESS)
	veer_deg = p["veer_deg"]


func step(dt: float) -> void:
	time += dt


## True when there is no wind at all (the ball then flies exactly as in the JS version).
func is_calm() -> bool:
	return mean_speed <= 0.0


## Wind velocity at (x, z) at time t (default: now): {x, z} in m/s.
func velocity_at(x: float, z: float, t := NAN) -> Dictionary:
	if is_calm():
		return {"x": 0.0, "z": 0.0}
	if is_nan(t):
		t = time
	var dir := deg_to_rad(direction_deg + veer_deg * sin(0.21 * t + _phase[3]))
	var dx := cos(dir)
	var dz := sin(dir)
	# gust fronts travel downwind: places further downwind feel a gust later
	var ph := t - (x * dx + z * dz) / GUST_TRAVEL
	var g := 1.0 + gustiness / _GUST_PEAK * (
		0.6 * sin(0.7 * ph + _phase[0])
		+ 0.35 * sin(2.3 * ph + _phase[1])
		+ 0.2 * sin(5.1 * ph + _phase[2])
	)
	var s := mean_speed * maxf(g, 0.0)
	return {"x": s * dx, "z": s * dz}


## Short name of how strong the mean wind is.
func label() -> String:
	if mean_speed < 0.5:
		return "CALMO"
	if mean_speed < 3.0:
		return "BREZZA LEGGERA"
	if mean_speed < 5.5:
		return "BREZZA"
	return "VENTO FORTE"
