class_name Venue
extends RefCounted
## The beach venue: main court flanked by two side courts, plus which court
## is being played on and the coordinate helpers for it.
## Port of js/logic/venue.js. Pure logic: view/venue_view.gd draws it.

var main: Court
var sides: Array[Court] = []
var courts: Array[Court] = []
## The court currently being played on.
var active: Court


func _init() -> void:
	main = Court.new(Consts.COURT_MAIN, "main")
	sides = [
		Court.new(Consts.COURT_SIDE, "side-left", Consts.side_court_center_x(-1, main)),
		Court.new(Consts.COURT_SIDE, "side-right", Consts.side_court_center_x(1, main)),
	]
	courts = [main]
	courts.append_array(sides)
	for c in courts:
		c.net = NetCloth.new(c.net_h, c.width)
		c.lines = CourtLines.new(c.width, c.length)
	active = main


## The court with this id, or null.
func get_court(id: String) -> Court:
	for c in courts:
		if c.id == id:
			return c
	return null


## Switch the active court by id ("main", "side-left", "side-right").
## Returns false when the court does not exist or isn't playable.
func set_active(id: String) -> bool:
	var next := get_court(id)
	if not next or not next.playable:
		return false
	active = next
	return true


## World X from a court-local X.
func wx(lx: float) -> float:
	return active.center_x + lx


## World Z at `off` from the net, on `side`'s half.
func wz(side: int, off: float) -> float:
	return active.local_side_z(side, off)


## Court-local Z from a world Z.
func lz(z: float) -> float:
	return z - active.center_z


## World X offset from a player by `dx`, clamped to [lo, hi] in court-local X.
## `p` is any object with x.
func tx_from(p: Object, dx: float, lo: float, hi: float) -> float:
	var lx: float = p.x - active.center_x + dx
	return active.center_x + clampf(lx, lo, hi)
