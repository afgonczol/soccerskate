extends GutTest
## Riding fakie (DESIGN §4): the leading end of the board is "forward" for
## boost, pushing, air pitch and kicks, whichever way the board faces.

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)
	s.boost = 100.0


## Rolling tail-first toward +Z (the nose points -Z) at [param speed], with
## over 100 m of floor ahead.
func _roll_fakie(speed: float) -> void:
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -40)))
	world.settle(s)
	s.boost = 100.0
	s.velocity = -s.nose() * speed
	s.input.clear()
	world.step()


func test_boost_while_fakie_speeds_you_up_the_way_you_are_going() -> void:
	_roll_fakie(15.0)
	assert_true(s.fakie)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	world.step(30)
	assert_gt(s.velocity.z, 25.0, "boost pushes the tail end, the way you're rolling")
	assert_true(s.fakie)


func test_push_while_fakie_pushes_tail_first() -> void:
	_roll_fakie(5.0)
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, 0)
	world.step(120)
	assert_almost_eq(s.velocity.z, s.tuning.cruise_speed, 0.5)


func test_stopping_keeps_the_stance() -> void:
	_roll_fakie(10.0)
	s.input.set_values(Vector2.ZERO, 0.0, 1.0, 0)
	world.step(60)
	assert_almost_eq(s.velocity.length(), 0.0, 0.01)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	world.step(20)
	assert_gt(s.velocity.z, 5.0, "boosting from a stop still goes tail-first")


func test_rolling_forward_again_ends_fakie() -> void:
	_roll_fakie(10.0)
	s.velocity = s.nose() * 10.0
	world.step()
	assert_false(s.fakie)


## Ollies along -Z at [param speed] and turns the board 180° in the air, as a
## spin would.
func _ollie_180(speed: float) -> void:
	s.velocity = s.nose() * speed
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.clear()
	s.global_basis = Basis(Vector3.UP, PI) * s.global_basis
	s.seg_rot.y = PI


func test_boost_after_a_180_in_the_air_goes_forward() -> void:
	_ollie_180(20.0)
	assert_lt(s.lead_sign(), 0.0, "after a 180 the tail leads")
	var vz := s.velocity.z
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	world.step(10)
	assert_lt(s.velocity.z, vz - 5.0, "air boost keeps pushing along -Z")


func test_landing_a_180_rides_fakie_and_boosts_forward() -> void:
	_ollie_180(20.0)
	world.step_until(func() -> bool: return s.grounded, 240)
	assert_true(s.grounded)
	assert_true(s.last_landing_clean)
	assert_true(s.fakie)
	var vz := s.velocity.z
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.BOOST)
	world.step(20)
	assert_lt(s.velocity.z, vz - 10.0, "boost after landing fakie keeps going along -Z")


func test_pulling_back_fakie_lifts_the_leading_end() -> void:
	_roll_fakie(15.0)
	s.input.set_values(Vector2(0, -1), 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	s.input.set_values(Vector2(0, -1), 0.0, 0.0, 0)
	world.step(12)
	assert_gt(s.lead().y, 0.3, "the tail (leading end) pitches up, ready to boost upward")


func test_fakie_kick_goes_the_way_you_are_going() -> void:
	var ball := world.add_ball(Vector3(0, BallTuning.new().radius, 0))
	world.add_match()
	world.soccer.phase = SoccerMatch.Phase.PLAYING
	world.soccer.clock = 300.0
	# Nose toward -Z, rolling fakie (+Z) toward the ball at the origin.
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -ball.radius() - 1.5)))
	world.settle(s)
	s.velocity = -s.nose() * 4.0
	s.input.clear()
	world.step()
	assert_true(s.fakie)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.KICK)
	world.step(3)
	assert_gt(ball.velocity.z, 20.0, "kicked along travel (+Z), not back past the nose")
