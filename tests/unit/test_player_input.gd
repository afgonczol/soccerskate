extends GutTest


func test_buttons_pack_into_distinct_bits() -> void:
	var all := [PlayerInput.JUMP, PlayerInput.FLIP, PlayerInput.GRAB, PlayerInput.GRIND,
		PlayerInput.KICK, PlayerInput.BOOST, PlayerInput.AIR_ROLL]
	var seen := 0
	for b: int in all:
		assert_eq(seen & b, 0, "button bits overlap")
		seen |= b


func test_is_held_reads_bitmask() -> void:
	var inp: PlayerInput = autofree(PlayerInput.new())
	inp.set_values(Vector2.ZERO, 0.0, 0.0, PlayerInput.JUMP | PlayerInput.BOOST)
	assert_true(inp.is_held(PlayerInput.JUMP))
	assert_true(inp.is_held(PlayerInput.BOOST))
	assert_false(inp.is_held(PlayerInput.KICK))


func test_clear_resets_everything() -> void:
	var inp: PlayerInput = autofree(PlayerInput.new())
	inp.set_values(Vector2(1, -1), 1.0, 0.5, PlayerInput.KICK)
	inp.clear()
	assert_eq(inp.steer, Vector2.ZERO)
	assert_eq(inp.push, 0.0)
	assert_eq(inp.brake, 0.0)
	assert_eq(inp.buttons, 0)


func test_every_input_action_exists() -> void:
	for action in [&"steer_left", &"steer_right", &"stick_up", &"stick_down", &"push", &"brake",
			&"air_roll", &"jump", &"flip", &"grab", &"grind", &"kick", &"boost", &"ball_cam"]:
		assert_true(InputMap.has_action(action), "missing input action %s" % action)
