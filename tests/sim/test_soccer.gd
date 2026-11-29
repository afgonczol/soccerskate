extends GutTest
## Hits, kicks, bumps, knockdowns and match rules (DESIGN §6, §7, §9).
## Distances and speeds are at the game's 2× Rocket League scale.

const KICK := PlayerInput.KICK
const JUMP := PlayerInput.JUMP
const FLIP := PlayerInput.FLIP

var world: SimWorld
var a: Skater
var b: Skater
var ball: Ball


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	a = world.add_skater()
	a.team = 0
	b = world.add_skater(Transform3D(Basis.IDENTITY, Vector3(60, 0.02, 60)))
	b.team = 1
	ball = world.add_ball()
	world.add_match()
	world.soccer.phase = SoccerMatch.Phase.PLAYING
	world.soccer.clock = 300.0
	world.settle(a)
	world.settle(b)


## Puts [param s] [param dist] m from the ball's surface, facing it along -Z,
## rolling at [param speed].
func _line_up(s: Skater, dist: float, speed: float) -> void:
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(ball.global_position.x, 0.02, ball.global_position.z + dist + ball.radius())))
	world.settle(s)
	s.velocity = s.nose() * speed
	s.input.clear()


func test_body_hit_sends_the_ball_forward_harder_than_you_ride() -> void:
	_line_up(a, 12.0, 24.0)
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 120)
	world.step(2)
	assert_gt(ball.velocity.length(), 28.0, "hit punch on top of the skater's speed")
	assert_lt(ball.velocity.z, -20.0, "goes the way the skater was going")
	assert_eq(ball.last_toucher, 0)
	assert_lt(a.forward_speed(), 24.0, "the hit slows the skater a little")


func test_faster_hits_go_further() -> void:
	_line_up(a, 12.0, 16.0)
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 120)
	world.step(2)
	var slow := ball.velocity.length()
	_line_up(a, 60.0, 0.0)
	ball.reset_to(Vector3(0, ball.radius(), 0))
	world.step(5)
	_line_up(a, 12.0, 40.0)
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 120)
	world.step(2)
	assert_gt(ball.velocity.length(), slow * 1.5)


func test_kick_aims_along_heading_with_lift() -> void:
	_line_up(a, 0.8, 0.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step()
	a.input.clear()
	world.step()
	var v := ball.velocity
	assert_almost_eq(v.length(), ball.tuning.kick_power, 3.0)
	assert_lt(v.z, -20.0)
	assert_almost_eq(rad_to_deg(asin(v.normalized().y)), ball.tuning.kick_lift, 4.0)
	assert_almost_eq(v.x, 0.0, 1.0)


func test_kick_stick_turns_the_aim() -> void:
	_line_up(a, 0.8, 0.0)
	a.input.set_values(Vector2(1, 0), 0.0, 0.0, KICK)
	world.step(2)
	assert_gt(ball.velocity.x, 10.0, "stick right kicks right")


func test_kick_power_grows_with_speed() -> void:
	_line_up(a, 4.0, 28.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step(3)
	assert_gt(ball.velocity.length(), ball.tuning.kick_power + 16.0)


func test_kick_out_of_reach_whiffs_and_has_a_cooldown() -> void:
	_line_up(a, 12.0, 0.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step(5)
	assert_lt(ball.velocity.length(), 0.5, "too far to kick")
	a.input.clear()
	world.step()
	# Walk up and press again straight away: still cooling down.
	_line_up(a, 0.8, 0.0)
	a.kick_cooldown = 0.3
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step(3)
	assert_lt(ball.velocity.length(), 0.5)
	a.input.clear()
	world.step(20)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step(3)
	assert_gt(ball.velocity.length(), 20.0)


func test_kick_mid_air_is_a_ball_touch_trick() -> void:
	ball.reset_to(Vector3(0, ball.radius() + 2.4, 0))
	ball.frozen = true  # hold it up for the volley
	_line_up(a, 5.0, 16.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, FLIP)
	world.step()
	ball.frozen = false
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, KICK)
	world.step_until(func() -> bool: return ball.velocity.length() > 5.0, 30)
	assert_true(ComboRules.BALL_TOUCH_KEY in a.combo_keys, "volley mid-combo is a Ball Touch")
	assert_true(ball.last_touch_style)
	a.input.clear()
	world.step_until(func() -> bool: return a.grounded, 120)
	assert_true(a.last_landing_clean)
	# Kickflip (25 flat) + Ball Touch (250), × (2 tricks + 2 bonus).
	assert_almost_eq(a.last_bank_score, (25.0 + 250.0) * 4.0, 0.5)


func test_hard_bump_knocks_the_slower_skater_down() -> void:
	a.reset_to(Transform3D(Basis.IDENTITY, Vector3(20, 0.02, 20)))
	b.reset_to(Transform3D(Basis(Vector3.UP, PI), Vector3(20, 0.02, -20)))
	world.settle(a)
	world.settle(b)
	a.velocity = a.nose() * 52.0
	b.velocity = b.nose() * 8.0
	b.combo_keys = PackedInt32Array([0])
	b.combo_points = PackedFloat32Array([100])
	world.step_until(func() -> bool: return a.knockdowns + b.knockdowns > 0, 120)
	assert_eq(b.knockdowns, 1, "the slower one goes down")
	assert_eq(a.knockdowns, 0)
	assert_true(b.combo_keys.is_empty(), "and loses the combo")
	assert_lt(b.velocity.z, 0.0, "tumbles the way it was hit")
	world.step(int(b.tuning.knockdown_time * 60.0) + 2)
	assert_false(b.is_knocked_down(), "back up in about half a second")
	assert_gt(b.immune_left, 0.0)


func test_soft_bump_just_pushes() -> void:
	a.reset_to(Transform3D(Basis.IDENTITY, Vector3(20, 0.02, 20)))
	b.reset_to(Transform3D(Basis(Vector3.UP, PI), Vector3(20, 0.02, 12)))
	world.settle(a)
	world.settle(b)
	a.velocity = a.nose() * 16.0
	world.step(60)
	assert_eq(a.knockdowns + b.knockdowns, 0)
	assert_gt(a.body_center().distance_to(b.body_center()), a.tuning.body_radius * 2.0 - 0.05, "no overlap")


func test_knocked_down_skater_doesnt_touch_the_ball() -> void:
	_line_up(a, 6.0, 20.0)
	a.knocked_left = 1.0
	world.step(30)
	assert_lt(ball.velocity.length(), 0.5)


func test_goal_scores_and_kicks_off_again() -> void:
	var m := world.soccer
	ball.reset_to(Vector3(0, ball.radius(), 90))
	world.step()
	ball.velocity = Vector3(0, 0, 36)
	world.step_until(func() -> bool: return m.goals > 0, 120)
	assert_eq(m.score, Vector2i(1, 0), "ball in the +Z goal is team A's")
	assert_eq(m.phase, SoccerMatch.Phase.GOAL)
	assert_true(ball.exploded)
	world.step(int(m.celebration_time * 60.0) + 2)
	assert_eq(m.phase, SoccerMatch.Phase.KICKOFF)
	assert_almost_eq(ball.global_position, Vector3(0, ball.radius(), 0), Vector3.ONE * 0.01)
	assert_true(a.frozen and b.frozen)
	assert_almost_eq(a.global_position.z, -m.kickoff_distance, 0.1, "team A kicks off from its own half")
	assert_almost_eq(b.global_position.z, m.kickoff_distance, 0.1)
	assert_eq(a.boost, a.tuning.kickoff_boost)
	world.step(int(m.kickoff_time * 60.0) + 2)
	assert_eq(m.phase, SoccerMatch.Phase.PLAYING)
	assert_false(a.frozen or ball.frozen)


func test_frozen_at_kickoff() -> void:
	var m := world.soccer
	m.restart()
	a.input.set_values(Vector2.ZERO, 1.0, 0.0, PlayerInput.BOOST)
	var start := a.global_position
	world.step(int(m.kickoff_time * 60.0) - 5)
	assert_eq(a.global_position, start, "can't move before the whistle")
	world.step(30)
	assert_gt(a.global_position.distance_to(start), 1.0)


func test_regulation_ends_with_a_winner() -> void:
	var m := world.soccer
	m.clock = 0.5
	m.score = Vector2i(2, 1)
	world.step(40)
	assert_eq(m.phase, SoccerMatch.Phase.ENDED)


func test_tie_goes_to_golden_goal_overtime() -> void:
	var m := world.soccer
	m.clock = 0.5
	world.step(40)
	assert_eq(m.phase, SoccerMatch.Phase.PLAYING)
	assert_true(m.overtime)
	assert_eq(m.clock_text().left(1), "+")
	ball.reset_to(Vector3(0, ball.radius(), -90))
	world.step()
	ball.velocity = Vector3(0, 0, -36)
	world.step_until(func() -> bool: return m.goals > 0, 120)
	assert_eq(m.score, Vector2i(0, 1))
	world.step(int(m.celebration_time * 60.0) + 2)
	assert_eq(m.phase, SoccerMatch.Phase.ENDED, "first goal in overtime wins")


func test_style_goal_pays_boost() -> void:
	var m := world.soccer
	a.boost = 0.0
	ball.reset_to(Vector3(0, ball.radius(), 90))
	world.step()
	ball.velocity = Vector3(0, 0, 36)
	ball.last_toucher = 0
	ball.last_touch_tick = m.ticks
	ball.last_touch_style = true
	world.step_until(func() -> bool: return m.goals > 0, 120)
	assert_true(m.last_goal_style)
	assert_eq(m.last_goal_scorer, 0)
	assert_almost_eq(a.boost, a.tuning.style_goal_boost, 0.01)


func test_own_goal_is_not_a_style_goal() -> void:
	var m := world.soccer
	ball.reset_to(Vector3(0, ball.radius(), -90))
	world.step()
	ball.velocity = Vector3(0, 0, -36)
	ball.last_toucher = 0
	ball.last_touch_tick = m.ticks
	ball.last_touch_style = true
	world.step_until(func() -> bool: return m.goals > 0, 120)
	assert_eq(m.score, Vector2i(0, 1))
	assert_false(m.last_goal_style)


func test_kickoff_spots_are_mirror_symmetric() -> void:
	var m := world.soccer
	for n in [1, 2, 3]:
		for i in n:
			var ta := m.kickoff_transform(0, i, n)
			var tb := m.kickoff_transform(1, i, n)
			assert_almost_eq(ta.origin, -Vector3(tb.origin.x, -tb.origin.y, tb.origin.z), Vector3.ONE * 1e-4)
			assert_almost_eq(ta.basis.z, -tb.basis.z, Vector3.ONE * 1e-4)


func test_ground_hits_drive_the_ball_low() -> void:
	_line_up(a, 12.0, 46.0)
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 120)
	world.step(2)
	var v := ball.velocity
	assert_between(v.length(), 56.0, 80.0, "Rocket League-ish: a full-speed hit sends a resting ball ~1.5x as fast")
	# The ball's center is above a grounded skater's shoulders, so like a Rocket
	# League car the skater hits below it and pops it up a little; the punch
	# is flattened, so it still stays low.
	assert_between(rad_to_deg(asin(v.normalized().y)), 5.0, 20.0, "pops up a little, stays low")


func test_whack_is_a_dodge_with_the_board() -> void:
	var vy_before := s_jump(a, Vector2(0, 1))
	assert_true(a.is_whacking())
	assert_eq(a.jumps_used, 2)
	assert_gt(-a.velocity.z, 10.0 + a.tuning.whack_dodge_speed - 1.0, "burst of speed toward the stick")
	assert_lt(a.velocity.y, vy_before + 0.01, "no upward pop like a double jump")


func test_sideways_whack_turns_the_board_to_its_new_travel() -> void:
	s_jump(a, Vector2(1, 0))
	var travel := Vector3(a.velocity.x, 0, a.velocity.z).normalized()
	assert_almost_eq(absf(SkaterMotor.heading(a).dot(travel)), 1.0, 0.01)


func test_neutral_second_jump_is_still_a_double_jump() -> void:
	s_jump(a, Vector2.ZERO)
	assert_false(a.is_whacking())
	assert_gt(a.velocity.y, 8.0)


func test_whack_hits_harder_than_the_body() -> void:
	# Body hit from a short hop at 16 m/s.
	_line_up(a, 4.0, 16.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	a.input.clear()
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 60)
	world.step(2)
	var body := ball.velocity.length()
	_line_up(a, 60.0, 0.0)
	ball.reset_to(Vector3(0, ball.radius(), 0))
	world.step(3)
	# Same approach, but whack it.
	_line_up(a, 4.0, 16.0)
	a.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	a.input.set_values(Vector2(0, 1), 0.0, 0.0, 0)
	world.step()
	a.input.set_values(Vector2(0, 1), 0.0, 0.0, JUMP)
	world.step()
	a.input.clear()
	world.step_until(func() -> bool: return ball.velocity.length() > 1.0, 60)
	world.step(2)
	assert_true(a.whack_hit)
	assert_gt(ball.velocity.length(), body * 1.5)
	assert_lt(ball.velocity.z, 0.0, "goes the way the board swung")
	assert_true(ComboRules.BALL_TOUCH_KEY in a.combo_keys, "a whack in the air is a Ball Touch")
	assert_true(ball.last_touch_style)


func test_landing_mid_whack_is_clean() -> void:
	s_jump(a, Vector2(1, 0))
	assert_true(a.is_whacking())
	world.step_until(func() -> bool: return a.grounded, 120)
	assert_true(a.last_landing_clean)
	assert_false(a.is_whacking())


## Ollie, then second-jump with [param stick] a few ticks later, far from
## the ball. Returns the vertical speed just before the second jump.
func s_jump(s: Skater, stick: Vector2) -> float:
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(40, 0.02, 40)))
	world.settle(s)
	s.velocity = s.nose() * 10.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	s.input.set_values(stick, 0.0, 0.0, 0)
	world.step(5)
	# Gravity this coming tick, so the comparison is like for like.
	var vy := s.velocity.y - s.tuning.gravity * SimWorld.DT
	s.input.set_values(stick, 0.0, 0.0, JUMP)
	world.step()
	s.input.clear()
	return vy
