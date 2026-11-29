class_name SoccerMatch
extends Node
## Match rules (docs/DESIGN.md §9): kickoff countdown, the clock, goals,
## celebration, golden-goal overtime and the final whistle. Also resolves
## contacts between skaters and the ball each tick (Contacts).
##
## Must come after every skater and the ball in the scene tree: netfox runs
## [method _rollback_tick] in tree order, and this reads where they moved
## to. All state is in [constant STATE_PROPERTIES], so it rewinds too.

signal ticked(tick: int, is_fresh: bool)

enum Phase {
	## Everyone held at their spots; the ball sits at center.
	KICKOFF,
	PLAYING,
	## A goal went in: the ball is gone, everyone can still ride.
	GOAL,
	## Final whistle. Riding on, no more scoring.
	ENDED,
}

const STATE_PROPERTIES: Array[String] = [
	":phase",
	":phase_left",
	":clock",
	":overtime",
	":score",
	":goals",
	":last_goal_team",
	":last_goal_style",
	":last_goal_scorer",
	":ticks",
]

## Length of regulation time (s).
@export_range(10.0, 1200.0, 10.0) var match_length: float = 300.0
## Kickoff countdown (s).
@export_range(0.0, 10.0, 0.5) var kickoff_time: float = 3.0
## Celebration after a goal before the next kickoff (s).
@export_range(0.0, 10.0, 0.5) var celebration_time: float = 3.0
## Distance of the kickoff spots from midfield (m).
@export_range(5.0, 100.0, 0.5) var kickoff_distance: float = 58.0
## Spacing between teammates' kickoff spots (m).
@export_range(2.0, 60.0, 0.5) var kickoff_spacing: float = 20.0
## A goal is a style goal if its scorer's Ball Touch was this recent (s).
@export_range(0.0, 10.0, 0.5) var style_window: float = 3.0

@export var arena: ArenaBuilder
@export var ball: Ball
## Every skater in the match, in a fixed order (ball touches refer to them
## by index).
@export var skaters: Array[Skater] = []

# --- Simulation state ---------------------------------------------------
var phase: int = Phase.KICKOFF
## Seconds left in the kickoff countdown or celebration.
var phase_left: float = 0.0
## Regulation: seconds left. Overtime: seconds played in overtime.
var clock: float = 0.0
var overtime: bool = false
## Goals for team A and team B.
var score: Vector2i = Vector2i.ZERO
## Goals so far; presentation watches it.
var goals: int = 0
var last_goal_team: int = -1
var last_goal_style: bool = false
## Index in [member skaters] of who scored last, or -1.
var last_goal_scorer: int = -1
var ticks: int = 0

var _restart_requested := false

@onready var _rollback: RollbackSynchronizer = get_node_or_null(^"RollbackSynchronizer")


func _ready() -> void:
	if _rollback:
		_rollback.state_properties = STATE_PROPERTIES.duplicate()
		_rollback.set_schema(NetSchema.for_state(self, STATE_PROPERTIES))


func _rollback_tick(delta: float, tick: int, is_fresh: bool) -> void:
	simulate(delta)
	ticked.emit(tick, is_fresh)


## Starts a fresh match: 0-0, full clock, kickoff. Applies on the next tick.
func request_restart() -> void:
	_restart_requested = true


## Resets to a fresh match right now (from inside the tick, or setup).
func restart() -> void:
	score = Vector2i.ZERO
	goals = 0
	clock = match_length
	overtime = false
	last_goal_team = -1
	last_goal_style = false
	last_goal_scorer = -1
	_begin_kickoff()


func simulate(dt: float) -> void:
	if _restart_requested:
		_restart_requested = false
		restart()
	ticks += 1
	match phase:
		Phase.KICKOFF:
			phase_left -= dt
			if phase_left <= 0.0:
				phase = Phase.PLAYING
				phase_left = 0.0
				for s in skaters:
					s.frozen = false
				if ball:
					ball.frozen = false
		Phase.PLAYING:
			if overtime:
				clock += dt
			else:
				clock = maxf(clock - dt, 0.0)
		Phase.GOAL:
			phase_left -= dt
			if phase_left <= 0.0:
				if overtime:
					phase = Phase.ENDED
				else:
					_begin_kickoff()

	Contacts.resolve(skaters, ball, ticks)

	if phase == Phase.PLAYING:
		var crossed := arena.goal_crossed(ball.global_position, ball.radius()) if arena and ball else 0
		if crossed != 0:
			_score(0 if crossed > 0 else 1)
		elif not overtime and clock <= 0.0:
			if score.x == score.y:
				overtime = true
			else:
				phase = Phase.ENDED


func _score(team: int) -> void:
	if team == 0:
		score.x += 1
	else:
		score.y += 1
	goals += 1
	last_goal_team = team
	last_goal_scorer = ball.last_toucher
	last_goal_style = false
	if ball.last_toucher >= 0 and ball.last_toucher < skaters.size():
		var s := skaters[ball.last_toucher]
		var recent := (ticks - ball.last_touch_tick) <= int(style_window * 60.0)
		if s.team == team and ball.last_touch_style and recent:
			last_goal_style = true
			s.boost = ComboRules.add_boost(s.boost, s.tuning.style_goal_boost)
	ball.frozen = true
	ball.exploded = true
	phase = Phase.GOAL
	phase_left = celebration_time


func _begin_kickoff() -> void:
	phase = Phase.KICKOFF
	phase_left = kickoff_time
	var counts := [0, 0]
	var sizes := [0, 0]
	for s in skaters:
		sizes[clampi(s.team, 0, 1)] += 1
	for s in skaters:
		var team := clampi(s.team, 0, 1)
		s.reset_to(kickoff_transform(team, counts[team], sizes[team]))
		s.frozen = true
		counts[team] += 1
	if ball:
		ball.reset_to(Vector3(0, ball.radius(), 0))
		ball.frozen = true


## Kickoff spot for the [param index]th of [param team_size] players on
## [param team], facing midfield. Mirror-symmetric between the teams.
func kickoff_transform(team: int, index: int, team_size: int) -> Transform3D:
	var side := -1.0 if team == 0 else 1.0
	var x := (index - (team_size - 1) * 0.5) * kickoff_spacing
	var facing := Basis(Vector3.UP, 0.0 if team == 1 else PI)
	return Transform3D(facing, Vector3(x * -side, 0.05, kickoff_distance * side))


## Seconds shown on the clock (counting up in overtime).
func clock_text() -> String:
	var secs := int(ceil(clock)) if not overtime else int(floor(clock))
	return "%s%d:%02d" % ["+" if overtime else "", floori(secs / 60.0), secs % 60]
