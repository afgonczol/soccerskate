class_name BallChaser
extends Node
## The dumb test bot (docs/DESIGN.md §14, Phase 3): rides at the ball from
## the side away from the goal it's attacking (looping around it when it's
## on the wrong side), boosts on long straights, jumps for high balls and
## kicks when the ball is in front and the goal beyond it. Writes the
## skater's PlayerInput like any other input source, before each tick loop.

@export var skater: Skater
@export var ball: Ball
@export var arena: ArenaBuilder


func _ready() -> void:
	if skater:
		skater.input.source = PlayerInput.Source.EXTERNAL
	NetworkTime.before_tick_loop.connect(_think)


func _think() -> void:
	if skater == null or ball == null:
		return
	var goal_z := arena.field_length * 0.5 if arena else 102.5
	var i := decide(skater, ball, goal_z)
	skater.input.set_values(i[0], i[1], i[2], i[3])


## Input for [param s] chasing [param ball], attacking the goal at
## z = ±[param goal_z] (team A attacks +Z). Returns [steer, push, brake,
## buttons]. A pure function of state, so it's deterministic.
static func decide(s: Skater, ball: Ball, goal_z: float) -> Array:
	var attack := Vector3(0, 0, goal_z if s.team == 0 else -goal_z)
	var bp := ball.global_position
	var to_goal := attack - bp
	to_goal.y = 0.0
	to_goal = to_goal.normalized() if to_goal.length() > 0.1 else Vector3.FORWARD
	# Come at the ball from behind it, relative to the goal. From the wrong
	# side, aim wide of it first instead of driving through it.
	var pos := s.global_position
	var target := bp - to_goal * (ball.radius() + 3.0)
	var from_ball := pos - bp
	from_ball.y = 0.0
	if from_ball.dot(to_goal) > -2.0:
		var side := to_goal.cross(Vector3.UP)
		if from_ball.dot(side) < 0.0:
			side = -side
		target = bp + side * (ball.radius() + 8.0) - to_goal * 6.0
	var to := target - pos
	to.y = 0.0
	var dist := to.length()
	if dist < 6.0:
		to = bp - pos
		to.y = 0.0
	var nose := s.nose()
	nose.y = 0.0
	var angle := 0.0
	if nose.length() > 0.1 and to.length() > 0.1:
		nose = nose.normalized()
		var dir := to.normalized()
		angle = atan2(nose.cross(dir).y, nose.dot(dir))
	var steer := Vector2(clampf(-angle * 2.0, -1.0, 1.0), 0.0)
	var brake := 1.0 if absf(angle) > 1.8 and s.velocity.length() > 12.0 else 0.0
	var buttons := 0
	if absf(angle) < 0.25 and dist > 30.0 and s.boost > 10.0:
		buttons |= PlayerInput.BOOST
	var to_ball := bp - pos
	var flat := Vector2(to_ball.x, to_ball.z).length()
	if s.grounded and bp.y > 7.0 and flat < 14.0 and absf(angle) < 0.6:
		buttons |= PlayerInput.JUMP
	var gap := to_ball.length() - ball.radius()
	if gap < 4.0 and absf(angle) < 0.9 and SkaterMotor.heading(s).dot(to_goal) > 0.5 \
			and s.prev_buttons & PlayerInput.KICK == 0:
		buttons |= PlayerInput.KICK
	return [steer, 1.0, brake, buttons]
