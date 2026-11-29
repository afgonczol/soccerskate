class_name Contacts
extends RefCounted
## Skater-ball hits, board whacks and kicks, and skater-skater bumps and
## knockdowns (docs/DESIGN.md §6–7). Stateless; SoccerMatch calls [method resolve] once
## per tick after the skaters and the ball have moved.
##
## A skater's body is a capsule along its board's up, from just above the
## deck to head height. Knocked-down skaters don't touch the ball (the
## tumble is visual only).

const BODY_LOW := 0.35
const BODY_HIGH := 1.45


static func resolve(skaters: Array[Skater], ball: Ball, match_tick: int) -> void:
	for i in skaters.size():
		for j in range(i + 1, skaters.size()):
			_bump(skaters[i], skaters[j])
	if ball == null or ball.frozen:
		for s in skaters:
			s.touching_ball = false
		return
	for i in skaters.size():
		var s := skaters[i]
		if s.frozen or s.is_knocked_down():
			s.touching_ball = false
			continue
		var was_touching := s.touching_ball
		var touching := false
		if s.is_whacking() and not s.whack_hit and _whack(s, ball):
			touching = true
			_touched(ball, i, match_tick, true)
			if s.is_tricking():
				TrickSystem.on_ball_touch(s, s.tuning)
		elif s.kick_window > 0.0 and _can_kick(s, ball):
			_kick(s, ball)
			_touched(ball, i, match_tick, s.is_tricking())
		elif _body_contact(s, ball):
			touching = true
			if _impact(s, ball, s.velocity, _body_normal(s, ball), not was_touching):
				_touched(ball, i, match_tick, false)
		s.touching_ball = touching


# --- Ball -----------------------------------------------------------------

## Rocket League's car-ball hit, with the skater as the car:
## - along the contact normal the two trade speed by mass (the skater is
##   [member BallTuning.skater_mass] times the ball), so the ball takes on
##   nearly the skater's speed;
## - on first contact only, an extra punch of relative speed × a factor that
##   falls off for fast hits, aimed from the skater's center to the ball's,
##   flattened vertically and partly along the nose.
## [param point_vel] is the velocity of whatever hit the ball (the body, or
## the swinging board). Returns true if the ball was hit.
static func _impact(s: Skater, ball: Ball, point_vel: Vector3, n: Vector3, fresh: bool) -> bool:
	var bt := ball.tuning
	var rel := ball.velocity - point_vel
	var vn := rel.dot(n)
	var hit := false
	if vn < 0.0:
		var j := -(1.0 + bt.hit_bounce) * vn
		var ball_share := bt.skater_mass / (bt.skater_mass + 1.0)
		ball.velocity += n * j * ball_share
		s.velocity -= n * j * (1.0 - ball_share)
		hit = true
	if fresh:
		var rel_speed := minf(rel.length(), bt.punch_fast_speed)
		var dir := ball.global_position - s.body_center()
		dir.y *= bt.punch_up_scale
		dir = dir.normalized()
		var fwd := s.nose()
		dir = (dir - fwd * dir.dot(fwd) * (1.0 - bt.punch_forward_scale)).normalized()
		ball.velocity += dir * rel_speed * _punch_factor(rel_speed, bt)
		hit = hit or rel_speed > 0.1
	ball.velocity = ball.velocity.limit_length(bt.max_speed)
	return hit


static func _punch_factor(speed: float, bt: BallTuning) -> float:
	# Rocket League's 5 m/s, × 2 (BallTuning).
	const SLOW := 10.0
	if speed <= SLOW:
		return bt.punch_slow
	if speed <= bt.punch_medium_speed:
		return lerpf(bt.punch_slow, bt.punch_medium, (speed - SLOW) / maxf(bt.punch_medium_speed - SLOW, 0.01))
	return lerpf(bt.punch_medium, bt.punch_fast,
			clampf((speed - bt.punch_medium_speed) / maxf(bt.punch_fast_speed - bt.punch_medium_speed, 0.01), 0.0, 1.0))


## Overlapping the skater's body capsule: pushes the ball clear.
static func _body_contact(s: Skater, ball: Ball) -> bool:
	var c := ball.global_position
	var q := _closest_on_body(s, c)
	var d := c.distance_to(q)
	var min_d := ball.tuning.radius + s.tuning.body_radius
	if d >= min_d or d < 1e-5:
		return false
	ball.nudge((c - q) / d * (min_d - d))
	return true


static func _body_normal(s: Skater, ball: Ball) -> Vector3:
	return (ball.global_position - _closest_on_body(s, ball.global_position)).normalized()


## The board whack: the swinging board's sweet spot sits out in the swing
## direction, and hits as if the skater were moving
## [member SkaterTuning.whack_swing_speed] faster that way. One hit per
## swing.
static func _whack(s: Skater, ball: Ball) -> bool:
	var t := s.tuning
	var spot := s.global_position + Vector3.UP * 0.8 + s.whack_dir * t.whack_reach
	var to := ball.global_position - spot
	if to.length() >= ball.tuning.radius + t.whack_radius:
		return false
	var n := to.normalized() if to.length() > 1e-4 else s.whack_dir
	s.whack_hit = true
	_impact(s, ball, s.velocity + s.whack_dir * t.whack_swing_speed, n, true)
	return true


## Ball within reach in front of the skater (generous: the kick is the
## precise tool, body hits are the blunt one).
static func _can_kick(s: Skater, ball: Ball) -> bool:
	var to := ball.global_position - s.body_center()
	var gap := to.length() - ball.tuning.radius - s.tuning.body_radius
	if gap > ball.tuning.kick_reach:
		return false
	var fwd := SkaterMotor.heading(s)
	var flat := Vector3(to.x, 0.0, to.z)
	return flat.length() < 0.5 or flat.normalized().dot(fwd) > -0.2


## Aim follows the stick (left/right turns it, and in the air up/down
## changes the lift), or the heading with the stick neutral. Power grows with
## the skater's speed.
static func _kick(s: Skater, ball: Ball) -> void:
	var bt := ball.tuning
	var stick := s.input.steer
	var dir := Basis(Vector3.UP, -stick.x * deg_to_rad(bt.kick_aim_angle)) * SkaterMotor.heading(s)
	var lift := bt.kick_lift
	# On the ground, stick up is also push on a keyboard: only aim lift in
	# the air.
	if not s.grounded:
		lift += stick.y * bt.kick_aim_lift
	lift = deg_to_rad(lift)
	dir = (dir * cos(lift) + Vector3.UP * sin(lift)).normalized()
	var power := bt.kick_power + bt.kick_power_per_speed * s.velocity.length()
	ball.velocity = (dir * power).limit_length(bt.max_speed)
	s.kick_window = 0.0
	if s.is_tricking():
		TrickSystem.on_ball_touch(s, s.tuning)


static func _touched(ball: Ball, index: int, match_tick: int, style: bool) -> void:
	ball.last_toucher = index
	ball.last_touch_tick = match_tick
	ball.last_touch_style = style


static func _closest_on_body(s: Skater, p: Vector3) -> Vector3:
	var a := s.global_position + s.up() * BODY_LOW
	var b := s.global_position + s.up() * BODY_HIGH
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


# --- Skaters --------------------------------------------------------------

## Pushes overlapping skaters apart and trades speed along the line between
## them. A hard enough hit knocks the slower skater down.
static func _bump(a: Skater, b: Skater) -> void:
	if a.frozen or b.frozen:
		return
	var pa := a.body_center()
	var pb := b.body_center()
	var d := pa.distance_to(pb)
	var min_d := a.tuning.body_radius + b.tuning.body_radius
	if d >= min_d or d < 1e-5:
		return
	var n := (pb - pa) / d
	a.move_and_collide(-n * (min_d - d) * 0.5)
	b.move_and_collide(n * (min_d - d) * 0.5)
	var approach_a := a.velocity.dot(n)
	var approach_b := -b.velocity.dot(n)
	var closing := approach_a + approach_b
	if closing <= 0.0:
		return
	var e := (a.tuning.bump_bounce + b.tuning.bump_bounce) * 0.5
	var j := closing * (1.0 + e) * 0.5
	a.velocity -= n * j
	b.velocity += n * j
	if closing >= minf(a.tuning.knockdown_speed, b.tuning.knockdown_speed):
		# Whoever was moving into the hit less is the one who goes down.
		if approach_a >= approach_b:
			_knock_down(b, n, closing)
		else:
			_knock_down(a, -n, closing)


static func _knock_down(s: Skater, dir: Vector3, closing: float) -> void:
	if s.immune_left > 0.0 or s.is_knocked_down():
		return
	TrickSystem.bail(s)
	if s.is_grinding():
		SkaterMotor.leave_rail(s, s.tuning, false, false)
	s.knocked_left = s.tuning.knockdown_time
	s.knockdowns += 1
	s.velocity += dir * closing * 0.15
