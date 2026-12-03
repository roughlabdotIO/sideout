class_name CameraRig
extends Camera3D
## The game camera. Brings over both camera systems of the Sideout
## prototype (../../Sideout):
## - the framings of Camera3D.js (broadcast, side, top-down tactical,
##   immersive, 3/4, dynamic), as CameraPreset resources in `presets`,
##   applied on the active court (gliding over when the court changes);
## - the action-following of camera.js: on a preset with `follow`, the view
##   eases toward the ball (later: blended with the player acting on it)
##   and pushes in on high balls, then eases back to rest on a dead ball.
## Live tuning, as Sideout did in the browser: mouse wheel = closer/farther,
## right drag = orbit; the `camera_print` key writes the current framing
## (to copy into a preset) and announces it.
##   camera_next (C)    next framing
##   camera_follow (F)  follow the action on/off
##   camera_print (K)   print the current framing

signal announce(text: String)

@export var presets: Array[CameraPreset] = []
## Index of the framing in use.
@export var preset_index := 0

@export_group("Follow the action")
## Share of the ball's offset from the court center the view moves by.
@export_range(0.0, 1.0, 0.05) var follow_share := 0.55
## Share of the ball's height the view rises by.
@export_range(0.0, 1.0, 0.05) var follow_height := 0.25
## How far in the view pushes at full intensity (1 = not at all).
@export_range(1.0, 2.0, 0.05) var max_zoom := 1.3
## Easing speeds (higher = snappier), as in camera.js.
@export var follow_ease := 4.5
@export var zoom_ease := 3.0
## Easing speed of the glide to another court.
@export var glide_ease := 6.0

## The ball to follow (set by the game).
var ball: Ball
## Center of the active court; the camera glides there when it changes.
var court_center := Vector3.ZERO
## When true the rig leaves the camera alone (for scripted views).
var manual := false
## Follow the action on the current framing (starts as the preset says).
var follow_on := false

var _center := Vector3.ZERO
var _focus := Vector3.ZERO
var _zoom := 1.0
## Live tuning: orbit (yaw, pitch in radians) and distance multiplier.
var _orbit := Vector2.ZERO
var _dist := 1.0
var _dragging := false


func _ready() -> void:
	use(preset_index, false)
	snap()


## Jump to the current framing at once (no easing).
func snap() -> void:
	_center = court_center
	_focus = Vector3.ZERO
	_zoom = 1.0
	_apply()


## Switch to framing i; announce it unless quiet.
func use(i: int, loud := true) -> void:
	if presets.is_empty():
		return
	preset_index = posmod(i, presets.size())
	var p := presets[preset_index]
	follow_on = p.follow
	_orbit = Vector2.ZERO
	_dist = 1.0
	if loud:
		announce.emit("CAMERA %d · %s" % [preset_index + 1, p.name.to_upper()])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_next"):
		use(preset_index + 1)
	elif event.is_action_pressed("camera_follow"):
		follow_on = not follow_on
		announce.emit("FOLLOW ACTION " + ("ON" if follow_on else "OFF"))
	elif event.is_action_pressed("camera_print"):
		_print_framing()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = maxf(_dist * 0.92, 0.25)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist = minf(_dist / 0.92, 4.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit.x -= mm.relative.x * 0.005
		_orbit.y = clampf(_orbit.y - mm.relative.y * 0.005, -1.2, 1.2)


func _process(delta: float) -> void:
	if manual or presets.is_empty():
		return
	var want_focus := Vector3.ZERO
	var want_zoom := 1.0
	if follow_on and ball and ball.live:
		var off := Vector3(ball.x, 0.0, ball.z) - court_center
		want_focus = Vector3(off.x * follow_share, ball.y * follow_height, off.z * follow_share)
		# camera.js: push in harder on a high ball (later: on a spike too)
		var intensity := 0.7 if ball.y > 2.2 else 0.3
		want_zoom = 1.0 + (max_zoom - 1.0) * intensity
	_focus = _focus.lerp(want_focus, 1.0 - exp(-follow_ease * delta))
	_zoom = lerpf(_zoom, want_zoom, 1.0 - exp(-zoom_ease * delta))
	_center = _center.lerp(court_center, 1.0 - exp(-glide_ease * delta))
	_apply()


func _apply() -> void:
	if presets.is_empty():
		return
	var p := presets[preset_index]
	var target := _center + p.target + _focus
	var offset := (p.position - p.target)
	# live tuning: orbit around the target, then distance
	offset = offset.rotated(Vector3.UP, _orbit.x)
	var side := offset.cross(Vector3.UP).normalized()
	if side.length() > 0.0:
		offset = offset.rotated(side, _orbit.y)
	offset *= _dist / _zoom
	position = target + offset
	fov = p.fov
	if offset.normalized().abs().is_equal_approx(Vector3.UP):
		look_at(target, Vector3.FORWARD)
	else:
		look_at(target)


## The framing as it is now, relative to the court center, ready to paste
## into a preset.
func _print_framing() -> void:
	var p := presets[preset_index]
	var target := p.target
	var pos := (position - _center - _focus)
	var msg := "position = Vector3(%.2f, %.2f, %.2f)  target = Vector3(%.2f, %.2f, %.2f)  fov = %.0f" % [
		pos.x, pos.y, pos.z, target.x, target.y, target.z, fov]
	print("[camera %s] %s" % [p.name, msg])
	announce.emit(msg)
