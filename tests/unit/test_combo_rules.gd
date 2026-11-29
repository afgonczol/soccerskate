extends GutTest
## Scoring rules (DESIGN §5): overcharge curve, combo score and boost
## conversion, repeat penalty, rotation counting, trick lookup.


func test_boost_is_linear_up_to_100() -> void:
	assert_almost_eq(ComboRules.add_boost(20.0, 30.0), 50.0, 1e-4)
	assert_almost_eq(ComboRules.add_boost(70.0, 30.0), 100.0, 1e-4)


func test_overcharge_matches_the_design_examples() -> void:
	# Sitting at 100 and earning 100 more puts you at ~155, then ~180, ~197.
	var b := ComboRules.add_boost(100.0, 100.0)
	assert_almost_eq(b, 154.9, 0.1)
	b = ComboRules.add_boost(b, 100.0)
	assert_almost_eq(b, 180.5, 0.1)
	b = ComboRules.add_boost(b, 100.0)
	assert_almost_eq(b, 197.3, 0.1)


func test_overcharge_crossing_100_counts_the_linear_part() -> void:
	# 80 + 40: 20 fills the tank, the other 20 goes on the curve.
	var expected := 100.0 + 50.0 * log(1.0 + 20.0 / 50.0)
	assert_almost_eq(ComboRules.add_boost(80.0, 40.0), expected, 1e-4)


func test_earned_from_inverts_overcharge() -> void:
	for e: float in [0.0, 50.0, 100.0, 140.0, 400.0]:
		assert_almost_eq(ComboRules.earned_from(ComboRules.overcharge(e)), e, 1e-3)


func test_combo_score_is_sum_times_count() -> void:
	assert_eq(ComboRules.combo_score(PackedFloat32Array([100, 200, 300])), 1800.0)
	assert_eq(ComboRules.combo_score(PackedFloat32Array()), 0.0)


func test_combo_boost_scale_matches_the_design() -> void:
	var t := SkaterTuning.new()
	var single := ComboRules.combo_boost(100.0, t.combo_boost_scale, t.combo_boost_exponent)
	var decent := ComboRules.combo_boost(1500.0, t.combo_boost_scale, t.combo_boost_exponent)
	var huge := ComboRules.combo_boost(20000.0, t.combo_boost_scale, t.combo_boost_exponent)
	assert_between(single, 5.0, 15.0, "a single trick gives a little")
	assert_between(decent, 40.0, 64.0, "a decent combo is about half a tank")
	assert_gt(huge, 200.0, "a huge combo is two tanks' worth or more")
	# Flattens out: 200x the score is far less than 200x the boost.
	assert_lt(huge / single, 40.0)


func test_repeat_penalty_steps_down_to_a_floor() -> void:
	assert_eq(ComboRules.repeat_multiplier(0), 1.0)
	assert_eq(ComboRules.repeat_multiplier(1), 0.75)
	assert_eq(ComboRules.repeat_multiplier(2), 0.5)
	assert_eq(ComboRules.repeat_multiplier(3), 0.25)
	assert_eq(ComboRules.repeat_multiplier(4), ComboRules.REPEAT_FLOOR)
	assert_eq(ComboRules.repeat_multiplier(9), ComboRules.REPEAT_FLOOR)


func test_rotation_counting_tolerance() -> void:
	var tol := deg_to_rad(45.0)
	assert_eq(ComboRules.half_turns(deg_to_rad(130.0), tol), 0)
	assert_eq(ComboRules.half_turns(deg_to_rad(140.0), tol), 1)
	assert_eq(ComboRules.half_turns(deg_to_rad(-330.0), tol), 2)
	assert_eq(ComboRules.full_turns(deg_to_rad(300.0), deg_to_rad(50.0)), 0)
	assert_eq(ComboRules.full_turns(deg_to_rad(315.0), deg_to_rad(50.0)), 1)
	assert_eq(ComboRules.full_turns(deg_to_rad(700.0), deg_to_rad(50.0)), 2)


func test_rotation_names() -> void:
	var book: TrickBook = load("res://data/tricks/trick_book.tres")
	var spin := ComboRules.rotation_key(ComboRules.SPIN_BASE, 2, 1.0)
	assert_eq(ComboRules.trick_name(spin, book), "FS 360")
	assert_eq(ComboRules.trick_name(ComboRules.rotation_key(ComboRules.SPIN_BASE, 3, -1.0), book), "BS 540")
	assert_eq(ComboRules.trick_name(ComboRules.rotation_key(ComboRules.BODY_FLIP_BASE, 1, 1.0), book), "Backflip")
	assert_eq(ComboRules.trick_name(ComboRules.rotation_key(ComboRules.BODY_FLIP_BASE, 2, -1.0), book),
			"Double Frontflip")
	assert_ne(spin, ComboRules.rotation_key(ComboRules.SPIN_BASE, 2, -1.0), "FS and BS are different tricks")


func test_trick_book_has_every_direction() -> void:
	var book: TrickBook = load("res://data/tricks/trick_book.tres")
	for kind: TrickDef.Kind in [TrickDef.Kind.FLIP, TrickDef.Kind.GRAB, TrickDef.Kind.GRIND]:
		var seen := {}
		for dir: TrickDef.Dir in TrickDef.Dir.values():
			var i := book.find(kind, dir)
			assert_gt(i, -1)
			assert_eq(book.get_trick(i).direction, dir, "%s has a trick for %s" % [kind, dir])
			seen[i] = true
		assert_eq(seen.size(), 5, "five distinct tricks for kind %s" % kind)
	# Manuals only have a neutral and a nose variant; others fall back.
	var manual := book.find(TrickDef.Kind.MANUAL, TrickDef.Dir.NEUTRAL)
	assert_eq(book.find(TrickDef.Kind.MANUAL, TrickDef.Dir.LEFT), manual)
	assert_ne(book.find(TrickDef.Kind.MANUAL, TrickDef.Dir.UP), manual)
	assert_eq(ComboRules.trick_name(book.find(TrickDef.Kind.FLIP, TrickDef.Dir.NEUTRAL), book), "Kickflip")


func test_stick_directions() -> void:
	assert_eq(TrickBook.dir_from_stick(Vector2(0.2, 0.3)), TrickDef.Dir.NEUTRAL)
	assert_eq(TrickBook.dir_from_stick(Vector2(0.9, 0.3)), TrickDef.Dir.RIGHT)
	assert_eq(TrickBook.dir_from_stick(Vector2(-0.9, 0.3)), TrickDef.Dir.LEFT)
	assert_eq(TrickBook.dir_from_stick(Vector2(0.1, 1.0)), TrickDef.Dir.UP)
	assert_eq(TrickBook.dir_from_stick(Vector2(0.1, -1.0)), TrickDef.Dir.DOWN)
