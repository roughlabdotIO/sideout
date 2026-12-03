extends TestCase
## The ball physics brought over from the Sideout prototype (new in the
## Godot version, no JS reference): gravity, ball mass, spin (Magnus),
## float, bounce and roll on the sand. Checked on behaviour; that the
## defaults still fly exactly the JS ball is test_ball.gd's job.

const DT := 1.0 / 60.0

var court := Court.new(Consts.COURT_MAIN, "main")


func _serve_ball(y := 1.0) -> Ball:
	var b := Ball.new(1)
	b.x = 0.0
	b.y = y
	b.z = 7.0
	b.rng.seed = 3
	return b


## Play a flight like the game loop does; returns where and when it landed
## and whether it met the net.
func _fly(b: Ball, wind: Wind = null) -> Dictionary:
	var t := 0.0
	var net := false
	for i in 1200:
		if not b.live:
			break
		var w := {"x": 0.0, "z": 0.0}
		if wind:
			wind.step(DT)
			w = wind.velocity_at(b.x, b.z)
		var ev := b.step(DT, court, 0.0, w["x"], w["z"])
		net = net or ev["net"] != ""
		t += DT
	return {"x": b.x, "z": b.z, "t": t, "net": net}


func _wind(direction_deg: float, speed: float, gustiness := 0.0, wind_seed := 1) -> Wind:
	var w := Wind.new(wind_seed)
	w.direction_deg = direction_deg
	w.mean_speed = speed
	w.gustiness = gustiness
	w.veer_deg = 10.0
	return w


func test_real_gravity_hangs_longer_and_still_lands_on_target() -> void:
	var lands := {}
	for mode in Consts.GRAVITY_ORDER:
		var b := _serve_ball()
		b.gravity = Consts.GRAVITY[mode]["g"]
		b.launch(0.0, 7.0, 1.0, -5.0, 8.0, false)
		lands[mode] = _fly(b)
		near(lands[mode]["x"], 1.0, 0.25, "%s gravity: lands on target x" % mode)
		near(lands[mode]["z"], -5.0, 0.35, "%s gravity: lands on target z" % mode)
	check(lands["real"]["t"] > lands["arcade"]["t"] * 1.3,
		"real gravity hangs longer (%.2f s vs %.2f s)" % [lands["real"]["t"], lands["arcade"]["t"]])


func test_topspin_dives_and_backspin_carries() -> void:
	var lands := {}
	for top in [-30.0, 0.0, 35.0]:
		var b := _serve_ball(2.6)
		b.launch(0.0, 7.0, 0.0, -6.0, 3.5, true, 1.0, 0.0, null, 0.0, top)
		lands[top] = _fly(b)["z"]
	check(lands[35.0] > lands[0.0] + 0.5, "topspin dives: lands shorter (%.2f vs %.2f)" % [lands[35.0], lands[0.0]])
	check(lands[-30.0] < lands[0.0] - 0.5, "backspin carries: lands longer (%.2f vs %.2f)" % [lands[-30.0], lands[0.0]])


func test_sidespin_curves_to_its_side() -> void:
	var lands := {}
	for side in [-25.0, 25.0]:
		var b := _serve_ball()
		b.launch(0.0, 7.0, 0.0, -5.0, 8.0, false, 1.0, 0.0, null, 0.0, 0.0, side)
		lands[side] = _fly(b)["x"]
	# flying toward −z, the right of the flight is +x
	check(lands[25.0] > 0.4, "right sidespin curves right (x %.2f)" % lands[25.0])
	check(lands[-25.0] < -0.4, "left sidespin curves left (x %.2f)" % lands[-25.0])


func test_float_is_seeded_swerves_and_fades_with_spin() -> void:
	var paths := []
	for run in 2:
		var b := _serve_ball(2.3)
		b.launch(0.0, 7.0, 0.0, -5.0, 4.0, false, 1.0, 0.0, null, 0.0, 0.0, 0.0, true)
		var dev := 0.0
		while b.live:
			b.step(DT, court)
			dev = maxf(dev, absf(b.x))
		paths.append({"x": b.x, "z": b.z, "dev": dev})
	near(paths[0]["x"], paths[1]["x"], 1e-12, "same seed, same float")
	check(paths[0]["dev"] > 0.05, "the float swerves off the straight line (%.3f m)" % paths[0]["dev"])
	check(paths[0]["dev"] < 2.0, "the swerve stays playable (%.3f m)" % paths[0]["dev"])
	# the same float with a lot of spin hardly knuckles
	var devs := []
	for side in [0.0, 40.0]:
		var total := 0.0
		for s in 6:
			var b := _serve_ball(2.3)
			b.rng.seed = 100 + s
			b.launch(0.0, 7.0, 0.0, -5.0, 4.0, false, 1.0, 0.0, null, 0.0, 0.0, side, true)
			var ref := _serve_ball(2.3)
			ref.rng.seed = 100 + s
			ref.launch(0.0, 7.0, 0.0, -5.0, 4.0, false, 1.0, 0.0, null, 0.0, 0.0, side, false)
			var a := _fly(b)
			var c := _fly(ref)
			total += Vector2(a["x"] - c["x"], a["z"] - c["z"]).length()
		devs.append(total)
	check(devs[1] < devs[0] * 0.5, "spin damps the float (%.3f vs %.3f)" % [devs[1], devs[0]])


func test_lighter_ball_is_carried_further_by_the_wind() -> void:
	var drift := {}
	for i in Consts.BALLS.size():
		var b := _serve_ball()
		b.use_ball(i)
		var wind := _wind(0.0, 6.0)
		b.launch(0.0, 7.0, 0.0, -5.0, 7.0, false, 1.0, 0.0, wind, 0.0)
		drift[i] = _fly(b, wind)["x"]
	check(drift[0] > drift[1] and drift[1] > drift[2],
		"crosswind drift: light %.3f > medium %.3f > heavy %.3f" % [drift[0], drift[1], drift[2]])


func test_prediction_is_exact_with_everything_on() -> void:
	for s in 4:
		var b := _serve_ball(2.4)
		b.rng.seed = 40 + s
		b.gravity = Consts.GRAVITY["real"]["g"] if s % 2 else Ball.G
		b.use_ball(s % 3)
		var wind := _wind(30.0 + 70.0 * s, 5.0, 0.5, s)
		wind.time = 2.3 * s
		b.launch(0.0, 7.0, -1.0, -5.0, 5.0 + s, s == 1, 1.0, 0.0, wind, 0.0,
			[0.0, 30.0, 0.0, -20.0][s], [0.0, 10.0, 0.0, -15.0][s], s % 2 == 0)
		var predicted := b.landing_point(wind)
		var land := _fly(b, wind)
		check(not land["net"], "case %d clears the net" % s)
		near(land["x"], predicted["x"], 1e-9, "case %d landing x" % s)
		near(land["z"], predicted["z"], 1e-9, "case %d landing z" % s)


func test_full_compensation_lands_spin_and_float_on_target() -> void:
	var shots := [
		{"top": 35.0, "side": 0.0, "float": false, "y": 2.6, "vy": 4.0},
		{"top": 0.0, "side": 25.0, "float": false, "y": 1.0, "vy": 8.0},
		{"top": 0.0, "side": 0.0, "float": true, "y": 2.3, "vy": 4.5},
	]
	for i in shots.size():
		var sh: Dictionary = shots[i]
		var still := _serve_ball(sh["y"])
		still.launch(0.0, 7.0, 1.5, -5.0, sh["vy"], false)
		var goal := _fly(still)
		var b := _serve_ball(sh["y"])
		b.use_ball(0)
		var wind := _wind(60.0, 4.0, 0.3, i)
		b.launch(0.0, 7.0, 1.5, -5.0, sh["vy"], false, 1.0, 0.0, wind, 1.0, sh["top"], sh["side"], sh["float"])
		var land := _fly(b, wind)
		near(land["x"], goal["x"], 0.05, "shot %d compensated x" % i)
		near(land["z"], goal["z"], 0.05, "shot %d compensated z" % i)


func test_bounces_low_then_rolls_to_a_stop() -> void:
	var peaks := {}
	for i in [0, 1]:   # hard light ball, soft medium ball
		var b := _serve_ball()
		b.use_ball(i)
		b.launch(0.0, 7.0, 0.0, -5.0, 7.0, false)
		_fly(b)
		check(b.rolling, "ball %d: still moving after the first touch" % i)
		var landed_z := b.z
		var peak := 0.0
		var landings := 0
		for f in 600:
			var ev := b.step(DT, court)
			landings += 1 if ev["landed"] else 0
			peak = maxf(peak, b.y)
			if not b.rolling:
				break
		check(landings == 0, "ball %d: the first touch is reported once" % i)
		check(not b.rolling, "ball %d: comes to rest" % i)
		check(peak > 0.03 and peak < 0.6, "ball %d: a low bounce (%.2f m)" % [i, peak])
		check(b.z < landed_z, "ball %d: rolls on in its direction" % i)
		check(b.z > landed_z - 4.0, "ball %d: the sand stops it soon (%.2f m)" % [i, landed_z - b.z])
		peaks[i] = peak
	check(peaks[1] < peaks[0], "the softer ball bounces less (%.2f vs %.2f)" % [peaks[1], peaks[0]])
