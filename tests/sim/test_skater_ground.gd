extends GutTest
## Headless simulation tests for ground movement and boost (DESIGN §4).

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)


func test_settles_on_floor() -> void:
	assert_true(s.grounded)
	assert_almost_eq(s.global_position.y, 0.0, 0.02)


func test_push_reaches_cruise_speed_and_stops_there() -> void:
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, 0)
	world.step(5 * 60)
	assert_almost_eq(s.forward_speed(), s.tuning.cruise_speed, 0.05)
	assert_true(s.grounded)
	assert_lt(s.global_position.z, -10.0, "should have rolled along the nose (-Z)")


func test_coasting_bleeds_speed() -> void:
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, 0)
	world.step(4 * 60)
	var v0 := s.forward_speed()
	s.input.clear()
	world.step(60)
	assert_almost_eq(s.forward_speed(), v0 - s.tuning.coast_decel, 0.05)


func test_brake_stops_quickly() -> void:
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, 0)
	world.step(4 * 60)
	s.input.set_values(Vector2.ZERO, 0.0, 1.0, 0)
	var ticks := world.step_until(func() -> bool: return s.forward_speed() < 0.01, 120)
	assert_between(ticks, 1, ceili(s.tuning.cruise_speed / s.tuning.brake_decel * 60.0) + 2)


func test_boost_reaches_max_ground_speed_and_drains() -> void:
	s.boost = 100.0
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, PlayerInput.BOOST)
	world.step(60)
	assert_almost_eq(s.boost, 100.0 - s.tuning.boost_drain, 0.5, "boost drains ~33/s")
	world.step(60)
	assert_almost_eq(s.forward_speed(), s.tuning.max_ground_speed, 0.05)
	assert_true(s.grounded)


func test_boost_runs_out_after_about_three_seconds() -> void:
	s.boost = 100.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	var ticks := world.step_until(func() -> bool: return s.boost <= 0.0, 400)
	assert_almost_eq(ticks / 60.0, 100.0 / s.tuning.boost_drain, 0.05)


func test_turn_radius_grows_with_speed() -> void:
	var slow := _yaw_rate_at_speed(4.0)
	var fast := _yaw_rate_at_speed(18.0)
	assert_gt(slow, fast, "turning should be sharper at low speed")


func test_steer_right_turns_right() -> void:
	s.input.set_values(Vector2(1, 0), 1.0, 0.0, 0)
	world.step(30)
	# Nose starts at -Z; turning right swings it toward +X.
	assert_gt(s.nose().x, 0.1)


func _yaw_rate_at_speed(speed: float) -> float:
	s.reset_to(SimWorld.SPAWN)
	world.settle(s)
	s.boost = 100.0
	s.velocity = s.nose() * speed
	s.input.set_values(Vector2(1, 0), 0.0, 0.0, 0)
	var before := s.nose()
	world.step(10)
	return before.signed_angle_to(s.nose(), Vector3.DOWN) / (10.0 / 60.0)


func test_powerslide_turns_sharper_and_sheds_speed() -> void:
	var carve := _turn_after(Vector2(1, 0), 0.0)
	var carve_speed := absf(s.forward_speed())
	var slide := _turn_after(Vector2(1, 0), 1.0)
	var slide_speed := absf(s.forward_speed())
	assert_gt(slide, carve * 1.6, "powerslide should turn much harder than a carve")
	assert_lt(slide_speed, carve_speed - 1.5, "powerslide should cost speed")


func test_push_works_fakie() -> void:
	s.global_basis = Basis(Vector3.UP, PI) * s.global_basis
	s.velocity = -s.nose() * 3.0
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, 0)
	world.step(120)
	assert_almost_eq(s.forward_speed(), -s.tuning.cruise_speed, 0.1)


func _turn_after(steer: Vector2, brake: float) -> float:
	s.reset_to(SimWorld.SPAWN)
	world.settle(s)
	s.velocity = s.nose() * 10.0
	s.input.set_values(steer, 0.0, brake, 0)
	# Summed tick by tick: a powerslide turns past 180° in half a second.
	var turned := 0.0
	for i in 30:
		var before := s.nose()
		world.step()
		turned += absf(before.signed_angle_to(s.nose(), Vector3.UP))
	return turned
