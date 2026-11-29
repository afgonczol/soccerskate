extends GutTest
## Ball physics (DESIGN §6): floaty, bouncy, rolls in the bowl, stays in.
## Distances and speeds are at the game's 2× Rocket League scale.

var world: SimWorld
var ball: Ball


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	ball = world.add_ball(Vector3(0, 16, 0))


func test_dropped_ball_bounces_lower_and_settles() -> void:
	var peaks: Array[float] = []
	var rising := false
	var prev_y := ball.global_position.y
	for i in 600:
		world.step()
		var y := ball.global_position.y
		# (Ignore float jitter once it's resting on the floor.)
		if rising and y < prev_y and prev_y > ball.radius() + 0.05:
			peaks.append(prev_y)
		rising = y > prev_y
		prev_y = y
	assert_gt(peaks.size(), 1, "should bounce more than once")
	assert_lt(peaks[0], 16.0)
	assert_gt(peaks[0], 6.0, "lively bounce")
	for k in range(1, peaks.size()):
		assert_lt(peaks[k], peaks[k - 1])
	assert_almost_eq(ball.global_position.y, ball.radius(), 0.02, "comes to rest on the floor")
	assert_lt(ball.velocity.length(), 0.2)


func test_falls_like_a_skater() -> void:
	# Rocket League: the ball and the cars share one gravity.
	assert_eq(ball.tuning.gravity, SkaterTuning.new().gravity)


func test_rolls_up_the_bowl_and_back_without_hopping() -> void:
	# Wide of the goal mouth.
	ball.reset_to(Vector3(30, ball.radius(), world.arena.field_length * 0.5 - 50.0))
	world.step()
	ball.velocity = Vector3(0, 0, 17)
	var max_y := 0.0
	var left_surface := false
	for i in 480:
		world.step()
		max_y = maxf(max_y, ball.global_position.y)
		# Rolling: never more than a hair off the floor or wall.
		var probe := PhysicsRayQueryParameters3D.create(ball.global_position,
				ball.global_position + Vector3(0, -1.2, 1.2).normalized() * (ball.radius() + 0.8), Surface.LAYER_WORLD)
		if max_y < ball.radius() + 3.5 and world.get_world_3d().direct_space_state.intersect_ray(probe).is_empty() \
				and ball.global_position.y > ball.radius() + 0.6:
			left_surface = true
	assert_gt(max_y, ball.radius() + 3.5, "rolled well up the transition")
	assert_false(left_surface, "shouldn't hop off the curve on the way up")
	assert_lt(ball.global_position.z, world.arena.field_length * 0.5 - 10.0, "rolled back out")


func test_stays_inside_the_arena() -> void:
	var a := world.arena
	for dir: Vector3 in [Vector3(1, 1, 0.3), Vector3(-0.4, 2, 1), Vector3(0.2, 0.3, -1), Vector3(1, 0.05, 1)]:
		ball.reset_to(Vector3(0, 2, 0))
		world.step()
		ball.velocity = dir.normalized() * ball.tuning.max_speed
		for i in 600:
			world.step()
			var p := ball.global_position
			assert_lt(absf(p.x), a.field_width * 0.5 + 0.5, "escaped sideways")
			assert_lt(p.y, a.ceiling_height, "went through the ceiling")
			assert_gt(p.y, 0.0, "fell through the floor")
			if absf(p.x) > a.goal_width * 0.5:
				assert_lt(absf(p.z), a.field_length * 0.5 + 0.5, "escaped past an end wall")
			else:
				assert_lt(absf(p.z), a.field_length * 0.5 + a.goal_depth, "escaped through the goal")


func test_rolls_into_the_goal() -> void:
	ball.reset_to(Vector3(4, ball.radius(), 80))
	world.step()
	ball.velocity = Vector3(0, 0, 30)
	var crossed := 0
	for i in 120:
		world.step()
		crossed = world.arena.goal_crossed(ball.global_position, ball.radius())
		if crossed != 0:
			break
	assert_eq(crossed, 1)


func test_frozen_ball_stays_put() -> void:
	ball.reset_to(Vector3(0, 5, 0))
	ball.frozen = true
	world.step(30)
	assert_eq(ball.global_position, Vector3(0, 5, 0))


func test_rocket_league_numbers() -> void:
	# Rocket League's, with lengths and speeds × 2.
	var t := BallTuning.new()
	assert_eq(t.radius, 0.9125 * 2.0)
	assert_eq(t.gravity, 6.5 * 2.0)
	assert_eq(t.max_speed, 60.0 * 2.0)
	assert_eq(t.bounce, 0.6)
	assert_eq(t.max_spin, 6.0)


func test_sliding_ball_picks_up_topspin() -> void:
	ball.reset_to(Vector3(0, ball.radius(), 0))
	world.step()
	ball.velocity = Vector3(20, -8, 0)
	world.step(5)
	# Rolling toward +X spins about -Z.
	assert_lt(ball.spin.z, -1.0, "friction turns the slide into roll")
	assert_lt(ball.velocity.x, 20.0, "and that costs some speed")


func test_backspin_checks_a_bounce() -> void:
	var ends: Array[float] = []
	for spin_z: float in [0.0, 6.0]:
		ball.reset_to(Vector3(0, 4, 0))
		world.step()
		ball.velocity = Vector3(8, -6, 0)
		ball.spin = Vector3(0, 0, spin_z)  # +Z spin is backspin for travel along +X
		world.step_until(func() -> bool: return ball.bounces > 0, 120)
		world.step(2)
		ends.append(ball.velocity.x)
		ball.bounces = 0
	assert_lt(ends[1], ends[0] - 1.0, "backspin bites on the bounce")
