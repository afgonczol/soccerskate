extends GutTest
## Freeskate (SoccerMatch.free_play): no kickoff, no clock, and after a goal
## only the ball resets.

var world: SimWorld
var s: Skater
var m: SoccerMatch


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.add_ball()
	m = world.add_match()
	m.free_play = true
	m.restart()


func test_starts_playing_right_away() -> void:
	assert_eq(m.phase, SoccerMatch.Phase.PLAYING)
	assert_false(s.frozen)
	assert_false(world.ball.frozen)


func test_the_clock_never_runs() -> void:
	world.step(600)
	assert_eq(m.clock, m.match_length)
	assert_eq(m.phase, SoccerMatch.Phase.PLAYING)


func test_after_a_goal_only_the_ball_comes_back() -> void:
	var line := world.arena.field_length * 0.5
	world.ball.global_position = Vector3(0, world.ball.radius(), line + world.ball.radius() + 1.0)
	s.global_position = Vector3(30, 0.02, 10)
	world.step()
	assert_eq(m.phase, SoccerMatch.Phase.GOAL)
	assert_eq(m.goals, 1)
	world.step(int(m.celebration_time * 60.0) + 2)
	assert_eq(m.phase, SoccerMatch.Phase.PLAYING)
	assert_false(world.ball.frozen)
	assert_false(world.ball.exploded)
	assert_almost_eq(world.ball.global_position.z, 0.0, 1.0, "ball back at center")
	assert_gt(s.global_position.distance_to(Vector3(0, 0, -m.kickoff_distance)), 20.0, "skater wasn't sent to kickoff")


func test_unlimited_boost_tops_up() -> void:
	m.unlimited_boost = true
	s.boost = 0.0
	world.step()
	assert_gte(s.boost, 100.0)


func test_works_without_a_ball() -> void:
	var w2 := SimWorld.new()
	add_child_autofree(w2)
	await wait_physics_frames(1)
	var s2 := w2.add_skater()
	var m2 := w2.add_match()
	m2.free_play = true
	m2.restart()
	w2.step(30)
	assert_eq(m2.phase, SoccerMatch.Phase.PLAYING)
	assert_false(s2.frozen)
