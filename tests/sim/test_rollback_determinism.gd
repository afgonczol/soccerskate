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
	assert_gt(max_height, 6.0, "sequence should launch off the coping")
	assert_gt(s.landings, 1)
