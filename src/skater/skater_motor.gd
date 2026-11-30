class_name SkaterMotor
extends RefCounted
## Movement rules for a skater (docs/DESIGN.md §4). Stateless: everything it
## changes lives on the Skater, so a tick can be re-run from recorded state.
##
## Grounded, the board sticks to any rideable surface (floor, ramps, bowl
## walls): five rays (center + four wheels) find the surface, the board turns
## to match it, and velocity is rotated with it rather than projected, so
## curved transitions don't eat speed. Gravity along the surface is
## [member SkaterTuning.slope_gravity], lower than air gravity (ramp assist).
## The board launches when the surface runs out (a lip, the coping) or curves
## away faster than gravity can hold it (a hump at speed).
##
## In the air, the stick drives RL-style rotation, and with the stick neutral
## the board auto-aligns to where it will land.
##
## Holding grind near a GrindRail locks the board onto it; it then slides
## along the rail until you jump off, the rail ends, or you lose balance
## (TrickSystem runs the balance). Tricks hook in through TrickSystem's
## on_* functions at the moments that matter: leaving the ground, landing,
## and getting on or off a rail.

## Rays start this far above the board, along its up.
const PROBE_LIFT := 0.5
## Ground this far below the board still counts as contact.
const SNAP_DISTANCE := 0.35
## Wheel contact points in board space (x right, -z nose).
const WHEEL_OFFSETS: Array[Vector3] = [
	Vector3(-0.12, 0.0, -0.38), Vector3(0.12, 0.0, -0.38),
	Vector3(-0.12, 0.0, 0.38), Vector3(0.12, 0.0, 0.38),
]
const WHEELBASE := 0.76
## A surface tilted more than this from the board is a wall, not a
## continuation of the ride.
const MAX_NORMAL_STEP := deg_to_rad(50.0)
## Surfaces steeper than this (normal.y below) count as walls for the
## drop-off rule, and you can't push on them.
const STEEP_Y := 0.35
const PUSH_MAX_Y := 0.77  # ~40° slope
const FLAT_Y := 0.95
## Stick deflection below which auto-align may take over.
const STICK_NEUTRAL := 0.2


class Contact:
	extends RefCounted
	var hit := false
	var kind: int = Surface.Kind.FLAT
	var point := Vector3.ZERO
	## Wheel-averaged surface normal.
	var normal := Vector3.UP
	## Height of the board origin above the surface (negative = below it).
	var distance := 0.0
	## Curvature along the travel direction (1/m). Positive means the surface
	## falls away ahead (convex), negative means it rises (concave).
	var curvature := 0.0


static func step(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	s.grind_cooldown = maxf(s.grind_cooldown - dt, 0.0)
	if s.is_grinding():
		_grind(s, inp, t, dt)
	elif s.grounded:
		_ground(s, inp, t, dt)
	else:
		_air(s, inp, t, dt)


# --- Ground ---------------------------------------------------------------

static func _ground(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	if _try_lock_rail(s, inp, t):
		_grind(s, inp, t, dt)
		return
	var n := s.up()
	var speed := s.forward_speed()
	var abs_speed := absf(speed)
	# Riding fakie once it's clearly rolling tail-first. Near a standstill the
	# last direction holds. Pushing and boosting drive the leading end.
	if speed > 1.0:
		s.fakie = false
	elif speed < -1.0:
		s.fakie = true
	var lead := s.lead_sign()

	# Carve, sharper when powersliding. Rotating the board rotates the
	# direction of travel with it, forward or fakie.
	var sliding := inp.brake > 0.3 and absf(inp.steer.x) > 0.3 and abs_speed > 4.0 and not s.is_manualing()
	var turn_rate := lerpf(t.turn_rate_slow, t.turn_rate_fast, clampf(abs_speed / t.max_ground_speed, 0.0, 1.0))
	if sliding:
		turn_rate *= t.powerslide_turn_mult
	var yaw := -inp.steer.x * turn_rate * dt

	# Gravity along the surface speeds you up downhill, slows you uphill,
	# and turns the board toward the fall line on a sideways slope.
	var g_t := _tangent(Vector3.DOWN * t.slope_gravity, n)
	speed += g_t.dot(s.nose()) * dt
	if abs_speed > 1.0:
		var lateral := g_t.dot(s.global_basis.x)
		yaw -= signf(speed) * t.slope_turn * lateral / maxf(abs_speed, 4.0) * dt
	if yaw != 0.0:
		s.global_basis = (Basis(n, yaw) * s.global_basis).orthonormalized()

	# On a manual you're balancing on two wheels: no pushing or braking
	# (on a keyboard, those keys are the balance).
	var manual := s.is_manualing()
	var push := 0.0 if manual else inp.push
	var brake := 0.0 if manual else inp.brake
	var boosting := s.is_boosting()
	if boosting:
		speed = lead * minf(lead * speed + t.boost_accel * dt, maxf(lead * speed, t.max_ground_speed))
		s.boost = maxf(s.boost - t.boost_drain * dt, 0.0)
	elif push > 0.0 and n.y >= PUSH_MAX_Y and absf(speed) < t.cruise_speed:
		speed = clampf(speed + lead * t.push_accel * push * dt, -t.cruise_speed, t.cruise_speed)
	elif absf(speed) > t.cruise_speed and n.y >= FLAT_Y:
		speed = move_toward(speed, signf(speed) * t.cruise_speed, t.overspeed_decel * dt)
	else:
		speed = move_toward(speed, 0.0, t.coast_decel * dt)

	if sliding:
		speed = move_toward(speed, 0.0, t.powerslide_decel * dt)
	elif brake > 0.0 and not boosting:
		speed = move_toward(speed, 0.0, t.brake_decel * brake * dt)
	speed = clampf(speed, -t.max_speed, t.max_speed)

	s.velocity = s.nose() * speed

	if s.just_pressed(PlayerInput.JUMP):
		s.velocity += n * t.jump_speed
		_leave_ground(s, t, true)
		_move_air(s, t, dt)
		return

	_move_ground(s, t, dt, speed)


static func _move_ground(s: Skater, t: SkaterTuning, dt: float, speed: float) -> void:
	var result := KinematicMover.slide(s, s.velocity, dt)
	# Running into a transition just steers the board up it; running into
	# a wall costs the speed that went into it.
	for cn in result.normals:
		if cn.dot(s.up()) < cos(MAX_NORMAL_STEP):
			speed = result.velocity.dot(s.nose())
			break

	var c := probe(s, s.nose() * speed)
	if not c.hit:
		_leave_ground(s, t, false)
		s.velocity = s.nose() * speed
		return
	# The surface curves away faster than gravity (plus a little arcade grip)
	# can hold the board on it: launch.
	if c.curvature > 0.0 and speed * speed * c.curvature > t.gravity * maxf(c.normal.y, 0.0) + t.stick_accel:
		_leave_ground(s, t, false)
		s.velocity = s.nose() * speed
		return
	# Too slow riding sideways across a near-vertical wall: drop off it.
	if c.normal.y < STEEP_Y and absf(speed) < t.wall_min_speed and absf(s.nose().y) < 0.7:
		_leave_ground(s, t, false)
		s.velocity = s.nose() * speed + c.normal
		return

	_align_up(s, c.normal)
	if absf(c.distance) > 0.001:
		s.move_and_collide(-c.normal * c.distance)
	s.surface_kind = c.kind
	s.velocity = s.nose() * speed


static func _leave_ground(s: Skater, t: SkaterTuning, jumped: bool) -> void:
	s.grounded = false
	s.launch_kind = Surface.Kind.RAMP if s.surface_kind == Surface.Kind.RAMP else Surface.Kind.FLAT
	s.air_time = 0.0
	s.ang_vel = Vector3.ZERO
	# Rolling off something leaves only the second jump, like the cars.
	s.jumps_used = 1
	s.jump_hold_left = t.jump_hold_time if jumped else 0.0
	TrickSystem.on_leave_ground(s, t)
	s.pitch_lead = s.lead_sign()


# --- Air ------------------------------------------------------------------

static func _air(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	s.air_time += dt

	# Holding jump right after the pop gives a higher ollie.
	if s.jump_hold_left > 0.0:
		if inp.is_held(PlayerInput.JUMP):
			s.velocity += s.up() * t.jump_hold_accel * dt
			s.jump_hold_left = maxf(s.jump_hold_left - dt, 0.0)
		else:
			s.jump_hold_left = 0.0

	# Second jump: one extra pop along the board's up, within the window. With
	# the stick tilted it's a board whack instead.
	if s.just_pressed(PlayerInput.JUMP) and s.jumps_used < 2 and s.air_time <= t.second_jump_window \
			and inp.steer.length() >= t.whack_stick and s.flip_trick < 0:
		_board_whack(s, inp, t)
	elif s.just_pressed(PlayerInput.JUMP) and s.jumps_used < 2 and s.air_time <= t.second_jump_window:
		var up := s.up()
		var along := s.velocity.dot(up)
		if along < 0.0:
			s.velocity -= up * along
		s.velocity += up * t.second_jump_speed
		s.jumps_used = 2
		s.jump_hold_left = 0.0

	if _try_lock_rail(s, inp, t):
		_grind(s, inp, t, dt)
		return

	_air_rotate(s, inp, t, dt)

	s.velocity.y -= t.gravity * dt
	if s.is_boosting():
		s.velocity += s.lead() * t.boost_accel * dt
		s.boost = maxf(s.boost - t.boost_drain * dt, 0.0)
	s.velocity = s.velocity.limit_length(t.max_speed)

	_move_air(s, t, dt)


## The rider grabs the board and swings it in the stick's direction, like a
## Rocket League dodge: a burst of speed that way, no upward pop, and for
## [member SkaterTuning.whack_time] the swinging board can hit the ball hard
## (Contacts). Uses up the second jump.
static func _board_whack(s: Skater, inp: PlayerInput, t: SkaterTuning) -> void:
	var fwd := heading(s)
	var right := fwd.cross(Vector3.UP)
	var dir := (fwd * inp.steer.y + right * inp.steer.x).normalized()
	s.velocity.y = maxf(s.velocity.y, 0.0)
	s.velocity += dir * t.whack_dodge_speed
	# Swing round to face the new direction of travel (forward or fakie,
	# whichever is closer), so a sideways whack still lands clean. Whichever
	# end then points along travel leads.
	var travel := Vector3(s.velocity.x, 0.0, s.velocity.z)
	if travel.length() > 1.0:
		var lead := heading(s)
		if travel.dot(lead) < 0.0:
			travel = -travel
		var turn := atan2(lead.cross(travel).y, lead.dot(travel))
		s.global_basis = (Basis(Vector3.UP, turn) * s.global_basis).orthonormalized()
		s.set_lead(s.velocity.dot(s.nose()) >= 0.0)
	s.jumps_used = 2
	s.jump_hold_left = 0.0
	s.ang_vel = Vector3.ZERO
	s.whack_left = t.whack_time
	s.whack_dir = dir
	s.whack_hit = false
	TrickSystem.on_whack(s, t)


static func _air_rotate(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	var stick := inp.steer
	# Mid-swing the stick picked the whack's direction, not a rotation.
	if s.is_whacking():
		stick = Vector2.ZERO
	var rolling := inp.is_held(PlayerInput.AIR_ROLL)
	# Local axes: x pitch (stick forward = nose down), y yaw, z roll. Up and
	# down also pick flip and grab variants, so pitch is damped while one
	# plays (spinning a grab is fine).
	var pitch_scale := t.trick_pitch_control if s.flip_trick >= 0 or s.grab_trick >= 0 else 1.0
	# Pitch is relative to the leading end, so pulling back always lifts the
	# end you boost toward, fakie or not.
	if absf(stick.y) < STICK_NEUTRAL and absf(s.ang_vel.x) < 0.5:
		s.pitch_lead = s.lead_sign()
	var target := Vector3(-stick.y * t.air_pitch_rate * pitch_scale * s.pitch_lead, 0.0, 0.0)
	if rolling:
		target.z = -stick.x * t.air_roll_rate
	else:
		target.y = -stick.x * t.air_yaw_rate
	s.ang_vel = s.ang_vel.move_toward(target, t.air_rot_accel * dt)
	# Counted for spins and body flips (pitch toward the leading end, so a
	# fakie backflip is still a backflip). Auto-align below isn't.
	s.seg_rot += Vector3(s.ang_vel.x * s.pitch_lead, s.ang_vel.y, s.ang_vel.z) * dt
	if s.ang_vel.length_squared() > 1e-8:
		var rot := Basis(s.ang_vel.normalized(), s.ang_vel.length() * dt)
		s.global_basis = (s.global_basis * rot).orthonormalized()

	if t.auto_align_rate > 0.0 and stick.length() < STICK_NEUTRAL and not rolling:
		var land_n := predict_landing_normal(s, t.auto_align_lookahead, t.gravity)
		if land_n != Vector3.ZERO:
			_rotate_up_toward(s, land_n, t.auto_align_rate * dt)


static func _move_air(s: Skater, t: SkaterTuning, dt: float) -> void:
	var incoming := s.velocity
	var result := KinematicMover.slide(s, s.velocity, dt)
	s.velocity = result.velocity
	# Land on the first rideable surface we were moving into. Merely brushing
	# along one (falling down past the vert after a coping launch) isn't a
	# landing.
	for i in result.normals.size():
		var n := result.normals[i]
		if Surface.is_rideable(Surface.kind_of(result.colliders[i])) and n.y > -0.3 and incoming.dot(n) < 0.0:
			s.velocity = incoming
			_land(s, t, n)
			return


## Puts the board back on its wheels on the surface it touched. Clean if the
## board was within tolerance of the surface, the nose was lined up with
## travel (forward or fakie) and no flip or grab was still playing;
## otherwise it's a bail. Either way you keep rolling with your speed; a
## bail only costs the combo.
static func _land(s: Skater, t: SkaterTuning, contact_normal: Vector3) -> void:
	var c := probe_along(s, s.global_position, contact_normal)
	var n := c.normal if c.hit else contact_normal
	var v_t := _tangent(s.velocity, n)
	var nose_t := _tangent(s.nose(), n)
	var lead_before := s.lead_sign()

	var tilt_ok := s.up().dot(n) >= cos(deg_to_rad(t.land_tilt_tolerance))
	var heading_ok := true
	if v_t.length() > 1.0 and nose_t.length() > 0.1:
		var a := nose_t.angle_to(v_t)
		var tol := deg_to_rad(t.land_heading_tolerance)
		heading_ok = a <= tol or a >= PI - tol
	var clean := tilt_ok and heading_ok and TrickSystem.can_land_clean(s)

	var new_nose := nose_t
	if not clean or new_nose.length() < 0.1:
		if v_t.length() > 0.5:
			new_nose = v_t if v_t.dot(nose_t) >= 0.0 else -v_t
		elif new_nose.length() < 0.1:
			new_nose = _tangent(-s.global_basis.y, n)  # nose was along n; use where the deck faced
			if new_nose.length() < 0.1:
				new_nose = _tangent(Vector3.FORWARD, n)
	new_nose = new_nose.normalized()
	s.global_basis = Basis.looking_at(new_nose, n)

	var along := v_t.dot(new_nose)
	s.velocity = new_nose * signf(along) * v_t.length()
	s.grounded = true
	# Land a 180 and you're riding fakie; landing almost still keeps the end
	# that led in the air.
	s.set_lead(along >= 0.0 if absf(along) > 1.0 else lead_before > 0.0)
	s.surface_kind = c.kind if c.hit else Surface.Kind.FLAT
	s.air_time = 0.0
	s.jumps_used = 0
	s.jump_hold_left = 0.0
	s.ang_vel = Vector3.ZERO
	s.landings += 1
	s.last_landing_clean = clean
	s.whack_left = 0.0
	if c.hit and absf(c.distance) > 0.001:
		s.move_and_collide(-n * c.distance)
	TrickSystem.on_land(s, s.input, t, clean)


# --- Knocked down ----------------------------------------------------------

## Off the board after a knockdown (DESIGN §7): no control; slides to a stop
## in whatever direction the hit sent it, or falls if in the air.
static func knocked_step(s: Skater, t: SkaterTuning, dt: float) -> void:
	if s.is_grinding():
		leave_rail(s, t, false, true)
	if not s.grounded:
		s.velocity.y -= t.gravity * dt
		s.velocity = s.velocity.limit_length(t.max_speed)
		_move_air(s, t, dt)
		return
	var n := s.up()
	var v := _tangent(s.velocity, n)
	v += _tangent(Vector3.DOWN * t.slope_gravity, n) * dt
	v = v.move_toward(Vector3.ZERO, t.knockdown_decel * dt)
	var result := KinematicMover.slide(s, v, dt)
	s.velocity = result.velocity
	var c := probe(s, s.velocity)
	if not c.hit:
		_leave_ground(s, t, false)
		return
	_align_up(s, c.normal)
	if absf(c.distance) > 0.001:
		s.move_and_collide(-c.normal * c.distance)
	# Get back up facing the way you're sliding.
	var vt := _tangent(s.velocity, c.normal)
	if vt.length() > 0.5:
		var nose := _tangent(s.nose(), c.normal)
		s.global_basis = Basis.looking_at(vt if vt.dot(nose) >= 0.0 else -vt, c.normal)


# --- Grinding -------------------------------------------------------------

## Locks onto the nearest rail in reach if grind is held. Returns true if it
## did; the caller then runs this tick as a grind.
static func _try_lock_rail(s: Skater, inp: PlayerInput, t: SkaterTuning) -> bool:
	if not inp.is_held(PlayerInput.GRIND) or s.grind_cooldown > 0.0 or not TrickSystem.can_start_grind(s):
		return false
	var rails := GrindRail.all(s)
	var pos := s.global_position
	var best := -1
	var best_d := t.grind_snap_radius
	var best_u := 0.0
	for i in rails.size():
		var rail := rails[i] as GrindRail
		var u := rail.closest_offset(pos)
		var p := rail.point_at(u)
		var d := pos.distance_to(p)
		if d >= best_d or pos.y < p.y - t.grind_snap_below:
			continue
		if absf(s.velocity.dot(rail.tangent_at(u))) < t.grind_min_speed:
			continue
		best = i
		best_d = d
		best_u = u
	if best < 0:
		return false
	var rail := rails[best] as GrindRail
	var along := s.velocity.dot(rail.tangent_at(best_u))
	s.grind_rail = best
	s.grind_s = best_u
	s.grind_dir = 1.0 if along >= 0.0 else -1.0
	s.velocity = rail.tangent_at(best_u) * along
	s.grounded = false
	s.ang_vel = Vector3.ZERO
	s.jumps_used = 0
	s.jump_hold_left = 0.0
	TrickSystem.on_grind_start(s, inp, t)
	return true


static func _grind(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	var rails := GrindRail.all(s)
	if s.grind_rail >= rails.size():
		leave_rail(s, t, false, false)
		return
	var rail := rails[s.grind_rail] as GrindRail
	var dir := rail.tangent_at(s.grind_s) * s.grind_dir
	var speed := s.velocity.length()
	speed -= dir.y * t.slope_gravity * dt
	if s.is_boosting():
		speed = minf(speed + t.boost_accel * dt, maxf(speed, t.max_ground_speed))
		s.boost = maxf(s.boost - t.boost_drain * dt, 0.0)
	else:
		speed = move_toward(speed, 0.0, t.grind_decel * dt)
	s.velocity = dir * speed

	if s.just_pressed(PlayerInput.JUMP):
		leave_rail(s, t, true, false)
		_move_air(s, t, dt)
		return
	var u := s.grind_s + s.grind_dir * speed * dt
	if rail.is_past_end(u) or speed < t.grind_min_speed * 0.5:
		# Off the end (or too slow to stay on): carry on through the air.
		s.global_position = rail.point_at(u)
		leave_rail(s, t, false, false)
		return
	s.grind_s = rail.wrap_offset(u)
	s.global_position = rail.point_at(s.grind_s)
	dir = rail.tangent_at(s.grind_s) * s.grind_dir
	s.velocity = dir * speed
	var up := (Vector3.UP - dir * dir.y).normalized()
	s.global_basis = Basis.looking_at(dir, up)


## Takes the skater off its rail into the air, by jumping or not. Leaving a
## rail counts as a ramp launch (DESIGN §5). [param bailed] means the
## balance went: the combo is lost.
static func leave_rail(s: Skater, t: SkaterTuning, jumped: bool, bailed: bool) -> void:
	var rails := GrindRail.all(s)
	var side := Vector3.ZERO
	if s.grind_rail < rails.size():
		side = (rails[s.grind_rail] as GrindRail).exit_side_at(s.grind_s)
	s.grind_rail = -1
	s.grind_cooldown = t.grind_cooldown
	s.grounded = false
	s.launch_kind = Surface.Kind.RAMP
	s.air_time = 0.0
	s.ang_vel = Vector3.ZERO
	s.jumps_used = 1
	s.jump_hold_left = 0.0
	if side != Vector3.ZERO:
		# Clear of the fence behind the coping.
		s.global_position += side * 0.3
	if jumped:
		s.velocity += Vector3.UP * t.jump_speed + side * t.grind_exit_push
		s.jump_hold_left = t.jump_hold_time
	elif bailed:
		s.velocity += side * 3.0
	TrickSystem.on_rail_exit(s, t, bailed)
	s.set_lead(s.velocity.dot(s.nose()) >= 0.0)
	s.pitch_lead = s.lead_sign()


## Horizontal facing: the leading end (the nose, or the tail when riding
## fakie), or travel if the board points up or down, or where the deck faces
## as a last resort.
static func heading(s: Skater) -> Vector3:
	var f := s.lead()
	f.y = 0.0
	if f.length() < 0.3:
		f = s.velocity
		f.y = 0.0
	if f.length() < 0.01:
		f = -s.global_basis.y
		f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


# --- Surface queries ------------------------------------------------------

## Finds the rideable surface under the board, using its current up.
## [param travel] is the velocity, used to measure curvature ahead.
static func probe(s: Skater, travel: Vector3) -> Contact:
	var c := probe_along(s, s.global_position, s.up())
	if not c.hit:
		return c
	var space := s.get_world_3d().direct_space_state
	var up := s.up()
	var travel_sign := -1.0 if travel.dot(s.nose()) < 0.0 else 1.0
	var front := Vector3.ZERO
	var back := Vector3.ZERO
	var n_front := 0
	var n_back := 0
	for off in WHEEL_OFFSETS:
		var wp := s.global_transform * off
		var r := _ray(space, s, wp + up * PROBE_LIFT, wp - up * SNAP_DISTANCE)
		if r.is_empty() or not Surface.is_rideable(Surface.kind_of(r.collider)):
			continue
		var wn := Surface.normal_at(r)
		if wn.dot(c.normal) < cos(MAX_NORMAL_STEP):
			continue
		if (off.z < 0.0) == (travel_sign > 0.0):
			front += wn
			n_front += 1
		else:
			back += wn
			n_back += 1
	# Orientation follows the center and leading wheels, so the board meets
	# a transition a little early and leaves a lip at the lip's full angle.
	c.normal = (c.normal + front).normalized()
	if n_front > 0 and n_back > 0:
		var dir := _tangent(travel, c.normal)
		if dir.length_squared() > 1e-6:
			c.curvature = (front / n_front - back / n_back).dot(dir.normalized()) / WHEELBASE
	return c


## Casts one ray from [param origin] along -[param up] and reports the
## rideable surface it finds, if any.
static func probe_along(s: Skater, origin: Vector3, up: Vector3) -> Contact:
	var c := Contact.new()
	var space := s.get_world_3d().direct_space_state
	var r := _ray(space, s, origin + up * PROBE_LIFT, origin - up * SNAP_DISTANCE)
	if r.is_empty():
		return c
	c.kind = Surface.kind_of(r.collider)
	var n := Surface.normal_at(r)
	if not Surface.is_rideable(c.kind) or n.dot(up) < cos(MAX_NORMAL_STEP):
		return c
	c.hit = true
	c.point = r.position
	c.normal = n
	# Height above the actual (flat) triangle, so snapping lands on it.
	c.distance = (origin - c.point).dot(r.normal)
	return c


## Normal of the rideable surface the skater will hit within [param horizon]
## seconds along its ballistic path, or ZERO.
static func predict_landing_normal(s: Skater, horizon: float, gravity: float) -> Vector3:
	var space := s.get_world_3d().direct_space_state
	var steps := 6
	var prev := s.global_position
	for i in range(1, steps + 1):
		var tt := horizon * i / steps
		var p := s.global_position + s.velocity * tt + Vector3.DOWN * 0.5 * gravity * tt * tt
		var r := _ray(space, s, prev, p)
		if not r.is_empty():
			return Surface.normal_at(r) if Surface.is_rideable(Surface.kind_of(r.collider)) else Vector3.ZERO
		prev = p
	return Vector3.ZERO


static func _ray(space: PhysicsDirectSpaceState3D, s: Skater, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Surface.LAYER_WORLD | Surface.LAYER_SKATER_ONLY, [s.get_rid()])
	return space.intersect_ray(q)


# --- Math helpers ---------------------------------------------------------

static func _tangent(v: Vector3, n: Vector3) -> Vector3:
	return v - n * v.dot(n)


## Turns the board so its up matches [param n] with the smallest rotation,
## keeping the heading as close as possible.
static func _align_up(s: Skater, n: Vector3) -> void:
	var up := s.up()
	if up.is_equal_approx(n):
		return
	var q := Quaternion(up, n)
	s.global_basis = (Basis(q) * s.global_basis).orthonormalized()


## Like [method _align_up] but turns at most [param max_angle].
static func _rotate_up_toward(s: Skater, n: Vector3, max_angle: float) -> void:
	var up := s.up()
	var angle := up.angle_to(n)
	if angle < 1e-4:
		return
	var axis := up.cross(n)
	if axis.length_squared() < 1e-8:
		axis = s.global_basis.x
	s.global_basis = (Basis(axis.normalized(), minf(angle, max_angle)) * s.global_basis).orthonormalized()
