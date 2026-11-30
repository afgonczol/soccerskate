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
##
## Built the way Rocket League's camera works (its decompiled
## CameraState_Car_TA / CameraState_BallCam_TA): the camera orbits a focus
## point above the rider and looks along the orbit, so only a yaw and a
## pitch are smoothed. Ball cam turns the orbit onto the ball and tilts up
## or down only for steep balls. Like RL, walls never pull the camera in:
## the bowl is one-sided, so from behind it is see-through. The camera only
## stays above the floor and, above street level, out of the stands.

@export var target: Skater
## Ball cam (toggled per player, see PlayerInput.ball_cam) keeps this in
## view from behind the skater.
@export var ball: Node3D
## Where the wall line and street level are, to keep the camera out of the
## stands. Without it the camera only stays above the floor.
@export var arena: ArenaBuilder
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
## Lowest the camera goes (m above the floor). RL's ClipToField: 10 uu.
@export var floor_clearance: float = 0.2
## Above street level the camera may back this far out past the fence
## (m), over the deck but short of the bleachers.
@export var deck_clearance: float = 2.5

@export_group("Ball cam")
## How quickly ball cam turns onto the ball (1/s). RL: 8.59.
@export var ball_sharpness: float = 8.6
## Ball cam keeps the normal tilt until the ball is this steep above or
## below the focus (degrees), and follows it fully from ball_pitch_full.
## RL: 4000 and 8000 rotator units.
@export var ball_pitch_start: float = 22.0
@export var ball_pitch_full: float = 44.0
## Share of the ball's elevation the camera tilts by (RL: 0.8). Under 1 so
## a ball straight up doesn't point the camera at the sky.
@export var ball_pitch_scale: float = 0.8
## Focus raised per radian of the ball's elevation (m). RL: 0.005 uu per
## rotator unit, 0.52 m/rad at its scale.
@export var ball_focus_rise: float = 1.04
## Within this horizontal distance of the ball (m), ball cam turns slower
## and slower toward it, so a ball right overhead can't spin the camera.
@export var ball_overhead_radius: float = 4.0

var _yaw: float = 0.0
## View pitch (radians, up is positive).
var _pitch: float = 0.0
## Ball cam's focus rise (m), smoothed so toggling it doesn't jump.
var _rise: float = 0.0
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
		_pitch = _base_pitch()
		_rise = 0.0
		_initialized = true
	_focus.x = tpos.x
	_focus.z = tpos.z
	_focus.y = lerpf(_focus.y, tpos.y, 1.0 - exp(-height_sharpness * delta))
	var look_point := _focus + Vector3.UP * look_height

	var want_pitch := _base_pitch()
	var want_rise := 0.0
	var ball_cam := ball != null and target.input.ball_cam and not (ball is Ball and (ball as Ball).exploded)
	if ball_cam:
		var to_ball := ball.global_position - look_point
		var flat := Vector2(to_ball.x, to_ball.z).length()
		want_rise = absf(atan2(to_ball.y, flat)) * ball_focus_rise
		to_ball.y -= _rise
		var elev := atan2(to_ball.y, flat)
		var steep := inverse_lerp(deg_to_rad(ball_pitch_start), deg_to_rad(ball_pitch_full), absf(elev))
		want_pitch = lerpf(want_pitch, elev, ball_pitch_scale * clampf(steep, 0.0, 1.0))
		var hold := clampf(flat / ball_overhead_radius, 0.0, 1.0)
		_yaw = lerp_angle(_yaw, atan2(-to_ball.x, -to_ball.z), 1.0 - exp(-ball_sharpness * hold * hold * delta))
	else:
		var dir := _desired_direction()
		if dir != Vector3.ZERO:
			_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-follow_sharpness * delta))
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-ball_sharpness * delta))
	_rise = lerpf(_rise, want_rise, 1.0 - exp(-ball_sharpness * delta))
	look_point.y += _rise

	var yaw := _yaw - target.input.look.x * look_yaw_range
	var pitch := clampf(_pitch, deg_to_rad(-80.0), deg_to_rad(80.0))
	var forward := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var cam_pos := look_point - forward * Vector2(distance, height - look_height).length()
	var side := Vector3.ZERO
	if target.is_grinding():
		var rails := GrindRail.all(target)
		if target.grind_rail < rails.size():
			side = (rails[target.grind_rail] as GrindRail).exit_side_at(target.grind_s) * 3.0
	_side_offset = _side_offset.lerp(side, 1.0 - exp(-4.0 * delta))
	cam_pos += _side_offset
	cam_pos.y = maxf(cam_pos.y, floor_clearance)
	cam_pos = _out_of_stands(cam_pos, look_point)

	# Keep the orbit's rotation even where the position was clamped (as RL
	# does at the floor), so a high ball stays in frame.
	global_position = cam_pos
	look_at(cam_pos + forward, Vector3.UP)

	var speed_frac := clampf(target.velocity.length() / fov_full_speed, 0.0, 1.0)
	var want := lerpf(base_fov, max_fov, speed_frac * speed_frac)
	if keep_aspect == KEEP_WIDTH:
		# Wide split-screen views keep the width a 16:9 view would show.
		want = rad_to_deg(2.0 * atan(tan(deg_to_rad(want) * 0.5) * 16.0 / 9.0))
	fov = lerpf(fov, want, 1.0 - exp(-4.0 * delta))


## Car cam's downward tilt along the orbit (radians).
func _base_pitch() -> float:
	return -atan2(height - look_height, distance)


## Pulls [param cam] back toward [param from] (horizontally) until it is
## no further past the wall line than allowed at its height: anywhere below
## street level, where the only thing behind the bowl is its see-through
## back, and [member deck_clearance] above it. The limit ramps between the
## two over the last few meters, so the camera slides in smoothly as the
## rider rises up the vert instead of jumping.
func _out_of_stands(cam: Vector3, from: Vector3) -> Vector3:
	if arena == null:
		return cam
	var limit := deck_clearance + maxf(arena.wall_height - cam.y, 0.0) * 1.5
	if arena.outside_wall(cam) <= limit:
		return cam
	var inside := Vector3(from.x, cam.y, from.z)
	var lo := 0.0
	var hi := 1.0
	for i in 12:
		var mid := (lo + hi) * 0.5
		if arena.outside_wall(inside.lerp(cam, mid)) > limit:
			hi = mid
		else:
			lo = mid
	return inside.lerp(cam, lo)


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
