class_name NetCloth
extends RefCounted
## NET CLOTH — the net as a membrane that wind and ball hits deform.
## Concepts from Net.js in the Sideout prototype (../../Sideout/Net.js):
## separate top / bottom tape tension (the crank at the poles), slack bands
## sagging into a curve as the tension drops, a soft netting between taut
## tapes, wind and ball impacts, antennas riding on the tapes.
##
## The model is a different one, chosen to run every frame in GDScript and to
## stay stable enough for the rules: instead of a Verlet cloth with
## distance-constraint relaxation (Sideout: ~600 nodes × 20 iterations), a
## grid of damped springs. Each node moves across the net (z) and up/down
## (dy, from its rest height); it is pulled back to its rest position (hard
## on the tapes, softly in the netting) and toward the average of its
## neighbours, so a push spreads across the net as a ripple. The cost is one
## pass over the nodes.
##
## The wind pushes as a pressure: the component across the net, squared;
## each column reads the wind where it is, so gust fronts ripple across.
## surface_z() and top_y() read the deformed net for the rules
## (Court.net_cross_event): where the ball crosses the net and how high the
## tape really is there.
##
## Coordinates are court-local: x along the net (0 = court center), y up,
## z across (0 = the net line, + toward the USA half).

const SEG_X := 24
const SEG_Y := 4

## Tension of a fully cranked tape (same scale as Sideout: 0 slack … 1.4 full).
const FULL_TENSION := 1.4
## Spring pulling a tape node back to rest at full tension (1/s²).
const K_TAPE := 900.0
## Spring pulling a netting node back to its flat rest shape (1/s²).
const K_MESH := 40.0
## Spring toward the neighbours' average: how a push spreads (1/s²).
const K_NEIGHBOUR := 350.0
## Damping of the node speed (1/s): a taut net settles in about a second.
const DAMPING := 5.0
## Sag of a tape at its middle: fully cranked, and fully slack (m).
const SAG_TAUT := 0.004
const SAG_SLACK := 0.4
## Wind pressure: acceleration per (m/s)² of wind across the net, on the
## netting and (smaller surface) on the tapes.
const WIND_K := 0.3
const WIND_TAPE_K := 0.15
## Ball hit: share of the ball's velocity given to the nodes it hits, and
## how far around the contact they are hit.
const IMPACT_K := 0.18
const IMPACT_RADIUS := 0.55

var cols := SEG_X + 1
var rows := SEG_Y + 1
var count := cols * rows
## Width of the netting (the court width plus the margin past the antennas).
var width: float
## Height of the netting, from the bottom tape to the top tape.
var height: float
## Height of the bottom tape above the sand, before any sag.
var base_y: float
## Distance of the poles from the court center: the tapes' cables end there.
var pole_x: float

var top_tension := FULL_TENSION
var bottom_tension := FULL_TENSION
## Bumped at every step(): the view redraws only when it changes.
var version := 0

## Rest x of each column.
var col_x := PackedFloat64Array()
## Per node (index r * cols + c): across offset, its speed, vertical offset
## from the rest height, its speed.
var z := PackedFloat64Array()
var vz := PackedFloat64Array()
var dy := PackedFloat64Array()
var vy := PackedFloat64Array()


## net_h: top of the net above the sand; court_w: court width.
func _init(net_h := Consts.NET_H, court_w := Consts.COURT_W) -> void:
	width = court_w + 2.0 * Consts.NET_SIDE_MARGIN
	height = Consts.NET_MESH_H
	base_y = net_h - height
	pole_x = court_w / 2.0 + Consts.NET_POLE_OFFSET
	for c in cols:
		col_x.append(-width / 2.0 + width * float(c) / SEG_X)
	for arr in [z, vz, dy, vy]:
		arr.resize(count)
		arr.fill(0.0)


func idx(c: int, r: int) -> int:
	return r * cols + c


## 0 = slack … 1 = fully cranked.
func _taut(tension: float) -> float:
	return clampf(tension / FULL_TENSION, 0.0, 1.0)


## How far a tape at this tension sags at court-local x: a curve between the
## poles, deepest in the middle.
func _sag(tension: float, x: float) -> float:
	var depth := lerpf(SAG_SLACK, SAG_TAUT, pow(_taut(tension), 0.5))
	var u := x / pole_x
	return depth * (1.0 - u * u)


## Rest height of the node of row r at court-local x: the tapes sag, the
## netting rows in between follow them.
func rest_y(r: int, x: float) -> float:
	var f := float(r) / SEG_Y
	var bottom := base_y - _sag(bottom_tension, x)
	var top := base_y + height - _sag(top_tension, x)
	return lerpf(bottom, top, f)


## Advance the net one frame. wind: the court's wind (null = still air);
## (cx, cz): the court center, to read the wind where each column is.
func step(dt: float, wind: Wind = null, cx := 0.0, cz := 0.0) -> void:
	dt = minf(dt, 1.0 / 30.0)
	var k_top := K_TAPE * lerpf(0.1, 1.0, _taut(top_tension))
	var k_bottom := K_TAPE * lerpf(0.1, 1.0, _taut(bottom_tension))
	var k_mesh := K_MESH * lerpf(0.3, 1.0, _taut(minf(top_tension, bottom_tension)))
	var windy := wind != null and not wind.is_calm()
	for c in cols:
		var push := 0.0
		if windy:
			var wz: float = wind.velocity_at(cx + col_x[c], cz)["z"]
			push = wz * absf(wz)
		# the ends of the netting hang on the side ropes and the cables: held
		var end_hold := 1.0 if c == 0 or c == cols - 1 else 0.0
		for r in rows:
			var i := r * cols + c
			var k := k_mesh
			var wk := WIND_K
			if r == rows - 1:
				k = k_top
				wk = WIND_TAPE_K
			elif r == 0:
				k = k_bottom
				wk = WIND_TAPE_K
			k += end_hold * K_TAPE
			# neighbours' average (missing neighbours count as the rest position)
			var sum_z := 0.0
			var sum_y := 0.0
			var n := 0
			if c > 0:
				sum_z += z[i - 1]
				sum_y += dy[i - 1]
				n += 1
			if c < cols - 1:
				sum_z += z[i + 1]
				sum_y += dy[i + 1]
				n += 1
			if r > 0:
				sum_z += z[i - cols]
				sum_y += dy[i - cols]
				n += 1
			if r < rows - 1:
				sum_z += z[i + cols]
				sum_y += dy[i + cols]
				n += 1
			var az := -k * z[i] + K_NEIGHBOUR * (sum_z / n - z[i]) + wk * push - DAMPING * vz[i]
			var ay := -k * dy[i] + K_NEIGHBOUR * (sum_y / n - dy[i]) - DAMPING * vy[i]
			vz[i] += az * dt
			vy[i] += ay * dt
	for i in count:
		z[i] += vz[i] * dt
		dy[i] += vy[i] * dt
	version += 1


## A ball hit at court-local (x, y) moving at (bvx, bvy, bvz): the nodes
## around the contact take part of its speed, more the closer they are.
func impact(x: float, y: float, _bvx: float, bvy: float, bvz: float) -> void:
	for r in rows:
		for c in cols:
			var i := idx(c, r)
			var d := Vector2(col_x[c] - x, rest_y(r, col_x[c]) + dy[i] - y).length()
			if d >= IMPACT_RADIUS:
				continue
			var f := IMPACT_K * (1.0 - d / IMPACT_RADIUS)
			vz[i] += bvz * f
			vy[i] += bvy * f * 0.5


## Bilinear sample at court-local x and row position v (0 bottom … SEG_Y top)
## of z (k = 0) or the live height (k = 1).
func _sample(x: float, v: float, k: int) -> float:
	var u := clampf((x + width / 2.0) / width * SEG_X, 0.0, SEG_X)
	v = clampf(v, 0.0, SEG_Y)
	var c0 := mini(int(u), SEG_X - 1)
	var r0 := mini(int(v), SEG_Y - 1)
	var fu := u - c0
	var fv := v - r0
	var vals := PackedFloat64Array()
	for rc in [[c0, r0], [c0 + 1, r0], [c0, r0 + 1], [c0 + 1, r0 + 1]]:
		var i := idx(rc[0], rc[1])
		vals.append(z[i] if k == 0 else rest_y(rc[1], col_x[rc[0]]) + dy[i])
	return lerpf(lerpf(vals[0], vals[1], fu), lerpf(vals[2], vals[3], fu), fv)


## How far the net bulges across (z, from the net line) at court-local x
## and height y (above the net: the top tape's; below: the bottom tape's).
func surface_z(x: float, y: float) -> float:
	var v := (y - base_y) / height * SEG_Y
	return _sample(x, v, 0)


## Height of the top tape at court-local x (beyond the netting: its end).
func top_y(x: float) -> float:
	return _sample(x, SEG_Y, 1)


## Live position of node (c, r): {x, y, z}.
func node(c: int, r: int) -> Dictionary:
	var i := idx(c, r)
	return {"x": col_x[c], "y": rest_y(r, col_x[c]) + dy[i], "z": z[i]}


## Live position of the top or bottom tape at court-local x: {x, y, z}
## (for things clamped onto the net, like the antennas).
func band_point(x: float, top: bool) -> Dictionary:
	var v := float(SEG_Y) if top else 0.0
	return {"x": x, "y": _sample(x, v, 1), "z": _sample(x, v, 0)}
