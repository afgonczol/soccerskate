extends GutTest
## The simulation must be re-runnable for any past tick (DESIGN §12): the same
## state plus the same inputs must give exactly the same result, which is what
## netfox relies on when it rewinds and re-simulates.

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)
	s.boost = 100.0


## A scripted input sequence touching most of the motor: push, carve, jump,
## second jump, air rotation, air boost, land, boost up the bowl wall, launch
## off the coping, land back in, powerslide.
func _input_at(tick: int) -> Array:
	var steer := Vector2(sin(tick * 0.05), 0.0)
	var buttons := 0
	if tick in [40, 41, 42, 70]:
		buttons |= PlayerInput.JUMP
	if tick >= 60 and tick < 75:
		buttons |= PlayerInput.BOOST
		steer = Vector2(0.3, -0.6)
	if tick >= 140 and tick < 240:
		steer = Vector2.ZERO
		buttons |= PlayerInput.BOOST
	var brake := 1.0 if tick > 330 else 0.0
	if tick > 330:
		steer = Vector2(1, 0)
	return [steer, 1.0, brake, buttons]


func _run(from_tick: int, to_tick: int) -> void:
	for t in range(from_tick, to_tick):
		var i := _input_at(t)
		s.input.set_values(i[0], i[1], i[2], i[3])
		world.step()


func test_rewind_and_resimulate_matches() -> void:
	var start := SimWorld.snapshot(s)
	_run(0, 50)
	var mid := SimWorld.snapshot(s)
	_run(50, 240)
	var late := SimWorld.snapshot(s)
	_run(240, 400)
	var first_end := SimWorld.snapshot(s)

	# Rewind to tick 50 and re-run.
	SimWorld.restore(s, mid)
	_run(50, 400)
	assert_eq(SimWorld.snapshot(s), first_end, "re-simulation from tick 50 diverged")

	# Rewind into the middle of the wall ride and re-run.
	SimWorld.restore(s, late)
	_run(240, 400)
	assert_eq(SimWorld.snapshot(s), first_end, "re-simulation from tick 240 diverged")

	# Rewind to the very start and re-run everything.
	SimWorld.restore(s, start)
	_run(0, 400)
	assert_eq(SimWorld.snapshot(s), first_end, "re-simulation from tick 0 diverged")


func test_sequence_actually_exercises_the_motor() -> void:
	var was_airborne := false
	var max_jumps := 0
	var max_height := 0.0
	var rode_wall := false
	for t in 400:
		_run(t, t + 1)
		was_airborne = was_airborne or not s.grounded
		max_jumps = maxi(max_jumps, s.jumps_used)
		max_height = maxf(max_height, s.global_position.y)
		rode_wall = rode_wall or (s.grounded and s.up().y < 0.3)
	assert_true(was_airborne)
	assert_eq(max_jumps, 2)
	assert_true(rode_wall, "sequence should ride up a bowl wall")
	assert_gt(max_height, world.arena.wall_height, "sequence should launch off the coping")
	assert_gt(s.landings, 1)


## Tricks, grinds and manuals: ollie + kickflip, land into a manual, ollie
## onto a rail, grind, jump off with a grab, land and bank. The stick holds
## the balance meter (from state, so re-runs still see the same inputs).
func _trick_input_at(tick: int) -> Array:
	var steer := Vector2.ZERO
	var buttons := 0
	if tick == 10 or tick == 80:
		buttons |= PlayerInput.JUMP
	if tick == 12:
		buttons |= PlayerInput.FLIP
	if tick >= 30 and tick < 80:
		buttons |= PlayerInput.GRIND
		steer.y = _balance_stick()
	if tick > 80 and tick < 200:
		buttons |= PlayerInput.GRIND
		steer.x = _balance_stick()
	if tick >= 200 and tick < 202:
		buttons |= PlayerInput.JUMP
	if tick >= 204 and tick < 225:
		buttons |= PlayerInput.GRAB
	return [steer, 0.0, 0.0, buttons]


func _balance_stick() -> float:
	return clampf(-(s.balance * 3.0 + s.balance_vel * 0.8), -1.0, 1.0)


func _run_tricks(from_tick: int, to_tick: int) -> void:
	for t in range(from_tick, to_tick):
		var i := _trick_input_at(t)
		s.input.set_values(i[0], i[1], i[2], i[3])
		world.step()


func _setup_trick_line() -> void:
	var rail := GrindRail.new()
	rail.points = PackedVector3Array([Vector3(0, 0.6, 10), Vector3(0, 0.6, -16)])
	world.add_child(rail)
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.5, 0.02, 30)))
	world.settle(s)
	s.velocity = s.nose() * 10.0
	s.boost = 50.0


func test_tricks_rewind_and_resimulate_matches() -> void:
	_setup_trick_line()
	var start := SimWorld.snapshot(s)
	_run_tricks(0, 90)
	var mid := SimWorld.snapshot(s)
	_run_tricks(90, 300)
	var first_end := SimWorld.snapshot(s)
	SimWorld.restore(s, mid)
	_run_tricks(90, 300)
	assert_eq(SimWorld.snapshot(s), first_end, "re-simulation from tick 90 diverged")
	SimWorld.restore(s, start)
	_run_tricks(0, 300)
	assert_eq(SimWorld.snapshot(s), first_end, "re-simulation from tick 0 diverged")


func test_trick_sequence_exercises_the_trick_system() -> void:
	_setup_trick_line()
	var manualed := false
	var grinded := false
	var grabbed := false
	for t in 300:
		_run_tricks(t, t + 1)
		manualed = manualed or s.is_manualing()
		grinded = grinded or s.is_grinding()
		grabbed = grabbed or s.grab_trick >= 0
	assert_true(manualed, "should manual")
	assert_true(grinded, "should grind")
	assert_true(grabbed, "should grab")
	assert_eq(s.banks + s.bails, 1, "one combo, landed or bailed")


## Two skaters, the ball and match rules: kickoff, a race to the ball, hits,
## kicks and a collision between the skaters.
func _match_snapshot(w: SimWorld) -> Dictionary:
	var snap := {}
	for i in w.skaters.size():
		snap["s%d" % i] = SimWorld.snapshot(w.skaters[i])
	snap["ball"] = SimWorld.snapshot_of(w.ball, Ball.STATE_PROPERTIES)
	snap["match"] = SimWorld.snapshot_of(w.soccer, SoccerMatch.STATE_PROPERTIES)
	return snap


func _match_restore(w: SimWorld, snap: Dictionary) -> void:
	for i in w.skaters.size():
		SimWorld.restore(w.skaters[i], snap["s%d" % i])
	SimWorld.restore(w.ball, snap["ball"])
	SimWorld.restore(w.soccer, snap["match"])


## Both skaters driven by the test bot (its input is a pure function of
## state, so re-runs see the same inputs).
func _run_match(w: SimWorld, from_tick: int, to_tick: int) -> void:
	for t in range(from_tick, to_tick):
		for sk in w.skaters:
			var i := BallChaser.decide(sk, w.ball, w.arena.field_length * 0.5)
			sk.input.set_values(i[0], i[1], i[2], i[3])
		w.step()


func test_match_rewind_and_resimulate_matches() -> void:
	var w := world
	s.team = 0
	var other := w.add_skater()
	other.team = 1
	w.add_ball()
	w.add_match()
	w.soccer.kickoff_time = 1.0
	w.soccer.restart()
	var start := _match_snapshot(w)
	_run_match(w, 0, 150)
	var mid := _match_snapshot(w)
	_run_match(w, 150, 480)
	var first_end := _match_snapshot(w)
	assert_gt(w.ball.global_position.distance_to(Vector3(0, w.ball.radius(), 0)), 1.0, "the ball got played")
	assert_gt(w.ball.last_toucher, -1)
	_match_restore(w, mid)
	_run_match(w, 150, 480)
	assert_eq(_match_snapshot(w), first_end, "re-simulation from tick 150 diverged")
	_match_restore(w, start)
	_run_match(w, 0, 480)
	assert_eq(_match_snapshot(w), first_end, "re-simulation from tick 0 diverged")
