extends GutTest
## Goals only show once they can't be undone (DESIGN §13, MatchEvents).

var world: SimWorld
var events: MatchEvents
var tick := 0
## Latest input tick the fake remote player has "sent".
var remote_input_tick := 0


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	world.add_skater()
	world.add_ball(Vector3(0, 1, 0))
	world.add_match()
	world.soccer.restart()
	world.soccer.phase = SoccerMatch.Phase.PLAYING
	world.soccer.clock = 300.0
	for s in world.skaters:
		s.frozen = false
	world.ball.frozen = false
	events = MatchEvents.new()
	events.soccer = world.soccer
	world.add_child(events)
	tick = 0


## Steps like netfox does (skaters, ball, match in tree order, with the
## match's ticked signal), then lets MatchEvents confirm.
func _step(n: int = 1) -> void:
	for i in n:
		for s in world.skaters:
			s.simulate(SimWorld.DT)
		world.ball.simulate(SimWorld.DT)
		world.soccer._rollback_tick(SimWorld.DT, tick, true)
		tick += 1
		events._confirm()


## Rolls the ball into team B's goal (+Z) from just in front of it.
func _shoot_into_goal() -> void:
	var r := world.ball.radius()
	world.ball.reset_to(Vector3(0, r, world.arena.field_length * 0.5 - 4.0 * r))
	world.ball.velocity = Vector3(0, 0, 20.0 * r)


func _step_until_goal() -> int:
	for i in 120:
		_step()
		if world.soccer.goals > 0:
			return tick
	return -1


func test_offline_goals_show_on_the_tick_they_happen() -> void:
	watch_signals(events)
	_shoot_into_goal()
	_step_until_goal()
	assert_eq(events.goals, 1)
	assert_eq(events.score, Vector2i(1, 0))
	assert_eq(events.last_goal_team, 0)
	assert_signal_emit_count(events, "goal_confirmed", 1)


func test_goal_waits_for_the_remote_players_input() -> void:
	events.remote_skaters = [world.skaters[0]]
	events.input_tick_of = func(_s: Skater) -> int: return remote_input_tick
	remote_input_tick = 0
	_shoot_into_goal()
	var goal_tick := _step_until_goal()
	assert_gt(goal_tick, 0)
	assert_eq(events.goals, 0, "the remote player's input hasn't arrived, so it could still change")
	events._process(0.0)
	assert_false(world.ball.explosion_confirmed, "keep the ball visible until the goal is sure")
	remote_input_tick = goal_tick - 2
	events._confirm()
	assert_eq(events.goals, 0, "input up to just before the goal isn't enough")
	remote_input_tick = goal_tick
	events._confirm()
	assert_eq(events.goals, 1)
	events._process(0.0)
	assert_true(world.ball.explosion_confirmed)


func test_a_goal_corrected_away_is_never_shown() -> void:
	watch_signals(events)
	events.remote_skaters = [world.skaters[0]]
	events.input_tick_of = func(_s: Skater) -> int: return remote_input_tick
	remote_input_tick = tick
	_shoot_into_goal()
	var goal_tick := _step_until_goal()
	# A late input arrives and the re-simulation says the ball was saved:
	# the history for those ticks is overwritten with no goal.
	for t in range(goal_tick - 3, goal_tick + 5):
		events._history[t] = [0, Vector2i.ZERO, -1, false, -1, -1]
	events._latest_tick = goal_tick + 4
	remote_input_tick = goal_tick + 4
	events._confirm()
	assert_eq(events.goals, 0)
	assert_signal_emit_count(events, "goal_confirmed", 0)


func test_rematch_resets_the_scoreboard() -> void:
	_shoot_into_goal()
	_step_until_goal()
	assert_eq(events.goals, 1)
	world.soccer.request_restart()
	_step(2)
	assert_eq(events.goals, 0)
	assert_eq(events.score, Vector2i.ZERO)
