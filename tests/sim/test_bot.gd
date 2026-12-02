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


func test_only_the_closest_teammate_goes_for_the_ball() -> void:
	var near := world.add_skater(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 20)))
	var far := world.add_skater(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 70)))
	near.team = 0
	far.team = 0
	world.add_ball()
	var bot_near: BallChaser = autofree(BallChaser.new())
	bot_near.skater = near
	bot_near.ball = world.ball
	bot_near.skaters = [near, far]
	var bot_far: BallChaser = autofree(BallChaser.new())
	bot_far.skater = far
	bot_far.ball = world.ball
	bot_far.skaters = [near, far]
	assert_eq(bot_near._rank(), 0, "closest attacks")
	assert_eq(bot_far._rank(), 1, "the other supports")


func test_a_supporting_bot_heads_back_toward_its_own_goal() -> void:
	var s := world.add_skater(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 30)))
	s.team = 0
	world.add_ball(Vector3(0, 1.825, 60))
	world.settle(s)
	var goal_z := world.arena.field_length * 0.5
	var start := s.global_position.z
	world.step_until(func() -> bool:
		var i := BallChaser.hold_position(s, world.ball, goal_z, 2)
		s.input.set_values(i[0], i[1], i[2], i[3])
		return false, 60 * 8)
	assert_lt(s.global_position.z, start - 40.0, "rode back toward the -Z goal it defends")
