class_name BallChaser
extends Node
## The test bot (docs/DESIGN.md §14, Phase 3): rides at the ball from the
## side away from the goal it's attacking (looping around it when it's on
## the wrong side), boosts on long straights, jumps for high balls and
## kicks when the ball is in front and the goal beyond it. Writes the
## skater's PlayerInput like any other input source, before each tick loop.
##
## With teammates (2v2, 3v3) only one bot goes for the ball: whoever is
## closest to it, with some stickiness so they don't keep swapping. The
## others hold positions between the ball and their own goal: the next one
## in support, the last one back as the goalie. A human teammate counts too:
## if you're closest, the bots let you have it.

@export var skater: Skater
@export var ball: Ball
@export var arena: ArenaBuilder
## Every skater in the match; teammates are picked from it. Empty means
## always go for the ball.
var skaters: Array[Skater] = []

## A bot already going for the ball keeps it unless a teammate is this much
## closer (as a fraction of its own distance).
const KEEP_BALL := 0.7

var _attacking := true


func _ready() -> void:
	if skater:
		skater.input.source = PlayerInput.Source.EXTERNAL
	NetworkTime.before_tick_loop.connect(_think)


func _think() -> void:
	if skater == null or ball == null or not is_instance_valid(ball):
		return
	var goal_z := arena.field_length * 0.5 if arena else 102.5
	var rank := _rank()
	_attacking = rank == 0
	var i := decide(skater, ball, goal_z) if rank == 0 else hold_position(skater, ball, goal_z, rank)
	skater.input.set_values(i[0], i[1], i[2], i[3])


## 0 if this bot should go for the ball, else 1 (support) or 2+ (goalie):
## its place among its team by distance to the ball.
func _rank() -> int:
	var mine := _ball_distance(skater) * (KEEP_BALL if _attacking else 1.0)
	var rank := 0
	for s in skaters:
		if s == skater or not is_instance_valid(s) or s.team != skater.team or s.is_knocked_down():
			continue
		if _ball_distance(s) < mine:
			rank += 1
	return rank


func _ball_distance(s: Skater) -> float:
	var d := ball.global_position - s.global_position
	d.y = 0.0
	return d.length()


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
	var angle := _angle_to(s, to)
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


## Input for a bot that isn't on the ball: ride to a spot between the ball
## and its own goal and wait there facing the ball. [param rank] 1 sits
## about a third of the way back from the ball, 2 and up in front of the
## goal. Clears the ball if it comes close. A pure function of state.
static func hold_position(s: Skater, ball: Ball, goal_z: float, rank: int) -> Array:
	var own := Vector3(0, 0, -goal_z if s.team == 0 else goal_z)
	var bp := ball.global_position
	var back := 0.62 if rank == 1 else 0.9
	var spot := bp.lerp(own, back)
	spot.y = 0.0
	if rank >= 2:
		# Goalie: just out from the goal mouth, tracking the ball sideways.
		spot = Vector3(clampf(bp.x * 0.25, -12.0, 12.0), 0.0, own.z * 0.9)
	# A ball rolling right at us gets cleared like an attacker would.
	var to_ball := bp - s.global_position
	to_ball.y = 0.0
	if to_ball.length() < ball.radius() + 10.0:
		return decide(s, ball, goal_z)
	var to := spot - s.global_position
	to.y = 0.0
	var dist := to.length()
	var speed := s.velocity.length()
	if dist < 6.0:
		# There: turn to face the ball, rolling slowly.
		var face := _angle_to(s, to_ball)
		return [Vector2(clampf(-face * 2.0, -1.0, 1.0), 0.0), 0.3 if speed < 4.0 else 0.0, 0.6 if speed > 6.0 else 0.0, 0]
	var angle := _angle_to(s, to)
	var steer := Vector2(clampf(-angle * 2.0, -1.0, 1.0), 0.0)
	var brake := 1.0 if absf(angle) > 1.8 and speed > 12.0 else 0.0
	var buttons := 0
	# Hurry back to defend when far out of position.
	if absf(angle) < 0.2 and dist > 60.0 and s.boost > 30.0:
		buttons |= PlayerInput.BOOST
	# Ease off coming into the spot.
	var push := clampf(dist / 25.0, 0.2, 1.0)
	if dist < 20.0 and speed > 18.0:
		brake = maxf(brake, 0.5)
	return [steer, push, brake, buttons]


## Signed angle (rad) from the skater's leading end to [param dir], flat.
static func _angle_to(s: Skater, dir: Vector3) -> float:
	var nose := s.lead()
	nose.y = 0.0
	if nose.length() < 0.1 or dir.length() < 0.1:
		return 0.0
	nose = nose.normalized()
	var d := dir.normalized()
	return atan2(nose.cross(d).y, nose.dot(d))
