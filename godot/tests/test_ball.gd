extends TestCase
## Ball physics against the JS version: tests/golden/ball.json is written by
## tools/golden/ball.mjs from js/logic/ball.js and js/logic/court.js.

const GOLDEN := "res://tests/golden/ball.json"
const TOL := 1e-9

var g: Dictionary
var courts := {}


func _init() -> void:
	g = load_json(GOLDEN)
	var main := Court.new(Consts.COURT_MAIN, "main")
	courts["main"] = main
	courts["side"] = Court.new(Consts.COURT_SIDE, "side-right", Consts.side_court_center_x(1, main))


func _ball_at(s: Dictionary) -> Ball:
	var b := Ball.new(1)
	b.x = s.get("x", 0.0)
	b.y = s.get("y", 1.0)
	b.z = s.get("z", 0.0)
	b.vx = s.get("vx", 0.0)
	b.vy = s.get("vy", 0.0)
	b.vz = s.get("vz", 0.0)
	b.live = true
	return b


func test_courts_match_js() -> void:
	for key in courts:
		near(courts[key].center_x, g["courts"][key]["centerX"], TOL, "%s center_x" % key)
		near(courts[key].center_z, g["courts"][key]["centerZ"], TOL, "%s center_z" % key)


func test_landing_point() -> void:
	for i in g["landing"].size():
		var c: Dictionary = g["landing"][i]
		var lp := _ball_at(c["ball"]).landing_point()
		for k in ["x", "z", "t"]:
			near(lp[k], c["expect"][k], TOL, "landing[%d].%s" % [i, k])


func test_launch() -> void:
	for i in g["launch"].size():
		var c: Dictionary = g["launch"][i]
		var b := _ball_at(c["ball"])
		b.launch(c["px"], c["pz"], c["tx"], c["tz"], c["vyUp"], c["hard"], c["power"], c["inherit"])
		check(b.live, "launch[%d] leaves the ball live" % i)
		for k in ["vx", "vy", "vz"]:
			near(b.get(k), c["expect"][k], TOL, "launch[%d].%s" % [i, k])


func test_flights_frame_by_frame() -> void:
	var dt: float = g["dt"]
	for f: Dictionary in g["flights"]:
		var name: String = f["name"]
		var court: Court = courts[f["court"]]
		var shot: Dictionary = f["shot"]
		var b := _ball_at(f["start"])
		b.launch(shot["px"], shot["pz"], shot["tx"], shot["tz"], shot["vyUp"], false, shot.get("power", 1.0), 0.0)
		b.aftertouch = f["aftertouch"]
		var lp := b.landing_point()
		for k in ["x", "z", "t"]:
			near(lp[k], f["predicted"][k], TOL, "%s predicted.%s" % [name, k])

		var frames: Array = f["frames"]
		var n := 0
		while b.live and n < 900:
			var ev := b.step(dt, court, f["steer"])
			if n >= frames.size():
				failures.append("%s: still flying after the JS ball landed (%d frames)" % [name, frames.size()])
				break
			var fr: Dictionary = frames[n]
			var s: Array = fr["s"]
			var got := [b.x, b.y, b.z, b.vx, b.vy, b.vz]
			var names := ["x", "y", "z", "vx", "vy", "vz"]
			for j in 6:
				near(got[j], s[j], TOL, "%s frame %d %s" % [name, n, names[j]])
			var want_net: String = fr["net"] if fr["net"] != null else ""
			check(ev["net"] == want_net, "%s frame %d net: got '%s', expected '%s'" % [name, n, ev["net"], want_net])
			check(ev["landed"] == fr["landed"], "%s frame %d landed: got %s" % [name, n, ev["landed"]])
			n += 1
			if not failures.is_empty():
				return   # the first divergence is what matters
		check(n == frames.size(), "%s: landed after %d frames, JS after %d" % [name, n, frames.size()])


func test_net_cross_event() -> void:
	for i in g["netCross"].size():
		var c: Dictionary = g["netCross"][i]
		var a: Dictionary = c["args"]
		var got: Variant = Court.net_cross_event(a["prevZ"], a["z"], a["x"], a["y"], a["vy"], a["dt"], courts[a["court"]])
		var want: Variant = c["expect"]
		if want == null:
			check(got == null, "netCross[%d]: expected no event, got %s" % [i, got])
			continue
		if got == null:
			failures.append("netCross[%d]: expected %s, got no event" % [i, want])
			continue
		near(got["h_at"], want["hAt"], TOL, "netCross[%d].h_at" % i)
		check(got["blocked"] == want["blocked"], "netCross[%d].blocked" % i)
		check(got["tape_clip"] == want.get("tapeClip", false), "netCross[%d].tape_clip" % i)


# --- behaviour that uses randomness: checked by its bounds, not by golden numbers ---

func test_tape_clip_keeps_ball_live() -> void:
	var court: Court = courts["main"]
	for seed in 20:
		var b := _ball_at({"x": 0.0, "y": 2.12, "z": 0.05, "vx": 0.0, "vy": 0.0, "vz": -6.0})
		b.rng.seed = seed
		var ev := b.step(1.0 / 60.0, court)
		check(ev["net"] == "tape", "seed %d: tape clip expected, got '%s'" % [seed, ev["net"]])
		check(b.live, "seed %d: the ball stays live after a net cord" % seed)
		check(b.vy >= 0.0 and b.vy <= 2.4, "seed %d: pops off the band (vy %.2f)" % [seed, b.vy])
		check(absf(b.vz) <= 6.0 * 0.48 + 1e-9, "seed %d: bleeds speed (vz %.2f)" % [seed, b.vz])


func test_float_serve_wobbles_sideways() -> void:
	var b := _ball_at({"y": 1.0, "z": 6.5})
	b.rng.seed = 7
	b.launch(0.0, 6.5, 0.0, -5.0, 7.0, false)
	b.make_float()
	var drift := 0.0
	while b.live:
		b.step(1.0 / 60.0, courts["main"])
		drift = maxf(drift, absf(b.x))
	check(drift > 1e-4, "a float serve drifts off its straight line")
	check(drift < 1.5, "the drift stays small (%.3f m)" % drift)


func test_trail_keeps_last_positions() -> void:
	var b := _ball_at({})
	for i in Ball.TRAIL_LEN + 5:
		b.x = float(i)
		b.record_trail()
	check(b.hist.size() == Ball.TRAIL_LEN, "trail length capped")
	check(b.hist[0]["x"] == float(Ball.TRAIL_LEN + 4), "most recent first")
