class_name Consts
extends RefCounted
## LOGIC CONSTANTS — measures and rules of the game world.
## Port of js/logic/constants.js. Pure data: no nodes, no rendering.
## World units are meters; Y is up, the net runs along X at z = court.center_z.

## Court dimensions and net height. Beach: 8×8 m per half.
const COURT_W := 8.0
const COURT_L := 16.0
const HALF := COURT_L / 2.0
const NET_H := 2.2

## Net build (logic/net_cloth.gd): the netting is NET_MESH_H tall below the
## top tape and runs NET_SIDE_MARGIN past each antenna; its cables run to the
## poles, NET_POLE_OFFSET outside the sidelines.
const NET_MESH_H := 1.0
const NET_SIDE_MARGIN := 0.4
const NET_POLE_OFFSET := 0.9
## Antennas on the sidelines: official length, and how far above the tape.
const ANTENNA_LEN := 1.8
const ANTENNA_ABOVE := 0.8

## Positioning grid cell size (m): 8×8 cells per half.
const GRID_CELL := 1.0

## Playable court margin used by boundary checks.
const COURT_MARGIN := 0.15

## FIVB free zone around the court (min 3 m); the protection net sits at its outer edge.
const FREE_ZONE := 3.0

## Sand kept beyond the protection net.
const SIDE_NET_BUFFER := 1.2

## Extra sand added to a side court footprint: free zone + net + buffer, both sides.
const SIDE_SCENE_PAD := 2.0 * (FREE_ZONE + SIDE_NET_BUFFER)

## Team sides: USA plays the near half (+Z), Sweden the far half (−Z).
const SIDE_USA := 1
const SIDE_SWE := -1

## Court role within a multi-court venue.
const COURT_MAIN := "main"
const COURT_SIDE := "side"

## Rules and footprint per court type (footprint = sand + infrastructure, for layout).
const COURT_RULES := {
	COURT_MAIN: {
		"playable": true,
		"has_officials": true,
		"footprint_w": 32.0,
		"footprint_l": 38.0,
	},
	COURT_SIDE: {
		"playable": true,
		"has_officials": false,
		"footprint_w": COURT_W + SIDE_SCENE_PAD,
		"footprint_l": COURT_L + SIDE_SCENE_PAD,
	},
}

## Gap between scene footprints of the venue courts.
const SIDE_COURT_GAP := 6.0

## Difficulty levels. For now they set the wind; the anchor thresholds,
## error rates and AI reaction of js/logic/anchor.js join here when it is ported.
##   wind_scale  multiplies the court's mean wind speed
##   wind_gust   multiplies its gustiness
const DIFFICULTY_ORDER := ["easy", "normal", "hard"]
const DIFFICULTY := {
	"easy": {"label": "FACILE", "wind_scale": 0.4, "wind_gust": 0.6},
	"normal": {"label": "NORMALE", "wind_scale": 1.0, "wind_gust": 1.0},
	"hard": {"label": "DIFFICILE", "wind_scale": 1.6, "wind_gust": 1.4},
}

## Typical wind of each court (see logic/wind.gd), at normal difficulty.
##   direction_deg  where it blows toward: 0 = +X (across), 90 = +Z (toward the USA end)
##   speed          mean speed (m/s)
##   gustiness      how far gusts swing the speed around the mean (0.3 = ±30% at most)
##   veer_deg       how far the direction swings either way
const WIND_PROFILES := {
	# stadium court: the stands shelter it, a steady wind slightly across
	"main": {"direction_deg": 20.0, "speed": 2.5, "gustiness": 0.3, "veer_deg": 8.0},
	# open beach on the sea side: stronger and gusty, mostly along the court
	"side-left": {"direction_deg": 100.0, "speed": 5.0, "gustiness": 0.55, "veer_deg": 18.0},
	# open beach inland: a crosswind with sudden swings
	"side-right": {"direction_deg": 185.0, "speed": 4.0, "gustiness": 0.45, "veer_deg": 25.0},
}

## Balls (from the Sideout prototype, ../../Sideout/Ball.js): same official
## size, weight within the FIVB range (260-280 g). Mass scales how much the
## air moves the ball (drag, wind, spin curve, float) against BALL_REF_MASS,
## the ball the JS version's air drag was tuned on. softness: 0 hardest,
## 1 softest; a softer ball bounces less on the sand (and, later, gives
## more on a touch).
const BALL_REF_MASS := 0.270
const BALLS := [
	{"label": "Mikasa — leggero", "mass": 0.260, "softness": 0.2},
	{"label": "Copaya — intermedio", "mass": 0.270, "softness": 1.0},
	{"label": "Wilson — pesante", "mass": 0.280, "softness": 0.6},
]
const BALL_DEFAULT := 1

## Gravity modes: the JS game's quick arcade gravity, or the real one
## (longer hang time, slower rallies).
const GRAVITY_ORDER := ["arcade", "real"]
const GRAVITY := {
	"arcade": {"label": "ARCADE", "g": 16.0},
	"real": {"label": "REALE", "g": 9.81},
}

## Standard local spawn positions [USA-1, USA-2, SWE-1, SWE-2] as [x, z].
const PLAYER_HOMES_LOCAL := [
	[-2.0, 5.2],
	[2.0, 5.2],
	[-2.0, -5.2],
	[2.0, -5.2],
]


## World X center of a side court, given the main court and the flank (-1 | 1).
static func side_court_center_x(flank: int, main_court: Court) -> float:
	return flank * (
		main_court.footprint_w / 2.0
		+ SIDE_COURT_GAP
		+ COURT_RULES[COURT_SIDE]["footprint_w"] / 2.0
	)


## Half-extents of the protection net perimeter (outer edge of the free zone).
static func protection_net_half_extents() -> Dictionary:
	return {"half_w": COURT_W / 2.0 + FREE_ZONE, "half_l": COURT_L / 2.0 + FREE_ZONE}
