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
	":last_goal_assist",
	":ticks",
	":stats",
	":prev_toucher",
	":prev_touch_tick",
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
## Freeskate: no kickoff and no clock; after a goal only the ball resets.
## Set before [method restart]; the same on every peer.
@export var free_play: bool = false
## Freeskate option: everyone's boost is topped up to 100 every tick.
@export var unlimited_boost: bool = false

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
## Index of the teammate who set up the last goal, or -1.
var last_goal_assist: int = -1
var ticks: int = 0
## Per-skater stats, MatchStats.COUNT per skater (see MatchStats). Replaced,
## never changed in place: netfox's history keeps references.
var stats: PackedFloat32Array = PackedFloat32Array()
## The skater who touched the ball before the last toucher (for assists),
## and the tick of that touch.
var prev_toucher: int = -1
var prev_touch_tick: int = 0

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
	last_goal_assist = -1
	prev_toucher = -1
	prev_touch_tick = 0
	var fresh := MatchStats.make(skaters.size())
	for i in skaters.size():
		fresh[i * MatchStats.COUNT + MatchStats.BANKS_SEEN] = skaters[i].banks
	stats = fresh
	_begin_kickoff()
	if free_play:
		_start_playing()


func simulate(dt: float) -> void:
	if _restart_requested:
		_restart_requested = false
		restart()
	ticks += 1
	match phase:
		Phase.KICKOFF:
			phase_left -= dt
			if phase_left <= 0.0:
				_start_playing()
		Phase.PLAYING:
			if overtime:
				clock += dt
			elif not free_play:
				clock = maxf(clock - dt, 0.0)
		Phase.GOAL:
			phase_left -= dt
			if phase_left <= 0.0:
				if free_play:
					if ball:
						ball.reset_to(Vector3(0, ball.radius(), 0))
					phase = Phase.PLAYING
					phase_left = 0.0
				elif overtime:
					phase = Phase.ENDED
				else:
					_begin_kickoff()

	var before := _ball_snapshot()
	Contacts.resolve(skaters, ball, ticks)
	_count_touch(before)
	_count_combos()
	if unlimited_boost:
		for s in skaters:
			s.boost = maxf(s.boost, 100.0)

	if phase == Phase.PLAYING:
		var crossed := arena.goal_crossed(ball.global_position, ball.radius()) if arena and ball else 0
		if crossed != 0:
			_score(0 if crossed > 0 else 1)
		elif not overtime and clock <= 0.0 and not free_play:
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
	last_goal_assist = -1
	var st := stats.duplicate()
	if last_goal_scorer >= 0 and last_goal_scorer < skaters.size() and skaters[last_goal_scorer].team == team:
		_add_stat(st, last_goal_scorer, MatchStats.GOALS)
		var p := prev_toucher
		if p >= 0 and p != last_goal_scorer and p < skaters.size() and skaters[p].team == team \
				and ticks - prev_touch_tick <= int(MatchStats.ASSIST_WINDOW * 60.0):
			last_goal_assist = p
			_add_stat(st, p, MatchStats.ASSISTS)
	stats = st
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


func _start_playing() -> void:
	phase = Phase.PLAYING
	phase_left = 0.0
	for s in skaters:
		s.frozen = false
	if ball:
		ball.frozen = false


# --- Stats (MatchStats) ------------------------------------------------------

## The ball before this tick's contacts: [toucher, touch tick, position,
## velocity], or an empty array without a ball.
func _ball_snapshot() -> Array:
	if ball == null:
		return []
	return [ball.last_toucher, ball.last_touch_tick, ball.global_position, ball.velocity]


## A touch this tick: remember who touched it before (assists), and count
## shots and saves from where the ball was headed before and after.
func _count_touch(before: Array) -> void:
	if before.is_empty() or ball.last_touch_tick == before[1] or ball.last_toucher < 0:
		return
	var i := ball.last_toucher
	if before[0] >= 0 and before[0] != i:
		prev_toucher = before[0]
		prev_touch_tick = before[1]
	if i >= skaters.size() or phase != Phase.PLAYING:
		return
	var g := ball.tuning.gravity
	var r := ball.radius()
	var was := MatchStats.on_target(before[2], before[3], r, g, arena)
	var now := MatchStats.on_target(ball.global_position, ball.velocity, r, g, arena)
	var threat := MatchStats.on_target(before[2], before[3], r, g, arena, MatchStats.SAVE_LOOKAHEAD, MatchStats.SAVE_RANGE)
	# Team A attacks +Z.
	var attack := 1 if skaters[i].team == 0 else -1
	var st := PackedFloat32Array()
	if now == attack and was != attack:
		st = stats.duplicate()
		_add_stat(st, i, MatchStats.SHOTS)
	elif threat == -attack and now != -attack:
		st = stats.duplicate()
		_add_stat(st, i, MatchStats.SAVES)
	if not st.is_empty():
		stats = st


static func _add_stat(st: PackedFloat32Array, skater: int, stat: int) -> void:
	var i := skater * MatchStats.COUNT + stat
	if i >= 0 and i < st.size():
		st[i] += 1.0


## Combos landed since last tick: count them, the boost they paid and the
## best score.
func _count_combos() -> void:
	var st := PackedFloat32Array()
	for i in mini(skaters.size(), stats.size() / MatchStats.COUNT):
		var s := skaters[i]
		var row := i * MatchStats.COUNT
		if s.banks == int(stats[row + MatchStats.BANKS_SEEN]):
			continue
		if st.is_empty():
			st = stats.duplicate()
		st[row + MatchStats.BANKS_SEEN] = s.banks
		st[row + MatchStats.COMBOS] += 1
		st[row + MatchStats.BOOST_EARNED] += s.last_bank_boost
		st[row + MatchStats.BEST_COMBO] = maxf(st[row + MatchStats.BEST_COMBO], s.last_bank_score)
	if not st.is_empty():
		stats = st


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
