class_name ChaseCamera
extends Camera3D
## Third-person chase camera (docs/DESIGN.md §11). Stays level with the
## horizon no matter how the board rotates, swings behind the direction of
## travel, and widens its FOV with speed. Presentation only: reads the
## target, never touches simulation state.
##
## Framed like Rocket League's default camera at our 2× scale (distance
## 2.7 m × 2, a few degrees of downward tilt), but higher, so a ball
## straight ahead sits above the rider's head instead of behind it.

@export var target: Skater
## Ball cam (toggled per player, see PlayerInput.ball_cam) keeps this in
## view from behind the skater.
@export var ball: Node3D
@export var distance: float = 5.6
@export var height: float = 3.0
## Point the camera looks at, above the target's origin. With the numbers
## above this tilts the view down ~4°, like Rocket League's -3 to -5.
@export var look_height: float = 2.6
@export var base_fov: float = 75.0
@export var max_fov: float = 92.0
## Speed at which the FOV reaches max_fov (m/s).
@export var fov_full_speed: float = 46.0
## How quickly the camera swings behind the direction of travel (1/s).
@export var follow_sharpness: float = 5.0
## How quickly the camera follows the target up and down (1/s). Lower is
## smoother over pops and landings.
@export var height_sharpness: float = 8.0
## Right-stick look: max yaw offset (radians).
@export var look_yaw_range: float = PI * 0.75

var _yaw: float = 0.0
var _focus: Vector3
var _initialized := false
## Sideways shift while grinding the coping, so the camera stays over the
## bowl instead of in the fence.
var _side_offset := Vector3.ZERO


func _process(delta: float) -> void:
	if target == null:
		return
	var tpos := target.global_position
	if not _initialized:
		_focus = tpos
		var dir0 := _desired_direction()
		_yaw = atan2(-dir0.x, -dir0.z) if dir0 != Vector3.ZERO else 0.0
		_initialized = true
	_focus.x = tpos.x
	_focus.z = tpos.z
	_focus.y = lerpf(_focus.y, tpos.y, 1.0 - exp(-height_sharpness * delta))

	var dir := _desired_direction()
	var ball_cam := ball != null and target.input.ball_cam and not (ball is Ball and (ball as Ball).exploded)
	if ball_cam:
		var to_ball := ball.global_position - tpos
		to_ball.y = 0.0
		dir = to_ball.normalized() if to_ball.length() > 1.0 else dir
	if dir != Vector3.ZERO:
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-(follow_sharpness * 1.6 if ball_cam else follow_sharpness) * delta))

	var look_x := target.input.look.x
	var yaw := _yaw - look_x * look_yaw_range
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var look_point := _focus + Vector3.UP * look_height
	if ball_cam:
		# Tilt up toward a high ball, keeping the skater low in frame.
		var rise := clampf((ball.global_position.y - look_point.y) / maxf(ball.global_position.distance_to(tpos), 1.0), 0.0, 0.8)
		look_point += Vector3.UP * rise * 3.0
	var cam_pos := look_point + back * distance + Vector3.UP * (height - look_height)
	var side := Vector3.ZERO
	if target.is_grinding():
		var rails := GrindRail.all(target)
		if target.grind_rail < rails.size():
			side = (rails[target.grind_rail] as GrindRail).exit_side_at(target.grind_s) * 3.0
	_side_offset = _side_offset.lerp(side, 1.0 - exp(-4.0 * delta))
	cam_pos += _side_offset

	# Pull in rather than end up behind a wall or the fence.
	var q := PhysicsRayQueryParameters3D.create(look_point, cam_pos, Surface.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		cam_pos = hit.position + (look_point - hit.position).normalized() * 0.3

	global_position = cam_pos
	look_at(look_point, Vector3.UP)

	var speed_frac := clampf(target.velocity.length() / fov_full_speed, 0.0, 1.0)
	var want := lerpf(base_fov, max_fov, speed_frac * speed_frac)
	if keep_aspect == KEEP_WIDTH:
		# Wide split-screen views keep the width a 16:9 view would show.
		want = rad_to_deg(2.0 * atan(tan(deg_to_rad(want) * 0.5) * 16.0 / 9.0))
	fov = lerpf(fov, want, 1.0 - exp(-4.0 * delta))


## Direction the camera wants to look along: horizontal travel when moving,
## else the board's leading end (nose, or tail when fakie) if it's roughly
## level. ZERO means "keep the current heading", e.g. while riding straight
## up a wall.
func _desired_direction() -> Vector3:
	var v := target.velocity
	v.y = 0.0
	if v.length() > 6.0:
		return v.normalized()
	var n := target.lead()
	n.y = 0.0
	if n.length() > 0.5:
		return n.normalized()
	return Vector3.ZERO
