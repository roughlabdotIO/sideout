class_name CameraPreset
extends Resource
## One camera framing of the court, relative to the active court's center
## (x across, y up, z along; +z behind the USA half). Edited in the
## Inspector on the Camera node of scenes/main.tscn.

@export var name := ""
## Where the camera stands.
@export var position := Vector3(0, 7, 9)
## Where it looks.
@export var target := Vector3(0, 1, 0)
@export_range(20.0, 90.0, 1.0) var fov := 50.0
## Follow the action (pan toward the ball, push in on high balls).
@export var follow := false
@export_multiline var note := ""
