class_name Ball
extends RefCounted
## BALL — state and flight physics. Port of js/logic/ball.js, plus the ball
## physics of the Sideout prototype (../../Sideout/Ball.js): adjustable
## gravity, ball mass, spin that curves the flight (Magnus), the knuckling
## float, and the bounce and roll on the sand.
## Knows nothing about score, sound or input: step() reports what happened
## and the game decides points, whistles and sand puffs.
## State is kept in float scalars (64-bit), not Vector3 (32-bit), so the
## numbers match the JS version exactly (see tests/test_ball.gd). With the
## defaults (arcade gravity, the reference ball, no spin vector, no float)
## the flight is the JS one to the last digit.

## Gravity of the JS game (m/s²): lower = longer hang, slower game. The
## ball's own `gravity` starts here; Consts.GRAVITY lists the modes.
const G := 16.0

## Positions kept for the trail ghosts (most recent first).
const TRAIL_LEN := 14

## Lateral push per second while aftertouch is active.
const AFTERTOUCH_PUSH := 10.0

## Air drag on the horizontal speed: dv/dt = −DRAG_C·|v|·v (capped).
## Over a flight of t seconds a ball starting at speed v covers
## ln(1 + DRAG_C·v·t) / DRAG_C, which launches and predictions account for.
## For the reference ball; a lighter one feels it more (× REF_MASS / mass).
const DRAG_C := 0.022
const DRAG_MAX := 0.9

## Incoming horizontal speed that counts as a hard-driven ball (dig / trail / hot ring).
const HARD_BALL_SPEED := 7.2

## SPIN (Magnus effect), from Sideout: a real force, a = k·(ω × v), with ω
## the spin (rad/s) and v the speed through the air. Topspin pulls the ball
## down (it dives), sidespin curves it. Fades as the spin bleeds off.
## Sideout's 0.0028 barely showed at its spin rates; this is tuned so a
## 35 rad/s topspin serve at ~15 m/s dives with ~4 m/s².
const MAGNUS_K := 0.008
## Share of the spin the air takes away per second.
const SPIN_DECAY := 0.25

## FLOAT (no-spin knuckling), from Sideout: a sideways push toward a
## direction (perpendicular to the flight) that jumps to a new random one
## every FLOAT_MIN..MAX_INTERVAL seconds: sudden swerves, not a tremor.
## Strength grows with speed and fades with spin (a spinning ball does not
## knuckle): halved at SPIN_SUPPRESS rad/s. The directions come from the
## ball's own float_rng, seeded at the hit, so the game can foresee them.
const FLOAT_K := 0.18
const FLOAT_MIN_INTERVAL := 0.15
const FLOAT_MAX_INTERVAL := 0.32
const SPIN_SUPPRESS := 3.0

## SAND: after the first touch (which decides the point) the ball bounces
## a little and rolls to a stop. Bounce = SAND_RESTITUTION − softness ·
## SAND_SOFTNESS_LOSS of the falling speed (a soft ball gives more and
## bounces less); every bounce keeps SAND_FRICTION of the horizontal speed.
const SAND_RESTITUTION := 0.36
const SAND_SOFTNESS_LOSS := 0.12
const SAND_FRICTION := 0.45
## Falling speed below which the ball stops bouncing and rolls.
const BOUNCE_MIN_VY := 0.6
## Rolling on sand: deceleration (m/s²) and the speed at which it stops.
const ROLL_DECEL := 12.0
const REST_SPEED := 0.05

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

# spin (visual, as in the JS)
var spin := 0.0
var spin_rate := 0.0
## Seconds left in which the human can curve the ball sideways.
var aftertouch := 0.0
## Contact squash time right after a hit (visual).
var squash_t := 0.0
## Recent positions for the trail ghosts: [{x, y, z}], most recent first.
var hist: Array[Dictionary] = []

## Source of the ball's random behaviour (spin, net cord; it seeds float_rng).
var rng := RandomNumberGenerator.new()

## Gravity this ball falls with (m/s²): G (arcade) or Consts.GRAVITY's real one.
var gravity := G
## Which of Consts.BALLS this is, its mass (kg) and softness (0..1).
var ball_index := Consts.BALL_DEFAULT
var mass: float = Consts.BALLS[Consts.BALL_DEFAULT]["mass"]
var softness: float = Consts.BALLS[Consts.BALL_DEFAULT]["softness"]
## Spin as an angular velocity (rad/s, world axes): drives the Magnus curve.
## Zero unless a shot sets it (launch's topspin / sidespin).
var omega_x := 0.0
var omega_y := 0.0
var omega_z := 0.0
## Float: the ball knuckles (launch's floater). Its swerves come from
## float_rng, seeded at the hit, so landing_point can replay them.
var floating := false
var float_rng := RandomNumberGenerator.new()
var _float_t := 0.0
var _float_dx := 0.0
var _float_dy := 0.0
var _float_dz := 0.0
## After the first touch on the sand: still bouncing or rolling (dead ball).
var rolling := false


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
	rolling = false
	serve_flight = false
	aftertouch = 0.0
	squash_t = 0.0
	floating = false
	omega_x = 0.0
	omega_y = 0.0
	omega_z = 0.0
	hist.clear()


## Switch to ball i of Consts.BALLS.
func use_ball(i: int) -> void:
	ball_index = posmod(i, Consts.BALLS.size())
	mass = Consts.BALLS[ball_index]["mass"]
	softness = Consts.BALLS[ball_index]["softness"]


## Launch the ball from (px, pz) so it lands on (tx, tz) after rising at vy_up.
## hard: spike / hard-driven ball (more spin)
## power: scales the horizontal speed (<1 falls short)
## inherit: 0..1 share of the incoming velocity kept (sloppy touches)
## compensation: how much of what bends the flight the shot corrects for
## (the wind, the spin curve, the float, a ball lighter or heavier than the
## reference), 0 = none (it lands where the air takes it), 1 = full (it
## lands where the same shot would in still air); the shots set it from
## the touch quality.
## topspin: rad/s, > 0 dives (< 0 backspin floats longer)
## sidespin: rad/s, > 0 curves to the right of the flight, < 0 to the left
## floater: no-spin knuckling ball (float serve)
func launch(px: float, pz: float, tx: float, tz: float, vy_up: float, hard: bool,
		power := 1.0, inherit := 0.0, wind: Wind = null, compensation := 1.0,
		topspin := 0.0, sidespin := 0.0, floater := false) -> void:
	floating = floater
	if floater:
		float_rng.seed = rng.randi()
		_float_t = 0.0
	var windy := wind != null and not wind.is_calm()
	var bent := windy or floater or topspin != 0.0 or sidespin != 0.0 \
			or mass != Consts.BALL_REF_MASS
	if bent and compensation > 0.0:
		var aim := _aim_compensated(px, pz, tx, tz, vy_up, power, inherit, wind, topspin, sidespin)
		tx += (aim["x"] - tx) * compensation
		tz += (aim["z"] - tz) * compensation
	var v := _launch_velocity(px, pz, tx, tz, vy_up, power, inherit)
	vx = v["x"]
	vz = v["z"]
	vy = vy_up
	live = true
	rolling = false
	_set_spin(topspin, sidespin)
	# spin: spikes rip, soft touches roll; sign follows the lateral direction
	var sgn := signf(vx) if vx != 0.0 else (1.0 if rng.randf() < 0.5 else -1.0)
	spin_rate = (12.0 if hard else 5.0) * sgn * (0.7 + rng.randf() * 0.5)
	if floater:
		spin_rate = 1.2 * sgn   # barely turning
	squash_t = 0.09


## Horizontal launch velocity {x, z} that lands on (tx, tz) in still air.
func _launch_velocity(px: float, pz: float, tx: float, tz: float, vy_up: float,
		power: float, inherit: float) -> Dictionary:
	var y0 := maxf(y, 0.2)
	var t := (vy_up + sqrt(vy_up * vy_up + 2.0 * gravity * y0)) / gravity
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


## Where to aim so that, with the wind, the spin, the float and this ball's
## mass, the ball lands where the same shot would land in still air with
## the reference ball: shift the aim against the error and repeat,
## measuring each time with the same flight the ball will really fly.
func _aim_compensated(px: float, pz: float, tx: float, tz: float, vy_up: float,
		power: float, inherit: float, wind: Wind, topspin: float, sidespin: float) -> Dictionary:
	var v := _launch_velocity(px, pz, tx, tz, vy_up, power, inherit)
	var goal := _flight_from(v["x"], vy_up, v["z"], true, null, 0.0, 0.0)
	var ax := tx
	var az := tz
	for i in 12:
		v = _launch_velocity(px, pz, ax, az, vy_up, power, inherit)
		var real := _flight_from(v["x"], vy_up, v["z"], false, wind, topspin, sidespin)
		var ex: float = real["x"] - goal["x"]
		var ez: float = real["z"] - goal["z"]
		if absf(ex) < 0.005 and absf(ez) < 0.005:
			break
		ax -= ex
		az -= ez
	return {"x": ax, "z": az}


## Where a launch from the current position with this velocity reaches the
## sand. plain: the pure shot (still air, reference ball, no spin, no
## float), otherwise the real one (this ball, the wind, the given spin and
## the float as seeded now).
func _flight_from(pvx: float, pvy: float, pvz: float, plain: bool, wind: Wind,
		topspin: float, sidespin: float) -> Dictionary:
	var b := _copy()
	b.vx = pvx
	b.vy = pvy
	b.vz = pvz
	if plain:
		b.mass = Consts.BALL_REF_MASS
		b.floating = false
		b._set_spin(0.0, 0.0)
	else:
		b._set_spin(topspin, sidespin)
	return b._fly_to_sand(wind, wind.time if wind else 0.0, 1.0 / 60.0)


## Spin vector from a shot's topspin and sidespin, given the flight direction.
## Topspin turns about the horizontal axis across the flight (up × v), so
## ω × v points down; sidespin about the vertical, so it curves the flight.
func _set_spin(topspin: float, sidespin: float) -> void:
	var h := sqrt(vx * vx + vz * vz)
	omega_x = 0.0
	omega_z = 0.0
	if h > 1e-6 and topspin != 0.0:
		omega_x = topspin * vz / h
		omega_z = -topspin * vx / h
	omega_y = -sidespin


## Float serve: from now on the ball knuckles (for a ball already in the
## air; a shot passes `floater` to launch so its aim knows).
func make_float() -> void:
	spin_rate = 1.2 * (1.0 if rng.randf() < 0.5 else -1.0)
	floating = true
	float_rng.seed = rng.randi()
	_float_t = 0.0


## True when only gravity and still-air drag move the ball: the landing
## can be worked out with a formula.
func _plain_flight() -> bool:
	return not floating and omega_x == 0.0 and omega_y == 0.0 and omega_z == 0.0 \
			and mass == Consts.BALL_REF_MASS


## Where and in how many seconds the ball reaches the sand: {x, z, t}.
## When anything but gravity and still air moves it (wind, spin, float, a
## non-reference ball) the flight is simulated frame by frame (dt) with the
## same physics as step(), so the prediction is exact; aftertouch and the
## net are left out (nobody can foresee them).
func landing_point(wind: Wind = null, dt := 1.0 / 60.0) -> Dictionary:
	if not live:
		return {"x": x, "z": z, "t": 0.0}
	var windy := wind != null and not wind.is_calm()
	if windy or not _plain_flight():
		return _copy()._fly_to_sand(wind if windy else null, wind.time if windy else 0.0, dt)
	var a := -0.5 * gravity
	var b := vy
	var c := y
	var disc := b * b - 4.0 * a * c
	var t := (-b - sqrt(maxf(disc, 0.0))) / (2.0 * a)
	var v := sqrt(vx * vx + vz * vz)
	if v < 1e-6:
		return {"x": x, "z": z, "t": t}
	var d := drag_distance(v, t)   # air drag shortens the flight
	return {"x": x + vx / v * d, "z": z + vz / v * d, "t": t}


## Height at which the ball, flying on as it is now (wind, spin and float
## included), crosses the plane z = plane_z; NAN if it reaches the sand
## first. The net is left out: this is how a server checks the arc clears it.
func height_crossing(plane_z: float, wind: Wind = null, dt := 1.0 / 60.0) -> float:
	if not live:
		return NAN
	var b := _copy()
	var t0 := wind.time if wind else 0.0
	for k in 1200:
		var wx := 0.0
		var wz := 0.0
		if wind:
			var w := wind.velocity_at(b.x, b.z, t0 + (k + 1) * dt)
			wx = w["x"]
			wz = w["z"]
		var pz := b.z
		var py := b.y
		b._air_step(dt, wx, wz)
		if b.y <= 0.0:
			return NAN
		if signf(pz - plane_z) != signf(b.z - plane_z):
			var f := (plane_z - pz) / (b.z - pz)
			return py + (b.y - py) * f
	return NAN


## A copy of the flight state, to fly ahead without touching this ball.
func _copy() -> Ball:
	var b := Ball.new(last_side)
	b.x = x
	b.y = y
	b.z = z
	b.vx = vx
	b.vy = vy
	b.vz = vz
	b.live = true
	b.gravity = gravity
	b.mass = mass
	b.softness = softness
	b.omega_x = omega_x
	b.omega_y = omega_y
	b.omega_z = omega_z
	b.floating = floating
	b.float_rng.seed = float_rng.seed
	b.float_rng.state = float_rng.state
	b._float_t = _float_t
	b._float_dx = _float_dx
	b._float_dy = _float_dy
	b._float_dz = _float_dz
	return b


## Fly this ball until it reaches the sand, frame by frame with the air
## physics of step() and the wind as it will blow (sampled like the game
## loop does: frame k feels the wind at time t0 + k·dt, where the ball was at
## the start of the frame). Returns {x, z, t} at the end of the frame in
## which the ball touches the sand: where step() declares it landed.
## No wind (null): still air.
func _fly_to_sand(wind: Wind, t0: float, dt: float) -> Dictionary:
	var t := 0.0
	for k in 1200:
		var wx := 0.0
		var wz := 0.0
		if wind:
			var w := wind.velocity_at(x, z, t0 + (k + 1) * dt)
			wx = w["x"]
			wz = w["z"]
		_air_step(dt, wx, wz)
		t += dt
		if y <= 0.0:
			break
	return {"x": x, "z": z, "t": t}


## One frame of flight through the air: float, spin curve, drag on the
## speed relative to the air, gravity. The same for the game and for the
## predictions. Without float and spin, and with the reference ball, it is
## the JS flight to the last digit (same operations in the same order).
func _air_step(dt: float, wind_x: float, wind_z: float) -> void:
	var air := Consts.BALL_REF_MASS / mass   # a lighter ball is pushed more
	if floating:
		_float_push(dt, air, vx - wind_x, vz - wind_z)
	if omega_x != 0.0 or omega_y != 0.0 or omega_z != 0.0:
		_magnus(dt, air, vx - wind_x, vz - wind_z)
	# air drag on the speed relative to the air (in still air: the ball's own speed)
	var rx := vx - wind_x
	var rz := vz - wind_z
	var k := minf(DRAG_MAX, DRAG_C * air * sqrt(rx * rx + rz * rz))
	vx -= rx * k * dt
	vz -= rz * k * dt
	vy -= gravity * dt
	x += vx * dt
	z += vz * dt
	y += vy * dt


## Magnus: a = MAGNUS_K · (ω × v through the air); the spin bleeds off.
func _magnus(dt: float, air: float, rx: float, rz: float) -> void:
	var k := MAGNUS_K * air * dt
	var ax := omega_y * rz - omega_z * vy
	var ay := omega_z * rx - omega_x * rz
	var az := omega_x * vy - omega_y * rx
	vx += ax * k
	vy += ay * k
	vz += az * k
	var keep := 1.0 - SPIN_DECAY * dt
	omega_x *= keep
	omega_y *= keep
	omega_z *= keep


## Float: push toward the current swerve direction, which jumps to a new
## random one (across the flight) at random intervals.
func _float_push(dt: float, air: float, rx: float, rz: float) -> void:
	var speed := sqrt(rx * rx + vy * vy + rz * rz)
	_float_t -= dt
	if _float_t <= 0.0:
		_pick_float_direction(rx, rz, speed)
		_float_t = float_rng.randf_range(FLOAT_MIN_INTERVAL, FLOAT_MAX_INTERVAL)
	var w := sqrt(omega_x * omega_x + omega_y * omega_y + omega_z * omega_z)
	var a := FLOAT_K * speed * air / (1.0 + w / SPIN_SUPPRESS) * dt
	vx += _float_dx * a
	vy += _float_dy * a
	vz += _float_dz * a


## A random unit direction perpendicular to the flight (rx, vy, rz).
func _pick_float_direction(rx: float, rz: float, speed: float) -> void:
	var ux := rx / speed if speed > 1e-9 else 0.0
	var uy := vy / speed if speed > 1e-9 else 0.0
	var uz := rz / speed if speed > 1e-9 else 0.0
	var px := float_rng.randf() - 0.5
	var py := float_rng.randf() - 0.5
	var pz := float_rng.randf() - 0.5
	var dot := px * ux + py * uy + pz * uz
	px -= dot * ux
	py -= dot * uy
	pz -= dot * uz
	var l := sqrt(px * px + py * py + pz * pz)
	if l < 1e-9:
		_float_dx = 1.0
		_float_dy = 0.0
		_float_dz = 0.0
		return
	_float_dx = px / l
	_float_dy = py / l
	_float_dz = pz / l


## Advance the ball one frame.
## steer: aftertouch input, -1 left, 0 none, 1 right.
## wind_x / wind_z: the wind where the ball is (m/s); the air drag acts on
## the ball's speed relative to the air, so the wind carries it.
## Returns {net, landed}: net is "" (nothing), "tape" (clipped the band and
## stays live) or "body" (into the net); landed = touched the sand this frame
## (the ball is now dead: it goes on bouncing and rolling, see `rolling`).
func step(dt: float, court: Court, steer := 0.0, wind_x := 0.0, wind_z := 0.0) -> Dictionary:
	var ev := {"net": "", "landed": false}
	if not live:
		if rolling:
			_sand_step(dt, wind_x, wind_z)
		return ev
	if aftertouch > 0.0:
		aftertouch -= dt
		vx += steer * AFTERTOUCH_PUSH * dt
		spin_rate += steer * 30.0 * dt
	# spin: integrate rotation, bleed off slowly with the air
	spin += spin_rate * dt
	spin_rate -= spin_rate * 0.25 * dt
	var prev_z := z
	_air_step(dt, wind_x, wind_z)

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
			floating = false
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
		rolling = true
		ev["landed"] = true
	return ev


## Dead ball on the sand: bounces (less and less) and rolls to a stop.
func _sand_step(dt: float, wind_x: float, wind_z: float) -> void:
	if y <= 0.0 and vy <= 0.0:
		y = 0.0
		if -vy > BOUNCE_MIN_VY:
			vy = -vy * (SAND_RESTITUTION - SAND_SOFTNESS_LOSS * softness)
			vx *= SAND_FRICTION
			vz *= SAND_FRICTION
			omega_x *= 0.5
			omega_y *= 0.5
			omega_z *= 0.5
			floating = false
		else:
			vy = 0.0
			_roll(dt)
			return
	_air_step(dt, wind_x, wind_z)
	if y < 0.0:
		y = 0.0


## Rolling in the sand until it stops.
func _roll(dt: float) -> void:
	var s := sqrt(vx * vx + vz * vz)
	if s <= REST_SPEED:
		vx = 0.0
		vz = 0.0
		omega_x = 0.0
		omega_y = 0.0
		omega_z = 0.0
		rolling = false
		return
	var keep := maxf(0.0, s - ROLL_DECEL * dt) / s
	vx *= keep
	vz *= keep
	x += vx * dt
	z += vz * dt


## Store the current position for the trail ghosts.
func record_trail() -> void:
	hist.push_front({"x": x, "y": y, "z": z})
	if hist.size() > TRAIL_LEN:
		hist.pop_back()
