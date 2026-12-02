extends GutTest
## Chase camera framing (DESIGN §11): ball cam keeps high balls in view the
## way Rocket League's does, walls never yank the camera in, and it stays
## above the floor and out of the stands. The camera is stepped by hand at
## 60 fps over hand-placed skater and ball positions.

const DT := 1.0 / 60.0

var world: SimWorld
var s: Skater
var ball: Ball
var cam: ChaseCamera


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	ball = world.add_ball()
	ball.frozen = true
	cam = ChaseCamera.new()
	cam.target = s
	cam.ball = ball
	cam.arena = world.arena
	world.add_child(cam)
	cam.set_process(false)
	s.input.ball_cam = true


## Puts the skater at [param pos] facing [param heading] and snaps the
## camera there.
func _place(pos: Vector3, heading: Vector3, vel := Vector3.ZERO) -> void:
	s.global_transform = Transform3D(Basis.looking_at(heading, Vector3.UP), pos)
	s.velocity = vel
	cam._initialized = false


func _run(frames: int) -> void:
	for i in frames:
		cam._process(DT)


## Degrees between the view direction and [param p].
func _off_center(p: Vector3) -> float:
	return rad_to_deg((-cam.global_basis.z).angle_to(p - cam.global_position))


func _view_pitch() -> float:
	return rad_to_deg(asin(-cam.global_basis.z.y))


func _view_yaw() -> float:
	var f := -cam.global_basis.z
	return rad_to_deg(atan2(-f.x, -f.z))


## The rider's path from the floor at x = 60 up the +X transition and the
## vert to [param top] m, at [param speed] m/s: one point per frame.
func _ride_up_wall(top: float, speed: float) -> PackedVector3Array:
	var shape := PackedVector3Array()
	var x := 60.0
	while x < 74.0:
		shape.append(Vector3(x, 0.05, 0))
		x += 0.05
	var r := world.arena.transition_radius
	for i in 200:
		var t := float(i) / 199.0 * PI * 0.5
		shape.append(Vector3(82.0 - 0.3 - (r - r * sin(t)), r - r * cos(t), 0))
	var y := r
	while y < top:
		shape.append(Vector3(81.7, y, 0))
		y += 0.05
	var path := PackedVector3Array([shape[0]])
	var step := speed * DT
	var left := step
	for i in range(1, shape.size()):
		var a := shape[i - 1]
		var b := shape[i]
		var seg := a.distance_to(b)
		var d := 0.0
		while seg - d >= left:
			d += left
			path.append(a.lerp(b, d / seg))
			left = step
		left -= seg - d
	return path


func test_ball_cam_tilts_up_to_keep_a_high_ball_in_view() -> void:
	for ball_pos: Vector3 in [Vector3(0, 12, 24), Vector3(0, 25, 20), Vector3(0, 45, 0),
			Vector3(0, 14, 29.6), Vector3(0, 30, 50)]:
		_place(Vector3(0, 0.05, 30), Vector3.FORWARD, Vector3(0, 0, -12))
		ball.global_position = ball_pos
		_run(120)
		assert_lt(_off_center(ball_pos), 35.0, "ball at %s on screen" % ball_pos)
		assert_gt(_view_pitch(), 10.0, "looking up at the ball at %s" % ball_pos)
		assert_gte(cam.global_position.y, cam.floor_clearance - 0.001, "never below the floor")


func test_ball_cam_keeps_the_normal_tilt_for_low_balls() -> void:
	_place(Vector3(0, 0.05, 30), Vector3.FORWARD)
	ball.global_position = Vector3(10, 4, -20)
	_run(120)
	assert_almost_eq(_view_pitch(), rad_to_deg(cam._base_pitch()), 0.5, "like RL: no tilt under ~22°")
	assert_almost_eq(cam.global_position.distance_to(s.global_position + Vector3.UP * cam.look_height),
			Vector2(cam.distance, cam.height - cam.look_height).length(), 0.05, "full distance")


func test_ball_cam_looks_down_from_above_the_ball() -> void:
	_place(Vector3(0, 22, 20), Vector3.FORWARD, Vector3(0, 0, -15))
	ball.global_position = Vector3(0, 1.8, 8)
	_run(120)
	assert_lt(_off_center(ball.global_position), 35.0)
	assert_lt(_view_pitch(), -30.0)


func test_riding_up_the_wall_never_yanks_the_camera() -> void:
	# The ball is out over the field, so ball cam puts the camera behind
	# the rider, out past the wall.
	ball.global_position = Vector3(0, 15, 0)
	var path := _ride_up_wall(15.5, 15.0)
	_place(path[0], Vector3.RIGHT)
	_run(60)
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var last_cam := cam.global_position
	for i in range(1, path.size()):
		s.global_position = path[i]
		_run(1)
		var excess := cam.global_position.distance_to(last_cam) - path[i].distance_to(path[i - 1])
		if excess > worst:
			worst = excess
			worst_at = path[i]
		last_cam = cam.global_position
		if path[i].y < 10.0:
			assert_gt(cam.global_position.distance_to(path[i]), 5.0, "not pulled in at %s" % path[i])
	assert_lt(worst, 0.25, "camera moves smoothly with the rider (worst at %s)" % worst_at)


func test_car_cam_does_not_pull_in_riding_away_from_the_wall() -> void:
	s.input.ball_cam = false
	_place(Vector3(78, 0.3, 0), Vector3.LEFT, Vector3(-15, 0, 0))
	_run(90)
	assert_gt(cam.global_position.distance_to(s.global_position), 5.5)
	assert_gt(cam.global_position.x, 82.0, "behind the bowl wall, which is see-through from there")


func test_camera_stays_out_of_the_stands_at_the_coping() -> void:
	ball.global_position = Vector3(30, 2, 0)
	_place(Vector3(81.8, 16.1, 0), Vector3.FORWARD, Vector3(0, 0, -10))
	_run(120)
	assert_gt(cam.global_position.y, world.arena.wall_height, "up at the coping")
	assert_lte(world.arena.outside_wall(cam.global_position), cam.deck_clearance + 0.01, "over the deck at most")
	assert_lt(_off_center(ball.global_position), 35.0)


func test_ball_overhead_does_not_spin_the_camera() -> void:
	# Riding under a ball hanging 10 m up: while it's nearly overhead the
	# heading holds instead of whipping round.
	_place(Vector3(0, 0.05, 30), Vector3.FORWARD, Vector3(0, 0, -15))
	ball.global_position = Vector3(0.3, 12.6, 24)
	_run(60)
	var start := _view_yaw()
	var max_turn := 0.0
	var z := 30.0
	while z > 20.0:
		z -= 15.0 * DT
		s.global_position.z = z
		_run(1)
		if absf(z - 24.0) < 2.5:
			max_turn = maxf(max_turn, absf(angle_difference(deg_to_rad(start), deg_to_rad(_view_yaw()))))
	assert_lt(rad_to_deg(max_turn), 30.0, "heading holds while the ball is overhead")
	_run(120)
	assert_gt(absf(angle_difference(deg_to_rad(start), deg_to_rad(_view_yaw()))), deg_to_rad(150.0),
			"then turns round to the ball behind")
