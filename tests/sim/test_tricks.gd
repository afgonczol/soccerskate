extends GutTest
## Air tricks, combos and boost awards in the simulation (DESIGN §5).

const FLIP := PlayerInput.FLIP
const GRAB := PlayerInput.GRAB
const JUMP := PlayerInput.JUMP

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)
	s.boost = 0.0


func _book_index(kind: TrickDef.Kind, dir := TrickDef.Dir.NEUTRAL) -> int:
	return s.trick_book.find(kind, dir)


## Pops an ollie on flat ground (one-tick tap) while rolling at [param speed].
func _ollie(speed := 8.0) -> void:
	s.velocity = s.nose() * speed
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	s.input.clear()
	world.step()
	assert_false(s.grounded)


## Presses [param button] for one tick with [param stick], then lets go.
func _tap(button: int, stick := Vector2.ZERO) -> void:
	s.input.set_values(stick, 0.0, 0.0, button)
	world.step()
	s.input.clear()


func _land() -> int:
	return world.step_until(func() -> bool: return s.grounded, 300)


## Rides off a kicker at [param speed]; returns once airborne.
func _kicker_launch(speed := 12.0) -> void:
	var kicker := RampPiece.new()
	kicker.position = Vector3(0, 0, 10)
	world.add_child(kicker)
	await wait_physics_frames(1)
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 25)))
	world.settle(s)
	s.boost = 0.0
	s.velocity = s.nose() * speed
	world.step_until(func() -> bool: return not s.grounded, 200)
	assert_false(s.grounded)
	assert_eq(s.launch_kind, Surface.Kind.RAMP)


func test_flat_kickflip_lands_and_banks_a_little_boost() -> void:
	_ollie()
	_tap(FLIP)
	assert_eq(s.flip_trick, _book_index(TrickDef.Kind.FLIP))
	assert_eq(s.combo_keys.size(), 1)
	assert_gt(_land(), 0)
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)
	assert_true(s.combo_keys.is_empty(), "landing banks the combo")
	assert_almost_eq(s.last_bank_score, 100.0 * s.tuning.flat_trick_value, 0.01)
	assert_gt(s.boost, 0.0)
	assert_lt(s.boost, 5.0, "a single flat-ground trick is worth very little")


func test_same_trick_scores_four_times_off_a_ramp() -> void:
	_ollie()
	_tap(FLIP)
	_land()
	var flat_score := s.last_bank_score
	var flat_boost := s.last_bank_boost
	# Long enough that the repeat penalty has worn off.
	world.step(int(s.tuning.repeat_window * 60.0) + 10)
	await _kicker_launch()
	_tap(FLIP)
	_land()
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 2)
	assert_almost_eq(s.last_bank_score / flat_score, 4.0, 0.01, "ramp launch = full value, flat = 25%")
	assert_gt(s.last_bank_boost, flat_boost * 2.0)


func test_landing_mid_flip_bails() -> void:
	_ollie()
	world.step_until(func() -> bool: return s.velocity.y < -3.0, 120)
	_tap(FLIP, Vector2(0, 1))  # Impossible: the longest flip
	assert_gt(s.flip_trick, -1)
	_land()
	assert_false(s.last_landing_clean, "flip still playing at touchdown")
	assert_eq(s.bails, 1)
	assert_eq(s.banks, 0)
	assert_eq(s.boost, 0.0)
	assert_true(s.combo_keys.is_empty())
	assert_true(s.grounded, "a bail keeps you rolling")


func test_grab_scores_more_the_longer_its_held() -> void:
	await _kicker_launch(14.0)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRAB)
	world.step(30)
	assert_eq(s.grab_trick, _book_index(TrickDef.Kind.GRAB))
	s.input.clear()
	world.step()
	assert_eq(s.grab_trick, -1)
	var def := s.trick_book.get_trick(_book_index(TrickDef.Kind.GRAB))
	assert_almost_eq(s.combo_points[0], def.points + def.points_per_second * 30.0 / 60.0, 3.0)
	_land()
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)


func test_landing_while_grabbing_bails() -> void:
	await _kicker_launch()
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRAB)
	_land()
	assert_false(s.last_landing_clean)
	assert_eq(s.bails, 1)
	assert_eq(s.boost, 0.0)


func test_trick_direction_picks_the_variant() -> void:
	_ollie()
	_tap(FLIP, Vector2(1, 0))
	assert_eq(s.trick_book.get_trick(s.flip_trick).display_name, "Heelflip")


func test_flip_then_grab_in_one_air_is_a_two_trick_combo() -> void:
	await _kicker_launch(14.0)
	_tap(FLIP)
	world.step_until(func() -> bool: return s.flip_trick < 0, 60)
	s.input.set_values(Vector2(0, -1), 0.0, 0.0, GRAB)  # Tailgrab
	world.step(10)
	s.input.clear()
	_land()
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)
	assert_eq(s.recent_keys.size(), 2)
	assert_gt(s.last_bank_score, 100.0 * 2.0 + 100.0 * 2.0, "score is the sum times the trick count")


func test_repeat_penalty_across_combos() -> void:
	_ollie()
	_tap(FLIP)
	_land()
	var first := s.last_bank_score
	world.step(30)
	_ollie()
	_tap(FLIP)
	_land()
	assert_almost_eq(s.last_bank_score, first * 0.75, 0.01, "same trick again within the window")


func test_spin_360_is_counted_from_real_rotation() -> void:
	s.velocity = s.nose() * 6.0
	# Full-height ollie, then the second jump near the top.
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step(12)
	s.input.set_values(Vector2(-1, 0), 0.0, 0.0, 0)
	world.step_until(func() -> bool: return s.velocity.y < 0.5, 120)
	# A neutral stick on the second jump (tilted, it's a board whack).
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	s.input.set_values(Vector2(-1, 0), 0.0, 0.0, 0)
	world.step_until(func() -> bool: return s.seg_rot.y > TAU - 0.25 or s.grounded, 200)
	assert_false(s.grounded, "needs enough air for a full spin")
	s.input.clear()
	_land()
	assert_true(s.last_landing_clean)
	var key := ComboRules.rotation_key(ComboRules.SPIN_BASE, 2, 1.0)
	assert_eq(ComboRules.trick_name(key, s.trick_book), "FS 360")
	assert_true(key in s.recent_keys, "the 360 was banked")


func test_banking_above_100_overcharges() -> void:
	s.boost = 100.0
	await _kicker_launch(14.0)
	s.boost = 100.0
	_tap(FLIP)
	world.step_until(func() -> bool: return s.flip_trick < 0, 60)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRAB)
	world.step(20)
	s.input.clear()
	_land()
	assert_true(s.last_landing_clean)
	assert_gt(s.boost, 100.0)
	assert_lt(s.boost, 100.0 + s.last_bank_boost, "above 100 the gain is on the log curve")
	assert_almost_eq(s.boost, ComboRules.add_boost(100.0, s.last_bank_boost), 0.01)
