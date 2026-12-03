class_name WindIndicator
extends Control
## HUD wind gauge: an arrow pointing where the wind blows (as seen from the
## camera: screen right = +X, screen down = +Z), as long as the wind is
## strong, plus its speed and name. Reads the live wind at the court center,
## so gusts and direction swings show.

## Arrow length at this wind speed (m/s) fills the dial.
@export var full_scale := 9.0
@export var arrow_color := Color(1, 1, 1)
@export var dial_color := Color(0, 0, 0, 0.35)

var wind: Wind
## Where the wind is read (world X, Z): the active court's center.
var at := Vector2.ZERO

@onready var _label: Label = $Label


func _process(_delta: float) -> void:
	if not wind:
		return
	var v := wind.velocity_at(at.x, at.y)
	var speed := Vector2(v["x"], v["z"]).length()
	_label.text = "VENTO %.1f m/s\n%s" % [speed, wind.label()]
	queue_redraw()


func _draw() -> void:
	var r := minf(size.y, size.x) * 0.5 - 4.0
	var c := Vector2(r + 4.0, size.y * 0.5)
	draw_circle(c, r, dial_color)
	draw_arc(c, r, 0.0, TAU, 32, Color(1, 1, 1, 0.5), 1.5, true)
	if not wind or wind.is_calm():
		draw_circle(c, 3.0, arrow_color)
		return
	var v := wind.velocity_at(at.x, at.y)
	var dir := Vector2(v["x"], v["z"])
	var speed := dir.length()
	if speed < 1e-3:
		draw_circle(c, 3.0, arrow_color)
		return
	dir /= speed
	var len := r * 0.9 * clampf(speed / full_scale, 0.25, 1.0)
	var tail := c - dir * len
	var tip := c + dir * len
	draw_line(tail, tip, arrow_color, 3.0, true)
	var side := dir.orthogonal() * 7.0
	draw_colored_polygon(PackedVector2Array([tip + dir * 4.0, tip - dir * 9.0 + side, tip - dir * 9.0 - side]), arrow_color)
