class_name CourtLines
extends RefCounted
## COURT LINES — the four boundary tapes lying on the sand, which the wind
## (and, later, the players' feet) can move. New in the Godot version.
##
## A beach line is a flat tape anchored only at the corners: its tension
## pulls it straight, the sand's friction holds it where it is. Each line is
## a chain of nodes (one per meter) that move sideways (d, outward from the
## court positive) and lift off the sand (h, visual flutter):
## - below LIFT_START of wind the tape stays flat and friction holds it;
## - above, the tape lifts and flutters, friction drops and the wind across
##   it slides it sideways, bowing most in the middle, away from the anchors;
## - when the wind drops, friction keeps it where it ended up: over a match
##   the lines can really move.
## The rules read the lines where they are: Court.contains_local widens or
## narrows the court by the line's offset at that point.
##
## Coordinates are court-local (x across, z along the court, y up).

enum Side { LEFT, RIGHT, FAR, NEAR }

## Wind speed at which a tape starts to lift, and at which it is fully lifted (m/s).
const LIFT_START := 4.0
const LIFT_FULL := 9.0
## Highest flutter of a lifted tape (m, visual).
const LIFT_MAX_H := 0.035
## Tension pulling a line straight between its anchors (1/s²).
const K_TENSION := 600.0
## Sideways push of the wind across a lifted tape: per (m/s)².
const WIND_K := 0.02
## Sand friction: the push (m/s²) a flat tape needs before it slides, and
## the share of it that still brakes a sliding tape. A lifted tape barely
## touches the sand, so both fade as it lifts.
const STATIC_FRICTION := 1.5
const KINETIC_SHARE := 0.7
const DAMPING := 8.0
## Share of a kick's speed passed to the tape.
const KICK_K := 0.6

## Per line: {side, seg, length, d, v, h} with node arrays of seg + 1.
var lines: Array[Dictionary] = []
var half_w: float
var half_l: float
## Seconds of simulated time (for the flutter).
var time := 0.0
## Bumped at every step(): the view redraws only when it changes.
var version := 0


func _init(width := Consts.COURT_W, length := Consts.COURT_L) -> void:
	half_w = width / 2.0
	half_l = length / 2.0
	for side in [Side.LEFT, Side.RIGHT, Side.FAR, Side.NEAR]:
		var along := length if side == Side.LEFT or side == Side.RIGHT else width
		var seg := roundi(along / Consts.GRID_CELL)
		var line := {"side": side, "seg": seg, "length": along}
		for k in ["d", "v", "h"]:
			var arr := PackedFloat64Array()
			arr.resize(seg + 1)
			arr.fill(0.0)
			line[k] = arr
		lines.append(line)


## Outward normal of a line: {x, z}.
static func normal(side: int) -> Dictionary:
	match side:
		Side.LEFT:
			return {"x": -1.0, "z": 0.0}
		Side.RIGHT:
			return {"x": 1.0, "z": 0.0}
		Side.FAR:
			return {"x": 0.0, "z": -1.0}
	return {"x": 0.0, "z": 1.0}


## Rest position of node i of a line (court-local): {x, z}.
func rest_point(line: Dictionary, i: int) -> Dictionary:
	var t: float = -line["length"] / 2.0 + line["length"] * float(i) / line["seg"]
	match int(line["side"]):
		Side.LEFT:
			return {"x": -half_w, "z": t}
		Side.RIGHT:
			return {"x": half_w, "z": t}
		Side.FAR:
			return {"x": t, "z": -half_l}
	return {"x": t, "z": half_l}


## Live position of node i: {x, z, h}.
func point(line: Dictionary, i: int) -> Dictionary:
	var p := rest_point(line, i)
	var n := normal(line["side"])
	var d: float = line["d"][i]
	return {"x": p["x"] + n["x"] * d, "z": p["z"] + n["z"] * d, "h": line["h"][i]}


func get_line(side: int) -> Dictionary:
	return lines[side]


## How far the line has moved outward (m) at position t along it (z for the
## side lines, x for the end lines; court-local), interpolated between nodes.
func offset_at(side: int, t: float) -> float:
	var line := lines[side]
	var seg: int = line["seg"]
	var u := clampf((t + line["length"] / 2.0) / line["length"] * seg, 0.0, seg)
	var i := mini(int(u), seg - 1)
	var d: PackedFloat64Array = line["d"]
	return lerpf(d[i], d[i + 1], u - i)


## Advance the lines one frame. wind: the court's wind (null = still air);
## (cx, cz): the court center, to read the wind where each node is.
func step(dt: float, wind: Wind = null, cx := 0.0, cz := 0.0) -> void:
	time += dt
	var windy := wind != null and not wind.is_calm()
	for line in lines:
		var seg: int = line["seg"]
		var d: PackedFloat64Array = line["d"]
		var v: PackedFloat64Array = line["v"]
		var h: PackedFloat64Array = line["h"]
		var n := normal(line["side"])
		var acc := PackedFloat64Array()
		acc.resize(seg + 1)
		acc.fill(0.0)
		var fric := PackedFloat64Array()
		fric.resize(seg + 1)
		fric.fill(STATIC_FRICTION)
		for i in range(1, seg):   # the corner nodes are anchored
			var lift := 0.0
			var push := 0.0
			if windy:
				var p := rest_point(line, i)
				var w := wind.velocity_at(cx + p["x"], cz + p["z"])
				var wn: float = w["x"] * n["x"] + w["z"] * n["z"]
				var ws := Vector2(w["x"], w["z"]).length()
				lift = clampf((ws - LIFT_START) / (LIFT_FULL - LIFT_START), 0.0, 1.0)
				push = WIND_K * wn * absf(wn) * lift
			h[i] = LIFT_MAX_H * lift * (0.5 + 0.5 * sin(11.0 * time + 1.3 * i))
			var a := K_TENSION * (d[i - 1] + d[i + 1] - 2.0 * d[i]) + push
			# a flat tape is held by the sand; a lifted one slides easily
			fric[i] = STATIC_FRICTION * (1.0 - lift)
			if v[i] == 0.0 and absf(a) <= fric[i]:
				continue
			acc[i] = a
		for i in range(1, seg):
			v[i] += acc[i] * dt
			v[i] -= v[i] * DAMPING * dt
			# the sand brakes a sliding tape
			var brake := fric[i] * KINETIC_SHARE * dt
			v[i] = signf(v[i]) * maxf(absf(v[i]) - brake, 0.0)
			if absf(v[i]) < 1e-4 and absf(acc[i]) <= fric[i]:
				v[i] = 0.0   # comes to rest on the sand
			d[i] += v[i] * dt
	version += 1


## A foot or a body dragging through a line at court-local (x, z) with
## speed (vx, vz): the nodes within `radius` take part of the speed across the line.
func kick(x: float, z: float, vx: float, vz: float, radius := 1.0) -> void:
	for line in lines:
		var n := normal(line["side"])
		var across: float = vx * n["x"] + vz * n["z"]
		for i in range(1, int(line["seg"])):
			var p := point(line, i)
			var dist := Vector2(p["x"] - x, p["z"] - z).length()
			if dist < radius:
				line["v"][i] += across * KICK_K * (1.0 - dist / radius)
