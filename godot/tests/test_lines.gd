extends TestCase
## The movable boundary lines and the in/out rule that reads them. New in
## the Godot version (no JS reference): checked on behaviour; a court without
## movable lines keeps the fixed JS lines (covered by test_court's golden cases).

const DT := 1.0 / 60.0
const S := CourtLines.Side


func _wind(direction_deg: float, speed: float, gustiness := 0.0) -> Wind:
	var w := Wind.new(3)
	w.direction_deg = direction_deg
	w.mean_speed = speed
	w.gustiness = gustiness
	return w


func _blow(lines: CourtLines, wind: Wind, secs: float) -> void:
	for i in int(secs * 60):
		if wind:
			wind.step(DT)
		lines.step(DT, wind)


func _court_with_lines() -> Court:
	var c := Court.new(Consts.COURT_MAIN, "main")
	c.lines = CourtLines.new(c.width, c.length)
	return c


func test_lines_at_rest_are_the_fixed_lines() -> void:
	var rigid := Court.new(Consts.COURT_MAIN, "main")
	var c := _court_with_lines()
	_blow(c.lines, null, 1.0)
	for p in [[0.0, 0.0], [4.15, 0.0], [4.16, 0.0], [-4.15, 8.15], [3.0, -8.16], [-4.2, 3.0], [0.0, 8.15]]:
		check(c.contains_local(p[0], p[1]) == rigid.contains_local(p[0], p[1]), "(%s, %s): same in/out as fixed lines" % p)


func test_light_wind_does_not_move_them() -> void:
	var l := CourtLines.new()
	_blow(l, _wind(0.0, 5.0), 4.0)
	for side in [S.LEFT, S.RIGHT, S.FAR, S.NEAR]:
		check(absf(l.offset_at(side, 0.0)) < 1e-9, "side %d: the sand holds the tape in a 5 m/s wind" % side)


func test_strong_crosswind_bows_the_sidelines() -> void:
	var l := CourtLines.new()
	_blow(l, _wind(0.0, 9.0), 4.0)   # toward +X
	var right_mid := l.offset_at(S.RIGHT, 0.0)
	var right_end := l.offset_at(S.RIGHT, 6.5)
	check(right_mid > 0.03 and right_mid < 0.15, "right sideline pushed outward (%.3f m)" % right_mid)
	check(right_end < right_mid and right_end > 0.0, "less near the corners (%.3f vs %.3f)" % [right_end, right_mid])
	check(l.offset_at(S.LEFT, 0.0) < -0.03, "left sideline pushed inward (%.3f m)" % l.offset_at(S.LEFT, 0.0))
	near(l.offset_at(S.RIGHT, -8.0), 0.0, 1e-12, "anchored corner")
	check(absf(l.offset_at(S.FAR, 0.0)) < 1e-9, "wind along the end lines does not slide them")


func test_lines_stay_moved_when_the_wind_drops() -> void:
	var l := CourtLines.new()
	_blow(l, _wind(0.0, 9.0), 4.0)
	var windy := l.offset_at(S.RIGHT, 0.0)
	_blow(l, null, 4.0)
	var after := l.offset_at(S.RIGHT, 0.0)
	check(after > windy * 0.5, "the sand keeps the tape where it ended up (%.3f of %.3f m)" % [after, windy])
	var lifted := false
	for line in l.lines:
		for h in line["h"]:
			lifted = lifted or h > 0.0
	check(not lifted, "with no wind the tapes lie flat")


func test_strong_wind_lifts_the_tapes() -> void:
	var l := CourtLines.new()
	var highest := 0.0
	var wind := _wind(0.0, 9.0)
	for i in 120:
		wind.step(DT)
		l.step(DT, wind)
		for line in l.lines:
			for h in line["h"]:
				highest = maxf(highest, h)
	check(highest > 0.01 and highest <= CourtLines.LIFT_MAX_H + 1e-9, "the tapes flutter (%.3f m)" % highest)


func test_kick_moves_a_line() -> void:
	var l := CourtLines.new()
	l.kick(4.0, 1.0, 3.0, 0.0)   # a foot dragging across the right sideline, outward
	_blow(l, null, 2.0)
	check(l.offset_at(S.RIGHT, 1.0) > 0.005, "the kicked tape moved out (%.4f m)" % l.offset_at(S.RIGHT, 1.0))
	check(absf(l.offset_at(S.LEFT, 1.0)) < 1e-9, "the other lines did not")


func test_in_out_follows_the_moved_line() -> void:
	var rigid := Court.new(Consts.COURT_MAIN, "main")
	var c := _court_with_lines()
	_blow(c.lines, _wind(0.0, 9.0), 4.0)
	var d := c.lines.offset_at(S.RIGHT, 0.0)
	var x := Consts.COURT_W / 2.0 + Consts.COURT_MARGIN + d * 0.5   # between the old and the new line
	check(not rigid.contains_local(x, 0.0), "out with the fixed line")
	check(c.contains_local(x, 0.0), "in: the right line has moved outward past it")
	var xl := -(Consts.COURT_W / 2.0 + Consts.COURT_MARGIN) + absf(c.lines.offset_at(S.LEFT, 0.0)) * 0.5
	check(rigid.contains_local(xl, 0.0), "in with the fixed line")
	check(not c.contains_local(xl, 0.0), "out: the left line has moved inward past it")
	check(Court.in_court(c.center_x + x, c.center_z, c), "in_court reads the lines too")


func test_cost_per_step() -> void:
	var l := CourtLines.new()
	var wind := _wind(30.0, 9.0, 0.5)
	var t0 := Time.get_ticks_usec()
	for i in 300:
		wind.step(DT)
		l.step(DT, wind)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 300.0
	check(ms < 1.0, "one step costs %.2f ms (budget 1 ms)" % ms)
