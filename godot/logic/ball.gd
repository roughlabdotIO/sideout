class_name Ball
extends RefCounted
## BALL — state and flight physics. Port of js/logic/ball.js.
## Knows nothing about score, sound or input: step() reports what happened
## and the game decides points, whistles and sand puffs.
## State is kept in float scalars (64-bit), not Vector3 (32-bit), so the
## numbers match the JS version exactly (see tests/test_ball.gd).

## Gravity acting on the ball (m/s²). Lower = longer hang, slower game.
const G := 16.0

## Positions kept for the trail ghosts (most recent first).
const TRAIL_LEN := 14

## Lateral push per second while aftertouch is active.
const AFTERTOUCH_PUSH := 10.0

## Air drag on the horizontal speed: dv/dt = −DRAG_C·|v|·v (capped).
## Over a flight of t seconds a ball starting at speed v covers
## ln(1 + DRAG_C·v·t) / DRAG_C, which launches and predictions account for.
const DRAG_C := 0.022
const DRAG_MAX := 0.9

## Incoming horizontal speed that counts as a hard-driven ball (dig / trail / hot ring).
const HARD_BALL_SPEED := 7.2

var x := 0.0
var y := 1.0
var z := 6.5
var vx := 0.0
var vy := 0.0
var vz := 0.0
var live := false

# rally bookkeeping read and written by the game rules
var last_side: int
var touches := 0
var last_toucher: Object = null
var chain_q := 0.7
## True from serve toss until the ball crosses the net (teammates must not touch).
var serve_flight := false

# spin & float serve
var spin := 0.0
var spin_rate := 0.0
var wobble := false
## Seconds left in which the human can curve the ball sideways.
var aftertouch := 0.0
## Contact squash time right after a hit (visual).
var squash_t := 0.0
## Recent positions for the trail ghosts: [{x, y, z}], most recent first.
var hist: Array[Dictionary] = []

## Source of the ball's random behaviour (spin, float wobble, net cord).
var rng := RandomNumberGenerator.new()


## `start_side`: team side that serves first (±1).
func _init(start_side := Consts.SIDE_USA) -> void:
	last_side = start_side


## Horizontal distance covered in t seconds from speed v, with drag.
static func drag_distance(v: float, t: float) -> float:
	return log(1.0 + DRAG_C * v * t) / DRAG_C


## Starting speed needed to cover distance d in t seconds, with drag.
static func drag_speed_for(d: float, t: float) -> float:
	return (exp(DRAG_C * d) - 1.0) / (DRAG_C * t)


func _rnd(a: float) -> float:
	return rng.randf_range(-a, a)


## Dead ball between points: clears flight-only state.
func reset() -> void:
	live = false
	serve_flight = false
	aftertouch = 0.0
	squash_t = 0.0
	hist.clear()


## Launch the ball from (px, pz) so it lands on (tx, tz) after rising at vy_up.
## hard: spike / hard-driven ball (more spin)
## power: scales the horizontal speed (<1 falls short)
## inherit: 0..1 share of the incoming velocity kept (sloppy touches)
## wind + compensation: how much of the wind's push the shot corrects for,
## 0 = none (the wind carries the ball off), 1 = full (it lands on target);
## the shots set it from the touch quality.
func launch(px: float, pz: float, tx: float, tz: float, vy_up: float, hard: bool,
		power := 1.0, inherit := 0.0, wind: Wind = null, compensation := 1.0) -> void:
	if wind and not wind.is_calm() and compensation > 0.0:
		var aim := _aim_into_wind(px, pz, tx, tz, vy_up, power, inherit, wind)
		tx += (aim["x"] - tx) * compensation
		tz += (aim["z"] - tz) * compensation
	var v := _launch_velocity(px, pz, tx, tz, vy_up, power, inherit)
	vx = v["x"]
	vz = v["z"]
	vy = vy_up
	live = true
	# spin: spikes rip, soft touches roll; sign follows the lateral direction
	var sgn := signf(vx) if vx != 0.0 else (1.0 if rng.randf() < 0.5 else -1.0)
	spin_rate = (12.0 if hard else 5.0) * sgn * (0.7 + rng.randf() * 0.5)
	wobble = false   # float serves opt back in after the call
	squash_t = 0.09


## Horizontal launch velocity {x, z} that lands on (tx, tz) in still air.
func _launch_velocity(px: float, pz: float, tx: float, tz: float, vy_up: float,
		power: float, inherit: float) -> Dictionary:
	var y0 := maxf(y, 0.2)
	var t := (vy_up + sqrt(vy_up * vy_up + 2.0 * G * y0)) / G
	# speed that reaches the target in t despite air drag
	var dx := tx - px
	var dz := tz - pz
	var d := sqrt(dx * dx + dz * dz)
	var k := drag_speed_for(d, t) / d if d > 1e-6 else 0.0
	# aimed outbound velocity (lands on target)
	var out_vx := dx * k * power
	var out_vz := dz * k * power
	# Inherit only the part of incoming speed that HELPS toward the target:
	# incoming momentum toward your own end line must not yank the ball backward.
	var add_vx := 0.0
	var add_vz := 0.0
	if inherit > 0.0 and d > 1e-6:
		var nx := dx / d
		var nz := dz / d
		var along := maxf(0.0, vx * nx + vz * nz)
		add_vx = nx * along * inherit
		add_vz = nz * along * inherit
	return {"x": out_vx * (1.0 - inherit) + add_vx, "z": out_vz * (1.0 - inherit) + add_vz}


## Where to aim so that, with the wind, the ball lands where the same shot
## would land in still air: shift the aim against the drift and repeat,
## measuring each time with the same flight the ball will really fly.
func _aim_into_wind(px: float, pz: float, tx: float, tz: float, vy_up: float,
		power: float, inherit: float, wind: Wind) -> Dictionary:
	var v := _launch_velocity(px, pz, tx, tz, vy_up, power, inherit)
	var goal := simulate_landing(x, y, z, v["x"], vy_up, v["z"], null, 0.0)
	var ax := tx
	var az := tz
	for i in 6:
		v = _launch_velocity(px, pz, ax, az, vy_up, power, inherit)
		var windy := simulate_landing(x, y, z, v["x"], vy_up, v["z"], wind, wind.time)
		var ex: float = windy["x"] - goal["x"]
		var ez: float = windy["z"] - goal["z"]
		if absf(ex) < 0.005 and absf(ez) < 0.005:
			break
		ax -= ex
		az -= ez
	return {"x": ax, "z": az}


## Float serve: almost no spin, the ball knuckles in flight.
func make_float() -> void:
	spin_rate = 1.2 * (1.0 if rng.randf() < 0.5 else -1.0)
	wobble = true


## Where and in how many seconds the ball reaches the sand: {x, z, t}.
## With a wind the flight is simulated frame by frame (dt) with the same
## physics as step(), so the prediction is exact; spin wobble, aftertouch
## and the net are left out (nobody can foresee them).
func landing_point(wind: Wind = null, dt := 1.0 / 60.0) -> Dictionary:
	if not live:
		return {"x": x, "z": z, "t": 0.0}
	if wind and not wind.is_calm():
		return simulate_landing(x, y, z, vx, vy, vz, wind, wind.time, dt)
	var a := -0.5 * G
	var b := vy
	var c := y
	var disc := b * b - 4.0 * a * c
	var t := (-b - sqrt(maxf(disc, 0.0))) / (2.0 * a)
	var v := sqrt(vx * vx + vz * vz)
	if v < 1e-6:
		return {"x": x, "z": z, "t": t}
	var d := drag_distance(v, t)   # air drag shortens the flight
	return {"x": x + vx / v * d, "z": z + vz / v * d, "t": t}


## Fly a ball from a state until it reaches the sand, frame by frame with
## the physics of step() and the wind as it will blow (sampled like the game
## loop does: frame k feels the wind at time t0 + k·dt, where the ball was at
## the start of the frame). Returns {x, z, t} at the end of the frame in
## which the ball touches the sand: where step() declares it landed.
## No wind (null): still air.
static func simulate_landing(px: float, py: float, pz: float, pvx: float, pvy: float, pvz: float,
		wind: Wind, t0: float, dt := 1.0 / 60.0) -> Dictionary:
	var t := 0.0
	for k in 1200:
		var wx := 0.0
		var wz := 0.0
		if wind:
			var w := wind.velocity_at(px, pz, t0 + (k + 1) * dt)
			wx = w["x"]
			wz = w["z"]
		var rx := pvx - wx
		var rz := pvz - wz
		var kd := minf(DRAG_MAX, DRAG_C * sqrt(rx * rx + rz * rz))
		pvx -= rx * kd * dt
		pvz -= rz * kd * dt
		pvy -= G * dt
		px += pvx * dt
		pz += pvz * dt
		py += pvy * dt
		t += dt
		if py <= 0.0:
			return {"x": px, "z": pz, "t": t}
	return {"x": px, "z": pz, "t": t}


## Advance the ball one frame.
## steer: aftertouch input, -1 left, 0 none, 1 right.
## wind_x / wind_z: the wind where the ball is (m/s); the air drag acts on
## the ball's speed relative to the air, so the wind carries it.
## Returns {net, landed}: net is "" (nothing), "tape" (clipped the band and
## stays live) or "body" (into the net); landed = touched the sand this frame
## (the ball is now dead).
func step(dt: float, court: Court, steer := 0.0, wind_x := 0.0, wind_z := 0.0) -> Dictionary:
	var ev := {"net": "", "landed": false}
	if not live:
		return ev
	if aftertouch > 0.0:
		aftertouch -= dt
		vx += steer * AFTERTOUCH_PUSH * dt
		spin_rate += steer * 30.0 * dt
	# spin: integrate rotation, bleed off slowly with the air
	spin += spin_rate * dt
	spin_rate -= spin_rate * 0.25 * dt
	# float-serve knuckle: a no-spin ball drifts unpredictably
	if wobble and sqrt(vx * vx + vz * vz) > 4.0:
		vx += _rnd(3.2) * dt
	# air drag on the speed relative to the air (in still air: the ball's own speed)
	var rx := vx - wind_x
	var rz := vz - wind_z
	var k := minf(DRAG_MAX, DRAG_C * sqrt(rx * rx + rz * rz))
	vx -= rx * k * dt
	vz -= rz * k * dt

	var prev_z := z
	vy -= G * dt
	x += vx * dt
	z += vz * dt
	y += vy * dt

	# clear the serve lock on any net-plane crossing (clean clears included:
	# net_cross_event returns null when the ball flies over the tape)
	var prev_rel := prev_z - court.center_z
	var cur_rel := z - court.center_z
	if serve_flight and prev_rel != 0.0 and signf(prev_rel) != signf(cur_rel):
		serve_flight = false

	var net_evt: Variant = Court.net_cross_event(prev_z, z, x, y, vy, dt, court)
	if net_evt and court.net:
		# the hit moves the cloth (before the ball loses its speed)
		court.net.impact(x - court.center_x, net_evt["h_at"], vx, vy, vz)
	if net_evt:
		if net_evt["tape_clip"]:
			# NET CORD: clipped the tape — the ball is LIVE (beach rule):
			# it bleeds speed, pops off the band and usually dribbles over
			vz *= 0.18 + rng.randf() * 0.3
			if rng.randf() < 0.25:
				vz *= -0.6   # sometimes it falls back
			vx *= 0.7
			vy = 1.2 + _rnd(1.2)
			spin_rate *= 0.4
			wobble = false
			ev["net"] = "tape"
		else:
			# into the body of the net (or outside the antennas): dies on the hitter's side
			var plane := court.net_plane_z(x, y)
			var rel := prev_z - plane
			z = plane + rel * 0.15 + signf(rel) * 0.12
			vz *= -0.25
			vx *= 0.5
			vy = minf(vy, 0.0)
			ev["net"] = "body"

	if y <= 0.0:
		y = 0.0
		live = false
		ev["landed"] = true
	return ev


## Store the current position for the trail ghosts.
func record_trail() -> void:
	hist.push_front({"x": x, "y": y, "z": z})
	if hist.size() > TRAIL_LEN:
		hist.pop_back()
