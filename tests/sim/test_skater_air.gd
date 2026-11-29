extends GutTest
## Headless simulation tests for jumping and air boost (DESIGN §4).

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)


func _peak_height(hold_ticks: int) -> float:
	var peak := 0.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	for i in 180:
		if i == hold_ticks:
			s.input.clear()
		world.step()
		peak = maxf(peak, s.global_position.y)
		if i > 2 and s.grounded:
			break
	return peak


func test_ollie_pops_instantly() -> void:
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	assert_false(s.grounded, "jump should leave the ground on the press tick")
	assert_gt(s.velocity.y, 0.0)


func test_holding_jump_goes_higher() -> void:
	var tap := _peak_height(1)
	world.settle(s)
	var held := _peak_height(30)
	assert_gt(held, tap * 1.3, "held jump should be clearly higher than a tap")
	var g := s.tuning.gravity
	assert_almost_eq(tap, s.tuning.jump_speed * s.tuning.jump_speed / (2.0 * g), 0.15)


func test_lands_back_on_floor() -> void:
	_peak_height(1)
	assert_true(s.grounded)
	assert_almost_eq(s.global_position.y, 0.0, 0.02)
	assert_eq(s.jumps_used, 0)


func test_second_jump_in_window() -> void:
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.clear()
	world.step(20)
	var vy_before := s.velocity.y
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	assert_eq(s.jumps_used, 2)
	assert_gt(s.velocity.y, vy_before + s.tuning.second_jump_speed * 0.9)


func test_no_third_jump() -> void:
	for press in 3:
		s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
		world.step()
		s.input.clear()
		world.step(8)
	assert_eq(s.jumps_used, 2)


func test_second_jump_window_expires() -> void:
	s.tuning.second_jump_window = 0.2
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.clear()
	world.step(20)  # 0.33 s, past the window but still airborne
	assert_false(s.grounded)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	assert_eq(s.jumps_used, 1)


func test_air_boost_full_strength_along_nose() -> void:
	s.boost = 100.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	var v0 := s.velocity
	world.step(15)
	var gained := (s.velocity - v0).dot(s.nose())
	assert_almost_eq(gained, s.tuning.boost_accel * 0.25, 0.3)


func test_speed_capped_in_air() -> void:
	s.boost = 1000.0
	s.velocity = s.nose() * 22.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	world.step(60)
	assert_lte(s.velocity.length(), s.tuning.max_speed + 0.001)
