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


func _process(_delta: float) -> void:
	if not ball:
		return
	position = Vector3(ball.x, ball.y + RADIUS, ball.z)
	land_mark.visible = ball.live
	if ball.live:
		var lp := ball.landing_point(wind)
		land_mark.global_position = Vector3(lp["x"], 0.02, lp["z"])
