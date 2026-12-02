extends GutTest
## Settings defaults and ranges, and InputGlyphs names for bindings.


func test_defaults_are_inside_their_ranges() -> void:
	for key: String in Settings.DEFS:
		var d: Array = Settings.DEFS[key]
		if d[2] is bool:
			continue
		assert_between(float(d[2]), float(d[3]), float(d[4]), "%s default in range" % key)


func test_values_are_clamped() -> void:
	assert_eq(Settings._coerce("camera_fov", 500.0), 100.0)
	assert_eq(Settings._coerce("master_volume", -1.0), 0.0)
	assert_eq(Settings._coerce("show_hints", 0), false)


func test_camera_height_stays_above_the_look_point() -> void:
	var cam: ChaseCamera = autofree(ChaseCamera.new())
	Settings.apply_camera(cam)
	assert_gt(cam.height, cam.look_height)
	assert_almost_eq(cam.max_fov - cam.base_fov, 92.0 - 75.0, 0.01, "FOV still widens with speed")


func test_glyphs_name_keyboard_and_pad_bindings() -> void:
	assert_eq(InputGlyphs.first(&"jump", true), "A")
	assert_eq(InputGlyphs.first(&"boost", true), "RB")
	assert_eq(InputGlyphs.first(&"push", true), "RT")
	assert_true(InputGlyphs.names(&"boost", false).has("RMB"))
	assert_eq(InputGlyphs.first(&"kick", false), "LMB")
	assert_eq(InputGlyphs.first(&"pause", true), "Menu")


func test_pause_is_not_on_the_grind_button() -> void:
	# ui_cancel includes the gamepad's B (grind); pause mustn't.
	for e in InputMap.action_get_events(&"pause"):
		if e is InputEventJoypadButton:
			assert_ne((e as InputEventJoypadButton).button_index, JOY_BUTTON_B)
	for action in [&"pause", &"scoreboard", &"reset_skater"]:
		assert_true(InputMap.has_action(action), "missing %s" % action)
