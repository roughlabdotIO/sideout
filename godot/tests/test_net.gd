extends TestCase
## The net cloth and its effect on the rules. New in the Godot version (no JS
## reference): checked on behaviour, and a court without a cloth must keep
## the rigid JS net (that is covered by test_ball's golden net cases).

const DT := 1.0 / 60.0


func _wind(direction_deg: float, speed: float) -> Wind:
	var w := Wind.new(1)
	w.direction_deg = direction_deg
	w.mean_speed = speed
	return w


func _settle(net: NetCloth, wind: Wind = null, secs := 3.0) -> void:
	for i in int(secs * 60):
		if wind:
			wind.step(DT)
		net.step(DT, wind)


func _max_bulge(net: NetCloth) -> float:
	var m := 0.0
	for r in net.rows:
		for c in net.cols:
			m = maxf(m, absf(net.z[net.idx(c, r)]))
	return m


func test_taut_net_at_rest_is_straight() -> void:
	var net := NetCloth.new()
	_settle(net)
	check(_max_bulge(net) < 1e-9, "no wind, no hits: the net stays on its line")
	for x in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		near(net.top_y(x), Consts.NET_H, 0.006, "fully cranked tape at x=%s" % x)


func test_slack_tape_sags_in_the_middle() -> void:
	var net := NetCloth.new()
	net.top_tension = 0.3
	_settle(net)
	var mid := net.top_y(0.0)
	var edge := net.top_y(4.0)
	check(mid < Consts.NET_H - 0.1, "slack tape sags in the middle (%.3f)" % mid)
	check(edge > mid, "less near the poles (%.3f vs %.3f)" % [edge, mid])


func test_wind_across_bulges_the_net_downwind() -> void:
	var net := NetCloth.new()
	_settle(net, _wind(90.0, 6.0))   # toward +Z
	var mid := net.surface_z(0.0, Consts.NET_H - 0.5)
	var tape := net.surface_z(0.0, Consts.NET_H)
	check(mid > 0.05 and mid < 0.3, "6 m/s across: the netting bulges downwind (%.3f m)" % mid)
	check(tape > 0.0 and tape < mid, "the tape moves less than the netting (%.3f m)" % tape)
	var other := NetCloth.new()
	_settle(other, _wind(-90.0, 6.0))
	check(other.surface_z(0.0, Consts.NET_H - 0.5) < -0.05, "the other way: bulges toward −Z")


func test_wind_along_the_net_barely_moves_it() -> void:
	var net := NetCloth.new()
	_settle(net, _wind(0.0, 6.0))
	check(_max_bulge(net) < 0.005, "wind along the net slides through the mesh (%.4f m)" % _max_bulge(net))


func test_stronger_wind_bulges_more() -> void:
	var prev := 0.0
	for speed in [3.0, 6.0, 9.0]:
		var net := NetCloth.new()
		_settle(net, _wind(90.0, speed))
		var b := net.surface_z(0.0, Consts.NET_H - 0.5)
		check(b > prev, "%s m/s bulges more than the weaker wind (%.3f)" % [speed, b])
		prev = b


func test_hit_kicks_then_settles() -> void:
	var net := NetCloth.new()
	_settle(net, null, 1.0)
	net.impact(0.0, 1.8, 0.0, -2.0, -14.0)   # a spike into the net toward −Z
	var deepest := 0.0
	for i in 15:
		net.step(DT)
		deepest = minf(deepest, net.surface_z(0.0, 1.8))
	check(deepest < -0.04, "the hit pushes the net back (%.3f m)" % deepest)
	_settle(net, null, 1.5)
	check(absf(net.surface_z(0.0, 1.8)) < 0.005, "and it settles back")


func test_cost_per_step() -> void:
	var net := NetCloth.new()
	var wind := _wind(80.0, 6.0)
	var t0 := Time.get_ticks_usec()
	for i in 300:
		wind.step(DT)
		net.step(DT, wind)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 300.0
	check(ms < 1.5, "one step costs %.2f ms (budget 1.5 ms)" % ms)


# --- rules on the deformed net ---

func _court_with_net() -> Court:
	var c := Court.new(Consts.COURT_MAIN, "main")
	c.net = NetCloth.new(c.net_h, c.width)
	return c


func test_rest_cloth_rules_match_rigid_net() -> void:
	var rigid := Court.new(Consts.COURT_MAIN, "main")
	var cloth := _court_with_net()
	_settle(cloth.net)
	# well inside each outcome (the cloth's tape sits 4 mm low, so stay off the edges)
	for h in [2.5, 2.1, 1.5, 0.9]:
		var a: Variant = Court.net_cross_event(0.1, -0.1, 0.0, h, 0.0, DT, rigid)
		var b: Variant = Court.net_cross_event(0.1, -0.1, 0.0, h, 0.0, DT, cloth)
		check((a == null) == (b == null), "h=%s: same crossing outcome" % h)
		if a and b:
			check(a["tape_clip"] == b["tape_clip"] and a["blocked"] == b["blocked"], "h=%s: same kind of contact" % h)


func test_sagging_tape_lets_a_ball_clear() -> void:
	var rigid := Court.new(Consts.COURT_MAIN, "main")
	var c := _court_with_net()
	c.net.top_tension = 0.3
	_settle(c.net)
	var h := Consts.NET_H - 0.08   # would graze the tape of a rigid net
	var on_rigid: Variant = Court.net_cross_event(0.1, -0.1, 0.0, h, 0.0, DT, rigid)
	check(on_rigid != null and on_rigid["tape_clip"], "rigid net: the ball clips the tape")
	check(Court.net_cross_event(0.1, -0.1, 0.0, h, 0.0, DT, c) == null, "slack net: the same ball clears the sagging tape")


func test_bulged_net_moves_the_crossing() -> void:
	var c := _court_with_net()
	_settle(c.net, _wind(90.0, 8.0))
	var y := Consts.NET_H - 0.5
	var bulge := c.net_plane_z(0.0, y)
	check(bulge > 0.1, "the net bulges toward +Z (%.3f m)" % bulge)
	# a ball going −Z near the net line has not reached the bulged net yet...
	check(Court.net_cross_event(0.03, -0.03, 0.0, y, 0.0, DT, c) == null, "no contact at the old net line")
	# ...it meets it where it really is
	var ev: Variant = Court.net_cross_event(bulge + 0.03, bulge - 0.03, 0.0, y, 0.0, DT, c)
	check(ev != null and not ev["tape_clip"], "contact with the bulged netting")


func test_ball_into_the_net_kicks_it() -> void:
	var c := _court_with_net()
	_settle(c.net, null, 0.5)
	var b := Ball.new(1)
	b.x = 0.5
	b.y = 1.6
	b.z = 0.15
	b.vx = 0.0
	b.vy = 0.0
	b.vz = -12.0
	b.live = true
	var ev := b.step(DT, c)
	check(ev["net"] == "body", "the ball goes into the net")
	var moved := 0.0
	for i in 6:
		c.net.step(DT)
		moved = minf(moved, c.net.surface_z(0.5, 1.6))
	check(moved < -0.02, "and pushes it back (%.3f m)" % moved)
