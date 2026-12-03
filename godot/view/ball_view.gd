class_name BallView
extends Node3D
## Draws a logic ball (logic/ball.gd): moves this node to the ball and the
## landing mark to where the ball will reach the sand.
## The meshes are children in scenes/ball.tscn, editable in the editor.

## Radius the ball is drawn with: larger than a real ball (0.105) so it reads from afar.
const RADIUS := 0.2

## The logic ball to follow (set by the game).
var ball: Ball
## The wind it flies in: the landing mark accounts for it.
var wind: Wind

@onready var land_mark: Node3D = $LandMark
@onready var mesh: Node3D = $Mesh


func _process(delta: float) -> void:
	if not ball:
		return
	position = Vector3(ball.x, ball.y + RADIUS, ball.z)
	_turn(delta)
	land_mark.visible = ball.live
	if ball.live:
		var lp := ball.landing_point(wind)
		land_mark.global_position = Vector3(lp["x"], 0.02, lp["z"])


## Turn the ball (its seams show it): by its spin vector when a shot gave
## it one, by the JS cosmetic spin otherwise, rolling on the sand when dead.
func _turn(delta: float) -> void:
	var w := Vector3(ball.omega_x, ball.omega_y, ball.omega_z)
	var across := Vector3(ball.vz, 0.0, -ball.vx)   # up × horizontal velocity
	if ball.rolling and ball.y <= 0.001:
		w = across / RADIUS   # rolls without slipping
	elif w.length_squared() < 1e-6 and (ball.live or ball.rolling) and across.length_squared() > 1e-6:
		w = across.normalized() * ball.spin_rate
	if w.length_squared() > 1e-6:
		mesh.rotate(w.normalized(), w.length() * delta)
