class_name ChaseCamera
extends Camera3D
## Third-person chase camera (docs/DESIGN.md §11). Stays level with the
## horizon no matter how the board rotates, and widens its FOV with speed.
## Presentation only: reads the target, never touches simulation state.

@export var target: Skater
@export var distance: float = 6.0
@export var height: float = 2.2
## Point the camera looks at, above the target's origin.
@export var look_height: float = 1.2
@export var base_fov: float = 75.0
@export var max_fov: float = 92.0
## Speed at which the FOV reaches max_fov (m/s).
@export var fov_full_speed: float = 23.0
## How quickly the camera swings behind the direction of travel (1/s).
@export var follow_sharpness: float = 6.0
## Right-stick look: max yaw offset (radians).
@export var look_yaw_range: float = PI * 0.75

var _yaw: float = 0.0
var _initialized := false


func _process(delta: float) -> void:
	if target == null:
		return
	var tpos := target.global_position
	var desired_dir := _desired_direction()
	var desired_yaw := atan2(-desired_dir.x, -desired_dir.z)
	if not _initialized:
		_yaw = desired_yaw
		_initialized = true
	_yaw = lerp_angle(_yaw, desired_yaw, 1.0 - exp(-follow_sharpness * delta))

	var look_x := Input.get_axis(&"cam_left", &"cam_right")
	var yaw := _yaw - look_x * look_yaw_range
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var cam_pos := tpos + back * distance + Vector3.UP * height
	global_position = cam_pos
	look_at(tpos + Vector3.UP * look_height, Vector3.UP)

	var speed_frac := clampf(target.velocity.length() / fov_full_speed, 0.0, 1.0)
	fov = lerpf(fov, lerpf(base_fov, max_fov, speed_frac * speed_frac), 1.0 - exp(-4.0 * delta))


## Direction the camera wants to look along: horizontal travel direction when
## moving, otherwise the board's nose.
func _desired_direction() -> Vector3:
	var v := target.velocity
	v.y = 0.0
	if v.length() > 2.0:
		return v.normalized()
	var n := target.nose()
	n.y = 0.0
	if n.length() < 0.1:
		return Vector3.FORWARD
	return n.normalized()
