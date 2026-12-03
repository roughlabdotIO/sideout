extends TestCase
## Wind and its effect on the ball. The wind is new in the Godot version
## (no JS reference), so these tests check behaviour: still air is exactly
## the JS ball, the wind carries the ball downwind, the landing prediction
## is where the ball really lands, the aim compensation works.

const DT := 1.0 / 60.0

var court := Court.new(Consts.COURT_MAIN, "main")


## A wind with fixed values, for predictable checks.
func _wind(direction_deg: float, speed: float, gustiness := 0.0, veer := 0.0, wind_seed := 1) -> Wind:
	var w := Wind.new(wind_seed)
	w.direction_deg = direction_deg
	w.mean_speed = speed
	w.gustiness = gustiness
	w.veer_deg = veer
	return w


func _serve_ball() -> Ball:
	var b := Ball.new(1)
	b.x = 0.0
	b.y = 1.0
	b.z = 6.5
	return b


## Play a flight like the game loop does (wind first, then the ball) and
## return where it landed. `nets` collects the net events, if given.
func _fly(b: Ball, wind: Wind, nets := []) -> Dictionary:
	for i in 1200:
		if not b.live:
			break
		var w := {"x": 0.0, "z": 0.0}
		if wind:
			wind.step(DT)
			w = wind.velocity_at(b.x, b.z)
		var ev := b.step(DT, court, 0.0, w["x"], w["z"])
		if ev["net"] != "":
			nets.append(ev["net"])
	return {"x": b.x, "z": b.z}


func test_calm_wind_is_zero() -> void:
	for court_id in Consts.WIND_PROFILES:
		var w := Wind.for_court(court_id, "normal", 3)
		w.mean_speed = 0.0
		check(w.is_calm(), "%s: zero speed is calm" % court_id)
		var v := w.velocity_at(1.0, 2.0)
		check(v["x"] == 0.0 and v["z"] == 0.0, "%s: calm blows nothing" % court_id)


func test_still_air_flight_is_unchanged() -> void:
	# a calm Wind passed everywhere must give exactly the no-wind flight
	var a := _serve_ball()
	var b := _serve_ball()
	var calm := _wind(0.0, 0.0)
	a.launch(0.0, 6.5, 1.5, -5.0, 7.0, false)
	b.launch(0.0, 6.5, 1.5, -5.0, 7.0, false, 1.0, 0.0, calm, 1.0)
	var la := a.landing_point()
	var lb := b.landing_point(calm)
	check(la == lb, "calm prediction equals the analytic one")
	while a.live:
		a.step(DT, court)
		b.step(DT, court, 0.0, 0.0, 0.0)
		check(a.x == b.x and a.y == b.y and a.z == b.z and a.vx == b.vx and a.vz == b.vz, "identical frame")
		if not failures.is_empty():
			return


func test_crosswind_carries_ball_downwind() -> void:
	var still := _serve_ball()
	still.launch(0.0, 6.5, 0.0, -5.0, 7.0, false)
	var land_still := _fly(still, null)
	var b := _serve_ball()
	var wind := _wind(0.0, 6.0)   # toward +X
	b.launch(0.0, 6.5, 0.0, -5.0, 7.0, false, 1.0, 0.0, wind, 0.0)
	var land := _fly(b, wind)
	var drift: float = land["x"] - land_still["x"]
	check(drift > 0.3, "a 6 m/s crosswind moves the serve to +X (%.2f m)" % drift)
	check(drift < 2.5, "but not absurdly far (%.2f m)" % drift)


func test_headwind_shortens_tailwind_lengthens() -> void:
	# the serve flies toward −Z: wind toward −Z is a tailwind (90° = +Z is a headwind)
	var lands := {}
	for name in ["head", "tail"]:
		var b := _serve_ball()
		var wind := _wind(90.0 if name == "head" else -90.0, 5.0)
		b.launch(0.0, 6.5, 0.0, -5.0, 7.0, false, 1.0, 0.0, wind, 0.0)
		lands[name] = _fly(b, wind)["z"]
	check(lands["head"] > -5.0, "headwind: lands short of −5 (%.2f)" % lands["head"])
	check(lands["tail"] < -5.0, "tailwind: lands long, past −5 (%.2f)" % lands["tail"])


func test_prediction_is_where_it_lands() -> void:
	for s in 4:
		var wind := _wind(30.0 + s * 70.0, 6.0, 0.6, 20.0, s)
		wind.time = 3.7 * s
		var b := _serve_ball()
		b.launch(0.0, 6.5, -1.0, -4.0, 8.0 + s, false, 1.0, 0.0, wind, 0.0)
		var predicted := b.landing_point(wind)
		var nets := []
		var land := _fly(b, wind, nets)
		check(nets.is_empty(), "seed %d: the flight clears the net (the prediction leaves the net out)" % s)
		near(land["x"], predicted["x"], 1e-9, "seed %d landing x" % s)
		near(land["z"], predicted["z"], 1e-9, "seed %d landing z" % s)


func test_compensation_levels() -> void:
	# reference: where the same shot lands in still air
	var still := _serve_ball()
	still.launch(0.0, 6.5, 1.0, -5.0, 7.0, false)
	var target := _fly(still, null)
	var errs := {}
	for comp in [0.0, 0.5, 1.0]:
		var wind := _wind(10.0, 6.0, 0.4, 10.0, 9)
		var b := _serve_ball()
		b.launch(0.0, 6.5, 1.0, -5.0, 7.0, false, 1.0, 0.0, wind, comp)
		var land := _fly(b, wind)
		errs[comp] = Vector2(land["x"] - target["x"], land["z"] - target["z"]).length()
	check(errs[1.0] < 0.02, "full compensation lands where the shot lands in still air (off by %.3f m)" % errs[1.0])
	check(errs[0.0] > 0.3, "no compensation: the wind carries it off (%.2f m)" % errs[0.0])
	check(errs[0.5] < errs[0.0] and errs[0.5] > errs[1.0], "half compensation lands in between (%.2f m)" % errs[0.5])


func test_wind_is_deterministic_and_gusts_stay_positive() -> void:
	var a := Wind.for_court("side-left", "hard", 42)
	var b := Wind.for_court("side-left", "hard", 42)
	var sum := 0.0
	var n := 0
	for i in 3000:
		var t := i * 0.05
		var va := a.velocity_at(2.0, -3.0, t)
		var vb := b.velocity_at(2.0, -3.0, t)
		check(va == vb, "same s, same wind at t=%.2f" % t)
		var s := Vector2(va["x"], va["z"]).length()
		check(s >= 0.0, "gusts never reverse the wind")
		sum += s
		n += 1
		if failures.size() > 3:
			return
	var mean := sum / n
	near(mean, a.mean_speed, a.mean_speed * 0.15, "long-run mean speed")


func test_court_profiles_and_difficulty() -> void:
	for court_id in ["main", "side-left", "side-right"]:
		check(Consts.WIND_PROFILES.has(court_id), "%s has a wind profile" % court_id)
		var easy := Wind.for_court(court_id, "easy")
		var normal := Wind.for_court(court_id, "normal")
		var hard := Wind.for_court(court_id, "hard")
		check(easy.mean_speed < normal.mean_speed and normal.mean_speed < hard.mean_speed,
			"%s: difficulty raises the wind" % court_id)
		check(easy.gustiness <= normal.gustiness and normal.gustiness <= hard.gustiness,
			"%s: difficulty raises the gusts" % court_id)
