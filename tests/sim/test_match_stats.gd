extends GutTest
## Per-player stats (MatchStats): goals, assists, shots, saves and the
## trick numbers, kept in SoccerMatch.stats.

var world: SimWorld
var a: Skater  # team A, attacks +Z
var b: Skater  # team B, attacks -Z
var c: Skater  # team B
var ball: Ball
var m: SoccerMatch


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	a = world.add_skater()
	a.team = 0
	b = world.add_skater(Transform3D(Basis.IDENTITY, Vector3(60, 0.02, 60)))
	b.team = 1
	c = world.add_skater(Transform3D(Basis.IDENTITY, Vector3(-60, 0.02, 60)))
	c.team = 1
	ball = world.add_ball()
	m = world.add_match()
	m.restart()
	m.phase = SoccerMatch.Phase.PLAYING
	for s in m.skaters:
		s.frozen = false
	ball.frozen = false


func _stat(skater: int, stat: int) -> float:
	return MatchStats.value(m.stats, skater, stat)


## Pretends skater [param index] touched the ball this tick, sending it
## off at [param vel] from [param pos].
func _touch(index: int, pos: Vector3, vel: Vector3) -> void:
	var before := m._ball_snapshot()
	ball.global_position = pos
	ball.velocity = vel
	ball.last_toucher = index
	ball.last_touch_tick = m.ticks + 1
	m.ticks += 1
	m._count_touch(before)


func test_stats_start_at_zero_for_every_skater() -> void:
	assert_eq(m.stats.size(), 3 * MatchStats.COUNT)
	for i in 3:
		for stat in [MatchStats.GOALS, MatchStats.ASSISTS, MatchStats.SHOTS, MatchStats.SAVES, MatchStats.COMBOS]:
			assert_eq(_stat(i, stat), 0.0)


func test_on_target_follows_the_flight() -> void:
	var r := ball.radius()
	var g := ball.tuning.gravity
	var line := world.arena.field_length * 0.5
	assert_eq(MatchStats.on_target(Vector3(0, r, line - 40), Vector3(0, 0, 40), r, g, world.arena), 1, "straight in")
	assert_eq(MatchStats.on_target(Vector3(0, r, -line + 40), Vector3(0, 0, -40), r, g, world.arena), -1, "the other goal")
	assert_eq(MatchStats.on_target(Vector3(0, r, line - 40), Vector3(40, 0, 40), r, g, world.arena), 0, "wide")
	assert_eq(MatchStats.on_target(Vector3(0, r, line - 40), Vector3(0, 30, 40), r, g, world.arena), 0, "over")
	assert_eq(MatchStats.on_target(Vector3(0, r, 0), Vector3(0, 0, 10), r, g, world.arena), 0, "too slow to count")


func test_a_touch_that_puts_the_ball_on_target_is_a_shot_once() -> void:
	var line := world.arena.field_length * 0.5
	_touch(1, Vector3(0, ball.radius(), -line + 50), Vector3(0, 0, -40))
	assert_eq(_stat(1, MatchStats.SHOTS), 1.0)
	# Touching it again while it's still on target isn't another shot.
	_touch(1, Vector3(0, ball.radius(), -line + 40), Vector3(0, 0, -42))
	assert_eq(_stat(1, MatchStats.SHOTS), 1.0)


func test_stopping_a_ball_headed_into_your_goal_is_a_save() -> void:
	var line := world.arena.field_length * 0.5
	ball.global_position = Vector3(0, ball.radius(), -line + 30)
	ball.velocity = Vector3(0, 0, -40)
	_touch(0, Vector3(0, ball.radius(), -line + 30), Vector3(5, 3, 30))
	assert_eq(_stat(0, MatchStats.SAVES), 1.0)


func test_clearing_a_far_away_ball_is_not_a_save() -> void:
	ball.global_position = Vector3(0, ball.radius(), 0)
	ball.velocity = Vector3(0, 0, -40)
	_touch(0, Vector3(0, ball.radius(), 0), Vector3(0, 0, 30))
	assert_eq(_stat(0, MatchStats.SAVES), 0.0)


func test_goal_counts_for_the_scorer_with_a_teammates_assist() -> void:
	var line := world.arena.field_length * 0.5
	_touch(2, Vector3(0, ball.radius(), -40), Vector3(0, 0, -30))
	_touch(1, Vector3(0, ball.radius(), -line + 20), Vector3(0, 0, -40))
	ball.global_position = Vector3(0, ball.radius(), -line - ball.radius() - 1.0)
	world.step()
	assert_eq(m.score, Vector2i(0, 1))
	assert_eq(m.last_goal_scorer, 1)
	assert_eq(m.last_goal_assist, 2)
	assert_eq(_stat(1, MatchStats.GOALS), 1.0)
	assert_eq(_stat(2, MatchStats.ASSISTS), 1.0)


func test_no_assist_from_the_other_team() -> void:
	var line := world.arena.field_length * 0.5
	_touch(0, Vector3(0, ball.radius(), -40), Vector3(0, 0, -30))
	_touch(1, Vector3(0, ball.radius(), -line + 20), Vector3(0, 0, -40))
	ball.global_position = Vector3(0, ball.radius(), -line - ball.radius() - 1.0)
	world.step()
	assert_eq(m.last_goal_assist, -1)
	assert_eq(_stat(0, MatchStats.ASSISTS), 0.0)


func test_own_goal_credits_nobody() -> void:
	var line := world.arena.field_length * 0.5
	_touch(0, Vector3(0, ball.radius(), -line + 20), Vector3(0, 0, -40))
	ball.global_position = Vector3(0, ball.radius(), -line - ball.radius() - 1.0)
	world.step()
	assert_eq(m.score, Vector2i(0, 1), "team B gets the goal")
	assert_eq(_stat(0, MatchStats.GOALS), 0.0)


func test_landed_combos_count_with_their_boost_and_best_score() -> void:
	b.banks += 1
	b.last_bank_boost = 25.0
	b.last_bank_score = 1500.0
	world.step()
	b.banks += 1
	b.last_bank_boost = 10.0
	b.last_bank_score = 400.0
	world.step()
	assert_eq(_stat(1, MatchStats.COMBOS), 2.0)
	assert_almost_eq(_stat(1, MatchStats.BOOST_EARNED), 35.0, 0.01)
	assert_almost_eq(_stat(1, MatchStats.BEST_COMBO), 1500.0, 0.01)
	assert_eq(_stat(0, MatchStats.COMBOS), 0.0)


func test_restart_clears_the_stats() -> void:
	b.banks += 1
	b.last_bank_boost = 25.0
	world.step()
	m.request_restart()
	world.step()
	assert_eq(_stat(1, MatchStats.COMBOS), 0.0)
	assert_eq(_stat(1, MatchStats.BOOST_EARNED), 0.0)


func test_mvp_score_weights_goals_over_shots() -> void:
	var st := MatchStats.make(2)
	st[0 * MatchStats.COUNT + MatchStats.GOALS] = 1
	st[1 * MatchStats.COUNT + MatchStats.SHOTS] = 3
	assert_gt(MatchStats.score(st, 0), MatchStats.score(st, 1))


func test_meeting_a_hard_kickoff_hit_is_not_a_save() -> void:
	ball.global_position = Vector3(0, ball.radius(), -5)
	ball.velocity = Vector3(0, 0, -70)
	_touch(0, Vector3(0, ball.radius(), -5), Vector3(0, 0, 20))
	assert_eq(_stat(0, MatchStats.SAVES), 0.0)
