extends GutTest
## Riding ramps and the bowl (DESIGN §4 "Ramps & walls").

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()


## Faces the +Z end wall (beside the goal) from [param dist] meters before its vert face, at
## [param speed].
func _approach_end_wall(speed: float, dist: float = 22.0) -> void:
	var z := world.arena.field_length * 0.5 - dist
	s.reset_to(Transform3D(Basis(Vector3.UP, PI), Vector3(15, 0.02, z)))
	world.settle(s)
	s.velocity = s.nose() * speed


## Rides into the end wall, pushing and holding [param buttons] on the flat
## and letting go once on the ramp. Returns {air_time, max_height}.
func _wall_ride(speed: float, buttons: int) -> Dictionary:
	_approach_end_wall(speed)
	s.boost = 100.0
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, buttons)
	var air := 0
	var max_h := 0.0
	var left := false
	for i in 900:
		if s.up().y < 0.95:
			s.input.clear()
		world.step()
		if not s.grounded:
			left = true
			air += 1
			s.input.clear()
		elif left:
			break
		max_h = maxf(max_h, s.global_position.y)
	return {"air_time": air / 60.0, "max_height": max_h}


func test_cruise_speed_clears_the_coping_and_lands_back_in() -> void:
	var r := _wall_ride(s.tuning.cruise_speed, 0)
	assert_gt(r.max_height, world.arena.wall_height, "normal speed should give some air off the coping")
	assert_true(s.grounded)
	assert_true(s.last_landing_clean, "falling straight back down should land clean (fakie)")
	assert_eq(s.launch_kind, Surface.Kind.RAMP)
	world.step(60)
	assert_lt(s.velocity.z, -5.0, "should be rolling back out toward midfield")


func test_boosted_approach_gives_about_double_air_time() -> void:
	var cruise := _wall_ride(s.tuning.cruise_speed, 0)
	var boosted := _wall_ride(s.tuning.max_ground_speed, PlayerInput.BOOST)
	assert_gt(boosted.air_time, cruise.air_time * 1.8, "boosting into the wall should give clearly bigger air")
	assert_gt(boosted.max_height, cruise.max_height + 5.0)
	assert_lt(boosted.max_height, world.arena.ceiling_height - 0.5, "a boosted approach shouldn't need to hit the ceiling")


func test_transitions_keep_speed_apart_from_gravity() -> void:
	# Friction off: only gravity along the surface should change the speed,
	# because velocity is rotated onto each new facet, not projected.
	s.tuning.coast_decel = 0.0
	s.tuning.overspeed_decel = 0.0
	_approach_end_wall(14.0, 5.0)
	var r := world.arena.transition_radius
	world.step_until(func() -> bool: return s.global_position.y >= r, 300)
	assert_true(s.grounded)
	var expected := sqrt(14.0 * 14.0 - 2.0 * s.tuning.slope_gravity * s.global_position.y)
	assert_almost_eq(s.velocity.length(), expected, 0.25)
	assert_almost_eq(s.up().y, 0.0, 0.1, "board should be on the vert, facing the field")


func test_stall_below_coping_and_roll_back_fakie() -> void:
	_approach_end_wall(7.0, 6.0)
	var max_h := 0.0
	var went_fakie := false
	for i in 300:
		world.step()
		assert_true(s.grounded, "should stay on the wall at tick %d" % i)
		max_h = maxf(max_h, s.global_position.y)
		if s.forward_speed() < -3.0 and s.global_position.y < 0.1:
			went_fakie = true
			break
	assert_lt(max_h, world.arena.wall_height)
	assert_true(went_fakie, "should roll back down and out fakie")


func test_slow_sideways_on_vert_drops_off() -> void:
	# On the +X side wall's vert, nose pointing along the wall.
	var x := world.arena.field_width * 0.5
	var basis := Basis.looking_at(Vector3.FORWARD, Vector3.LEFT)
	s.reset_to(Transform3D(basis, Vector3(x - 0.01, 5.0, 0.0)))
	s.grounded = true
	s.surface_kind = Surface.Kind.RAMP
	s.velocity = s.nose() * 1.0
	world.step(3)
	assert_false(s.grounded)
	var ticks := world.step_until(func() -> bool: return s.grounded, 180)
	assert_gt(ticks, 0, "should land back in the bowl")
	assert_lt(s.global_position.y, 4.0)


func test_kicker_launch_counts_as_ramp() -> void:
	var kicker := RampPiece.new()
	kicker.position = Vector3(0, 0, 10)
	world.add_child(kicker)
	await wait_physics_frames(1)
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 25)))
	world.settle(s)
	s.velocity = s.nose() * 12.0
	world.step_until(func() -> bool: return not s.grounded, 200)
	assert_eq(s.launch_kind, Surface.Kind.RAMP)
	var air := world.step_until(func() -> bool: return s.grounded, 200)
	assert_gt(air, 20, "kicker should give real air")
	assert_true(s.last_landing_clean)


func test_flat_ollie_counts_as_flat() -> void:
	s.reset_to(SimWorld.SPAWN)
	world.settle(s)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	assert_eq(s.launch_kind, Surface.Kind.FLAT)


func test_jump_off_a_ramp_still_counts_as_ramp() -> void:
	_approach_end_wall(12.0)
	world.step_until(func() -> bool: return s.global_position.y > 1.0, 300)
	assert_true(s.grounded)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP)
	world.step()
	assert_false(s.grounded)
	assert_eq(s.launch_kind, Surface.Kind.RAMP)


func test_hump_holds_at_cruise_and_launches_when_fast() -> void:
	var hump := RampPiece.new()
	hump.shape = RampPiece.Shape.HUMP
	hump.width = 8.0
	hump.height = 0.8
	hump.length = 14.0
	hump.position = Vector3(0, 0, 10)
	world.add_child(hump)
	await wait_physics_frames(1)
	assert_eq(_air_ticks_over_hump(s.tuning.cruise_speed), 0, "cruise speed should roll over the hump")
	assert_gt(_air_ticks_over_hump(s.tuning.max_ground_speed), 3, "boosted speed should launch off the hump")


func _air_ticks_over_hump(speed: float) -> int:
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 13)))
	world.settle(s)
	s.velocity = s.nose() * speed
	s.input.set_values(Vector2.ZERO, 1.0 if speed <= s.tuning.cruise_speed else 0.0, 0.0, 0)
	var air := 0
	for i in 150:
		world.step()
		if not s.grounded:
			air += 1
	return air
