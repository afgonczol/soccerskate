class_name SkaterMotor
extends RefCounted
## Movement rules for a skater (docs/DESIGN.md §4). Stateless: everything it
## changes lives on the Skater, so a tick can be re-run from recorded state.
##
## Phase 0 version: flat-ground push, coast, brake, carve, ollie, second
## jump, ground and air boost. Ramps, powerslides and air control come in
## Phase 1.

## Steepest surface still treated as ground.
const FLOOR_MAX_ANGLE := deg_to_rad(50.0)
## Downward speed kept while grounded so the board stays in contact.
const STICK_SPEED := 1.0
## How far below the board we look for ground before going airborne.
const SNAP_DISTANCE := 0.25


static func step(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	if s.grounded:
		_ground(s, inp, t, dt)
	else:
		_air(s, inp, t, dt)
	_move(s, dt)


static func _ground(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	var speed := s.forward_speed()
	var speed_frac := clampf(absf(speed) / t.max_ground_speed, 0.0, 1.0)

	# Carve: the heading turns and velocity follows it.
	var turn_rate := lerpf(t.turn_rate_slow, t.turn_rate_fast, speed_frac)
	if absf(inp.steer.x) > 0.0:
		s.global_basis = Basis(Vector3.UP, -inp.steer.x * turn_rate * dt) * s.global_basis
		s.global_basis = s.global_basis.orthonormalized()

	var boosting := inp.is_held(PlayerInput.BOOST) and s.boost > 0.0
	if boosting:
		speed = minf(speed + t.boost_accel * dt, maxf(speed, t.max_ground_speed))
		s.boost = maxf(s.boost - t.boost_drain * dt, 0.0)
	elif inp.push > 0.0 and speed < t.cruise_speed:
		speed = minf(speed + t.push_accel * inp.push * dt, t.cruise_speed)
	elif speed > t.cruise_speed:
		speed = maxf(speed - t.overspeed_decel * dt, t.cruise_speed)
	else:
		speed = move_toward(speed, 0.0, t.coast_decel * dt)

	if inp.brake > 0.0 and not boosting:
		speed = move_toward(speed, 0.0, t.brake_decel * inp.brake * dt)

	s.velocity = s.nose() * speed + Vector3.DOWN * STICK_SPEED

	if s.just_pressed(PlayerInput.JUMP):
		s.velocity.y = t.jump_speed
		s.grounded = false
		s.air_time = 0.0
		s.jumps_used = 1
		s.jump_hold_left = t.jump_hold_time


static func _air(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	s.air_time += dt

	# Holding jump right after the pop gives a higher ollie.
	if s.jump_hold_left > 0.0:
		if inp.is_held(PlayerInput.JUMP):
			s.velocity.y += t.jump_hold_accel * dt
			s.jump_hold_left = maxf(s.jump_hold_left - dt, 0.0)
		else:
			s.jump_hold_left = 0.0

	# Second jump: one extra pop within the window after leaving the ground.
	if s.just_pressed(PlayerInput.JUMP) and s.jumps_used < 2 and s.air_time <= t.second_jump_window:
		s.velocity.y = maxf(s.velocity.y, 0.0) + t.second_jump_speed
		s.jumps_used = 2
		s.jump_hold_left = 0.0

	s.velocity.y -= t.gravity * dt

	# Air boost at full strength, along the nose.
	if inp.is_held(PlayerInput.BOOST) and s.boost > 0.0:
		s.velocity += s.nose() * t.boost_accel * dt
		s.boost = maxf(s.boost - t.boost_drain * dt, 0.0)

	s.velocity = s.velocity.limit_length(t.max_speed)


static func _move(s: Skater, dt: float) -> void:
	var was_grounded := s.grounded
	var result := KinematicMover.slide(s, s.velocity, dt)
	s.velocity = result.velocity
	var floor_normal := result.best_floor(Vector3.UP, FLOOR_MAX_ANGLE)

	if was_grounded:
		if floor_normal == Vector3.ZERO:
			# Rolled off something. Stick to ground just below, or take off.
			var snap := s.move_and_collide(Vector3.DOWN * SNAP_DISTANCE, true)
			if snap != null and snap.get_normal().angle_to(Vector3.UP) <= FLOOR_MAX_ANGLE:
				s.move_and_collide(Vector3.DOWN * SNAP_DISTANCE)
			else:
				s.grounded = false
				s.air_time = 0.0
				s.jumps_used = 0
		if s.grounded:
			s.velocity.y = 0.0
	elif floor_normal != Vector3.ZERO and s.velocity.y <= 0.0:
		_land(s)


static func _land(s: Skater) -> void:
	s.grounded = true
	s.air_time = 0.0
	s.jumps_used = 0
	s.jump_hold_left = 0.0
	# Wheels only roll along the nose.
	var flat_nose := s.nose()
	s.velocity = flat_nose * s.velocity.dot(flat_nose)
