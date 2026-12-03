extends TestCase
## Court geometry, meter grid and venue against the JS version:
## tests/golden/court.json is written by tools/golden/court.mjs.

const GOLDEN := "res://tests/golden/court.json"
const TOL := 1e-9

var g: Dictionary
var venue := Venue.new()


func _init() -> void:
	g = load_json(GOLDEN)


func _near_xz(got: Dictionary, want: Dictionary, msg: String) -> void:
	near(got["x"], want["x"], TOL, msg + ".x")
	near(got["z"], want["z"], TOL, msg + ".z")


class FakePlayer:
	var x := 0.0
	var z := 0.0
	var side := 1
	var cell := {}
	var cell_key := ""


func test_constants() -> void:
	var c: Dictionary = g["constants"]
	near(Consts.SIDE_SCENE_PAD, c["sideScenePad"], TOL, "SIDE_SCENE_PAD")
	var pn := Consts.protection_net_half_extents()
	near(pn["half_w"], c["protectionNet"]["halfW"], TOL, "protection net half_w")
	near(pn["half_l"], c["protectionNet"]["halfL"], TOL, "protection net half_l")
	check(CourtGrid.COLS == int(c["gridCols"]), "grid cols")
	check(CourtGrid.ROWS == int(c["gridRows"]), "grid rows")
	check(CourtGrid.HALF_ROWS == int(c["gridHalfRows"]), "grid half rows")


func test_in_court_default() -> void:
	for p: Dictionary in g["inCourtDefault"]:
		check(Court.in_court(p["x"], p["z"]) == p["in"], "in_court(%s, %s)" % [p["x"], p["z"]])


func test_venue_courts() -> void:
	check(venue.courts.size() == g["courts"].size(), "number of courts")
	for want: Dictionary in g["courts"]:
		var c := venue.get_court(want["id"])
		if not c:
			failures.append("missing court %s" % want["id"])
			continue
		var id: String = want["id"]
		check(c.type == want["type"], id + " type")
		near(c.center_x, want["centerX"], TOL, id + " center_x")
		near(c.center_z, want["centerZ"], TOL, id + " center_z")
		near(c.footprint_w, want["footprintW"], TOL, id + " footprint_w")
		near(c.footprint_l, want["footprintL"], TOL, id + " footprint_l")
		check(c.playable == want["playable"], id + " playable")
		check(c.has_officials == want["hasOfficials"], id + " has_officials")
		var homes := c.player_homes_world()
		for i in homes.size():
			near(homes[i][0], want["homes"][i][0], TOL, "%s home %d x" % [id, i])
			near(homes[i][1], want["homes"][i][1], TOL, "%s home %d z" % [id, i])


func test_court_points() -> void:
	for want: Dictionary in g["courts"]:
		var c := venue.get_court(want["id"])
		for i in want["points"].size():
			var p: Dictionary = want["points"][i]
			var x: float = p["x"]
			var z: float = p["z"]
			var at := "%s point %d (%s, %s)" % [want["id"], i, x, z]
			check(c.contains_world(x, z) == p["contains"], at + " contains_world")
			check(Court.in_court(x, z, c) == p["inCourt"], at + " in_court")
			check(Court.court_side_at_z(z, c) == int(p["sideAtZ"]), at + " court_side_at_z")
			check(Court.is_on_court_side(z, Consts.SIDE_USA, c) == p["onUsaSide"], at + " is_on_court_side")
			_near_xz(c.to_local(x, z), p["toLocal"], at + " to_local")
			var cell := c.grid.world_to_cell(x, z)
			check(cell["col"] == int(p["cell"]["col"]), at + " cell col: got %d, expected %d" % [cell["col"], p["cell"]["col"]])
			check(cell["row"] == int(p["cell"]["row"]), at + " cell row: got %d, expected %d" % [cell["row"], p["cell"]["row"]])
			check(cell["side"] == int(p["cell"]["side"]), at + " cell side")
			check(cell["on_court"] == p["cell"]["onCourt"], at + " cell on_court")
			_near_xz(c.grid.snap_world(x, z), p["snap"], at + " snap_world")
		for t: Dictionary in want["toWorld"]:
			_near_xz(c.to_world(t["lx"], t["lz"]), t["w"], "%s to_world(%s, %s)" % [want["id"], t["lx"], t["lz"]])


func test_grid() -> void:
	for want: Dictionary in g["courts"]:
		var grid := venue.get_court(want["id"]).grid
		var id: String = want["id"]
		var wg: Dictionary = want["grid"]
		near(grid.origin_x, wg["originX"], TOL, id + " origin_x")
		near(grid.origin_z, wg["originZ"], TOL, id + " origin_z")
		for c: Dictionary in wg["cells"]:
			_near_xz(grid.cell_to_world(int(c["col"]), int(c["row"])), c["w"], "%s cell_to_world(%d, %d)" % [id, c["col"], c["row"]])
		for d: Dictionary in wg["depth"]:
			check(grid.depth_cell(int(d["row"]), int(d["side"])) == int(d["d"]), "%s depth_cell(%d, %d)" % [id, d["row"], d["side"]])
		for h: Dictionary in wg["halfCells"]:
			_near_xz(grid.half_cell_to_world(int(h["side"]), int(h["col"]), int(h["depth"])), h["w"],
				"%s half_cell_to_world(%d, %d, %d)" % [id, h["side"], h["col"], h["depth"]])


func test_clamp_player_on_court() -> void:
	for want: Dictionary in g["courts"]:
		var c := venue.get_court(want["id"])
		for k: Dictionary in want["clamp"]:
			var p := FakePlayer.new()
			p.x = c.center_x + k["lx"]
			p.z = c.center_z + k["lz"]
			p.side = int(k["side"])
			Court.clamp_player_on_court(p, c)
			var at := "%s clamp (%s, %s) side %d" % [want["id"], k["lx"], k["lz"], k["side"]]
			near(p.x, k["x"], TOL, at + " x")
			near(p.z, k["z"], TOL, at + " z")


func test_sync_player_cell() -> void:
	for s: Dictionary in g["synced"]:
		var p := FakePlayer.new()
		p.x = s["x"]
		p.z = s["z"]
		CourtGrid.sync_player_cell(p, venue.main.grid)
		check(p.cell_key == s["cellKey"], "cell_key at (%s, %s): got %s, expected %s" % [s["x"], s["z"], p.cell_key, s["cellKey"]])
		check(p.cell["on_court"] == s["cell"]["onCourt"], "on_court at (%s, %s)" % [s["x"], s["z"]])


func test_venue_active_helpers() -> void:
	var v := Venue.new()
	var p := FakePlayer.new()
	for a: Dictionary in g["active"]:
		var id: String = a["id"]
		check(v.set_active(id) == a["ok"], "set_active(%s)" % id)
		check(v.active.id == id, "active is %s" % id)
		var lxs := [0.0, 2.5, -3.9]
		for i in 3:
			near(v.wx(lxs[i]), a["wx"][i], TOL, "%s wx[%d]" % [id, i])
		var wzs := [[1, 0.0], [1, 6.5], [-1, 3.2], [-1, 8.5]]
		for i in 4:
			near(v.wz(wzs[i][0], wzs[i][1]), a["wz"][i], TOL, "%s wz[%d]" % [id, i])
		var lzs := [0.0, 4.2, -7.7]
		for i in 3:
			near(v.lz(v.active.center_z + lzs[i]), a["lz"][i], TOL, "%s lz[%d]" % [id, i])
		p.x = v.active.center_x + 1.3
		var txs := [[0.5, -5.0, 5.0], [9.0, -5.0, 5.0], [-9.0, -3.0, 3.0]]
		for i in 3:
			near(v.tx_from(p, txs[i][0], txs[i][1], txs[i][2]), a["txFrom"][i], TOL, "%s tx_from[%d]" % [id, i])
	var before := v.active
	check(v.set_active("nope") == g["badId"], "set_active of an unknown court fails")
	check(v.active == before, "a failed switch keeps the active court")


func test_grid_follows_moved_court() -> void:
	var c := Court.new(Consts.COURT_SIDE, "moved", 10.0, -3.0)
	c.center_x = 12.0
	c.center_z = 1.0
	var cell := c.grid.world_to_cell(12.0 - 3.5, 1.0 + 7.5)
	check(cell["col"] == 0 and cell["row"] == 15, "grid follows the court's new center")
