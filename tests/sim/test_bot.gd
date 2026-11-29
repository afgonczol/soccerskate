extends GutTest
## The dumb test bot can find the ball and score on an empty net.

var world: SimWorld


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)


func test_bot_scores_on_an_empty_net() -> void:
	var s := world.add_skater()
	s.team = 0
	world.add_ball()
	var m := world.add_match()
	m.restart()
	var scored := world.step_until(func() -> bool:
		var i := BallChaser.decide(s, world.ball, world.arena.field_length * 0.5)
		s.input.set_values(i[0], i[1], i[2], i[3])
		return m.goals > 0, 60 * 60)
	assert_gt(scored, 0, "should score within a minute")
	assert_eq(m.score, Vector2i(1, 0), "in the right goal")
