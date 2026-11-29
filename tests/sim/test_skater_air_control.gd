extends GutTest
## Air control and landing rules (DESIGN §4 "Air").

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)


## Big pop so there's time to rotate.
func _launch(up_speed: float = 12.0, forward: float = 0.0) -> void:
	s.velocity = s.nose() * forward
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.velocity.y = up_speed
	s.input.clear()


func test_stick_forward_pitches_nose_down() -> void:
	_launch()
	s.input.set_values(Vector2(0, 1), 0.0, 0.0, 0)
	world.step(15)
	assert_lt(s.nose().y, -0.5)


func test_stick_right_yaws_right() -> void:
	_launch()
	s.input.set_values(Vector2(1, 0), 0.0, 0.0, 0)
	world.step(10)
	assert_gt(s.nose().x, 0.3, "nose starts at -Z and should swing toward +X")
	assert_almost_eq(s.up().y, 1.0, 0.01, "yaw shouldn't tilt the board")


func test_air_roll_rolls_right() -> void:
	_launch()
	s.input.set_values(Vector2(1, 0), 0.0, 0.0, PlayerInput.AIR_ROLL)
	world.step(10)
	assert_gt(s.up().x, 0.3, "rolling right tips the board's up toward +X")
	assert_almost_eq(s.nose().y, 0.0, 0.05)


func test_rotation_reaches_max_rate_then_damps() -> void:
	_launch()
	s.input.set_values(Vector2(0, 1), 0.0, 0.0, 0)
	world.step(20)
	assert_almost_eq(s.ang_vel.x, -s.tuning.air_pitch_rate, 0.01)
	s.input.clear()
	var ticks := world.step_until(func() -> bool: return s.ang_vel.length() < 0.01, 60)
	assert_between(ticks, 1, ceili(s.tuning.air_pitch_rate / s.tuning.air_rot_accel * 60.0) + 1)


func test_full_backflip_is_possible_in_a_big_air() -> void:
	_launch(14.0)
	s.input.set_values(Vector2(0, -1), 0.0, 0.0, 0)
	var turned := 0.0
	var prev_nose := s.nose()
	for i in 90:
		world.step()
		turned += prev_nose.angle_to(s.nose())
		prev_nose = s.nose()
		if s.grounded:
			break
	assert_gt(turned, TAU, "should get at least one full rotation")


func test_tilted_landing_bails_but_rights_the_board() -> void:
	s.tuning.auto_align_rate = 0.0
	_launch(8.0, 5.0)
	s.global_basis = Basis(Vector3.RIGHT, deg_to_rad(70.0)) * s.global_basis
	s.ang_vel = Vector3.ZERO
	world.step_until(func() -> bool: return s.grounded, 180)
	assert_true(s.grounded)
	assert_false(s.last_landing_clean)
	assert_almost_eq(s.up().y, 1.0, 0.01, "bad landing should put the board back on its wheels")
	assert_almost_eq(s.velocity.length(), 5.0, 0.3, "bails keep your speed")


func test_auto_align_saves_a_tilted_landing() -> void:
	_launch(8.0, 5.0)
	s.global_basis = Basis(Vector3.RIGHT, deg_to_rad(70.0)) * s.global_basis
	s.ang_vel = Vector3.ZERO
	world.step_until(func() -> bool: return s.grounded, 180)
	assert_true(s.last_landing_clean)


func test_fakie_landing_is_clean() -> void:
	s.tuning.auto_align_rate = 0.0
	_launch(8.0, 6.0)
	s.global_basis = Basis(Vector3.UP, PI) * s.global_basis
	world.step_until(func() -> bool: return s.grounded, 180)
	assert_true(s.last_landing_clean)
	assert_lt(s.forward_speed(), -5.0, "should roll away fakie")


func test_sideways_landing_bails() -> void:
	s.tuning.auto_align_rate = 0.0
	_launch(8.0, 6.0)
	s.global_basis = Basis(Vector3.UP, PI / 2.0) * s.global_basis
	world.step_until(func() -> bool: return s.grounded, 180)
	assert_false(s.last_landing_clean)
	assert_almost_eq(absf(s.forward_speed()), 6.0, 0.3, "righted along the travel direction")


func test_second_jump_pops_along_board_up() -> void:
	_launch(4.0)
	s.global_basis = Basis(Vector3.RIGHT, deg_to_rad(-90.0)) * s.global_basis  # board up now points along -Z
	s.ang_vel = Vector3.ZERO
	world.step()  # release jump so the next press registers
	var up := s.up()
	var v0 := s.velocity
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	var dv := s.velocity - v0
	assert_gt(dv.dot(up), s.tuning.second_jump_speed * 0.9)
