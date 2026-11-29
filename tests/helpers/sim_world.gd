class_name SimWorld
extends Node3D
## Test harness: the greybox arena plus skaters, stepped tick by tick without
## netfox's clock, so simulation tests are exact and fast.

const DT := 1.0 / 60.0
const SKATER_SCENE := preload("res://src/skater/skater.tscn")
const BALL_SCENE := preload("res://src/ball/ball.tscn")

var arena: ArenaBuilder
var skaters: Array[Skater] = []
var ball: Ball
var soccer: SoccerMatch


func _init() -> void:
	arena = ArenaBuilder.new()
	add_child(arena)


## Default spawn: near the +Z end facing -Z, so there's ~150 m of flat floor
## ahead.
const SPAWN := Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 60))

## Adds a skater at [param xform] with fresh default tuning (so tests never
## see edits made through the tuning panel).
func add_skater(xform: Transform3D = SPAWN) -> Skater:
	var s: Skater = SKATER_SCENE.instantiate()
	s.tuning = SkaterTuning.new()
	add_child(s)
	s.input.source = PlayerInput.Source.EXTERNAL
	s.reset_to(xform)
	skaters.append(s)
	return s


## Adds the ball at [param pos] (default: resting at midfield) with fresh
## default tuning.
func add_ball(pos: Variant = null) -> Ball:
	ball = BALL_SCENE.instantiate()
	ball.tuning = BallTuning.new()
	add_child(ball)
	ball.reset_to(pos if pos is Vector3 else Vector3(0, ball.radius(), 0))
	return ball


## Adds match rules over the current skaters and ball (add those first).
## Doesn't start it: call restart() for a kickoff.
func add_match() -> SoccerMatch:
	soccer = SoccerMatch.new()
	soccer.arena = arena
	soccer.ball = ball
	soccer.skaters = skaters.duplicate()
	add_child(soccer)
	return soccer


## Runs [param ticks] ticks: skaters, then the ball, then the match, the same
## order netfox uses (scene tree order).
func step(ticks: int = 1) -> void:
	for i in ticks:
		for s in skaters:
			s.simulate(DT)
		if ball:
			ball.simulate(DT)
		if soccer:
			soccer.simulate(DT)


## Steps until [param condition] returns true or [param max_ticks] pass.
## Returns the number of ticks run, or -1 on timeout.
func step_until(condition: Callable, max_ticks: int) -> int:
	for i in max_ticks:
		step()
		if condition.call():
			return i + 1
	return -1


## Lets [param s] settle onto the floor.
func settle(s: Skater) -> void:
	step_until(func() -> bool: return s.grounded, 120)


## Snapshot of a skater's simulation state, the same properties netfox
## records for rollback.
static func snapshot(s: Skater) -> Dictionary:
	var snap := {}
	for path in Skater.STATE_PROPERTIES:
		var prop := path.trim_prefix(":")
		snap[prop] = s.get(prop)
	return snap


static func restore(s: Object, snap: Dictionary) -> void:
	for prop: String in snap:
		s.set(prop, snap[prop])


## Snapshot of any node with a STATE_PROPERTIES list (ball, match).
static func snapshot_of(node: Object, props: Array[String]) -> Dictionary:
	var snap := {}
	for path in props:
		var prop := path.trim_prefix(":")
		snap[prop] = node.get(prop)
	return snap
