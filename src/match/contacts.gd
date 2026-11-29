class_name Contacts
extends RefCounted
## Skater-ball hits and kicks, and skater-skater bumps and knockdowns
## (docs/DESIGN.md §6–7). Stateless; SoccerMatch calls [method resolve] once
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
		return
	for i in skaters.size():
		var s := skaters[i]
		if s.frozen or s.is_knocked_down():
			continue
		if s.kick_window > 0.0 and _can_kick(s, ball):
			_kick(s, ball)
			_touched(ball, i, match_tick, s.is_tricking())
		elif _hit(s, ball):
			_touched(ball, i, match_tick, false)


# --- Ball -----------------------------------------------------------------

## Body hit: the ball bounces off the skater and gets an extra punch along
## the line from the skater's center to the ball's, scaled by closing speed.
static func _hit(s: Skater, ball: Ball) -> bool:
	var bt := ball.tuning
	var c := ball.global_position
	var q := _closest_on_body(s, c)
	var d := c.distance_to(q)
	var min_d := bt.radius + s.tuning.body_radius
	if d >= min_d or d < 1e-5:
		return false
	var n := (c - q) / d
	ball.nudge(n * (min_d - d))
	var vn := (ball.velocity - s.velocity).dot(n)
	if vn >= 0.0:
		return false
	var closing := -vn
	ball.velocity -= (1.0 + bt.hit_bounce) * vn * n
	var punch_dir := (ball.global_position - s.body_center()).normalized()
	ball.velocity += punch_dir * maxf(bt.hit_punch_min, closing * bt.hit_punch)
	ball.velocity = ball.velocity.limit_length(bt.max_speed)
	s.velocity -= n * closing * bt.hit_skater_slowdown
	return true


## Ball within reach in front of the skater (generous: the kick is the
## precise tool, body hits are the blunt one).
static func _can_kick(s: Skater, ball: Ball) -> bool:
	var to := ball.global_position - s.body_center()
	var gap := to.length() - ball.tuning.radius - s.tuning.body_radius
	if gap > ball.tuning.kick_reach:
		return false
	var fwd := _heading(s)
	var flat := Vector3(to.x, 0.0, to.z)
	return flat.length() < 0.5 or flat.normalized().dot(fwd) > -0.2


## Aim follows the stick (left/right turns it, and in the air up/down
## changes the lift), or the heading with the stick neutral. Power grows with
## the skater's speed.
static func _kick(s: Skater, ball: Ball) -> void:
	var bt := ball.tuning
	var stick := s.input.steer
	var dir := Basis(Vector3.UP, -stick.x * deg_to_rad(bt.kick_aim_angle)) * _heading(s)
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


## Horizontal facing: the nose, or travel if the nose points up or down.
static func _heading(s: Skater) -> Vector3:
	var f := s.nose()
	f.y = 0.0
	if f.length() < 0.3:
		f = s.velocity
		f.y = 0.0
	if f.length() < 0.01:
		f = -s.global_basis.y
		f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD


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
