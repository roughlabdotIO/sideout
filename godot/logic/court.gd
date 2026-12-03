class_name Court
extends RefCounted
## COURT — a playing court as pure data + geometry rules.
## Port of js/logic/court.js. No nodes here: the view draws a court from this object.

var id: String
var type: String
## World center of the court; the grid follows it.
var center_x: float:
	set(v):
		center_x = v
		if grid:
			grid.center_x = v
var center_z: float:
	set(v):
		center_z = v
		if grid:
			grid.center_z = v
var width := Consts.COURT_W
var length := Consts.COURT_L
var half := Consts.HALF
var net_h := Consts.NET_H
var playable: bool
var has_officials: bool
var footprint_w: float
var footprint_l: float
## Meter-cell positioning grid over this court.
var grid: CourtGrid


func _init(p_type: String, p_id: String, p_center_x := 0.0, p_center_z := 0.0) -> void:
	type = p_type
	id = p_id
	center_x = p_center_x
	center_z = p_center_z
	var rules: Dictionary = Consts.COURT_RULES[p_type]
	playable = rules["playable"]
	has_officials = rules["has_officials"]
	footprint_w = rules["footprint_w"]
	footprint_l = rules["footprint_l"]
	grid = CourtGrid.new(center_x, center_z, width, length)


## World coordinates from court-local ones: {x, z}.
func to_world(lx: float, lz: float) -> Dictionary:
	return {"x": center_x + lx, "z": center_z + lz}


## Court-local coordinates from world ones: {x, z}.
func to_local(x: float, z: float) -> Dictionary:
	return {"x": x - center_x, "z": z - center_z}


## World Z at `offset` from the net, on `side`'s half.
func local_side_z(side: int, offset: float) -> float:
	return center_z + side * offset


func contains_local(lx: float, lz: float) -> bool:
	return absf(lx) <= Consts.COURT_W / 2.0 + Consts.COURT_MARGIN \
		and absf(lz) <= Consts.HALF + Consts.COURT_MARGIN


func contains_world(x: float, z: float) -> bool:
	return contains_local(x - center_x, z - center_z)


## Player spawn points in world coordinates, as [x, z].
func player_homes_world() -> Array:
	return Consts.PLAYER_HOMES_LOCAL.map(func(h): return [center_x + h[0], center_z + h[1]])


## True when (x, z) lands inside a court (+ small margin).
## Without a court: the main court centered at the origin.
static func in_court(x: float, z: float, court: Court = null) -> bool:
	if court:
		return court.contains_world(x, z)
	return absf(x) <= Consts.COURT_W / 2.0 + Consts.COURT_MARGIN \
		and absf(z) <= Consts.HALF + Consts.COURT_MARGIN


## Which team side owns world Z relative to the court net line.
static func court_side_at_z(z: float, court: Court) -> int:
	var rel := z - court.center_z
	if rel == 0.0:
		return 1
	return int(signf(rel))


## True when an entity is on the given team's half of the court.
static func is_on_court_side(z: float, side: int, court: Court) -> bool:
	return court_side_at_z(z, court) == side


## Keep a player on their own half of the court, inside the run-off:
## 0.55 from the net up to 1.2 past the end line, 1.5 past the sidelines.
## `p` is any object with x, z and side.
static func clamp_player_on_court(p: Object, court: Court) -> void:
	var half_w := court.width / 2.0 + 1.5
	var lx: float = p.x - court.center_x
	p.x = court.center_x + clampf(lx, -half_w, half_w)
	var depth: float = (p.z - court.center_z) * p.side   # distance from the net into own half
	p.z = court.local_side_z(p.side, clampf(depth, 0.55, court.half + 1.2))


## Ball crossing the net line of the court this frame.
## Returns null when there is no crossing or the ball clears the net, else
## {h_at, blocked, tape_clip}: blocked = passes outside the antennas (dies on
## the hitter's side); otherwise below the top of the net: tape_clip = grazes
## the band, else into the net.
static func net_cross_event(prev_z: float, z: float, ball_x: float, ball_y: float,
		ball_vy: float, dt: float, court: Court) -> Variant:
	var prev_rel := prev_z - court.center_z
	var cur_rel := z - court.center_z
	if signf(prev_rel) == signf(cur_rel) or prev_rel == 0.0:
		return null
	var t := absf(prev_rel) / (absf(prev_rel) + absf(cur_rel))
	var h_at := ball_y - ball_vy * dt * (1.0 - t)
	if absf(ball_x - court.center_x) >= court.width / 2.0 + 0.4:
		return {"h_at": h_at, "blocked": true, "tape_clip": false}
	if h_at >= court.net_h:
		return null   # clears the net
	return {"h_at": h_at, "blocked": false, "tape_clip": h_at > court.net_h - 0.22}


## Random target in the opponent half, court-local: {x, z}.
static func pick_target_local(side: int, rng: RandomNumberGenerator) -> Dictionary:
	return {
		"x": rng.randf_range(-1.0, 1.0) * (Consts.COURT_W / 2.0 - 0.7),
		"z": -side * (1.2 + rng.randf() * (Consts.HALF - 2.0)),
	}
