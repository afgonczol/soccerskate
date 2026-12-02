extends SceneTree
## Writes the default input map (docs/DESIGN.md §10) into project.godot.
##
## Run from the project root:
##   godot --headless --script res://tools/gen_input_map.gd
##
## Re-run after changing the bindings below. Actions are replaced wholesale,
## so edits made in the editor's Input Map tab to these actions are lost.

const DEADZONE := 0.2

# action -> list of events. Each event is [kind, code, (axis sign)].
#   "key": physical keycode, "mouse": mouse button, "button": joypad button,
#   "axis": joypad axis with sign (+1 / -1).
var BINDINGS := {
	# Left stick / WASD. On the ground: steer. In the air: pitch & yaw.
	"steer_left": [["key", KEY_A], ["key", KEY_LEFT], ["axis", JOY_AXIS_LEFT_X, -1]],
	"steer_right": [["key", KEY_D], ["key", KEY_RIGHT], ["axis", JOY_AXIS_LEFT_X, 1]],
	"stick_up": [["key", KEY_W], ["key", KEY_UP], ["axis", JOY_AXIS_LEFT_Y, -1]],
	"stick_down": [["key", KEY_S], ["key", KEY_DOWN], ["axis", JOY_AXIS_LEFT_Y, 1]],
	"push": [["key", KEY_W], ["key", KEY_UP], ["axis", JOY_AXIS_TRIGGER_RIGHT, 1]],
	"brake": [["key", KEY_S], ["key", KEY_DOWN], ["axis", JOY_AXIS_TRIGGER_LEFT, 1]],
	"air_roll": [["key", KEY_CTRL], ["axis", JOY_AXIS_TRIGGER_LEFT, 1]],
	"jump": [["key", KEY_SPACE], ["button", JOY_BUTTON_A]],
	"flip": [["key", KEY_Q], ["button", JOY_BUTTON_X]],
	"grab": [["key", KEY_E], ["button", JOY_BUTTON_Y]],
	"grind": [["key", KEY_F], ["button", JOY_BUTTON_B]],
	"kick": [["mouse", MOUSE_BUTTON_LEFT], ["button", JOY_BUTTON_LEFT_SHOULDER]],
	"boost": [["key", KEY_SHIFT], ["mouse", MOUSE_BUTTON_RIGHT], ["button", JOY_BUTTON_RIGHT_SHOULDER]],
	# Camera (presentation only, never sent to the simulation)
	"ball_cam": [["key", KEY_C], ["button", JOY_BUTTON_RIGHT_STICK]],
	"cam_left": [["axis", JOY_AXIS_RIGHT_X, -1]],
	"cam_right": [["axis", JOY_AXIS_RIGHT_X, 1]],
	"cam_up": [["axis", JOY_AXIS_RIGHT_Y, -1]],
	"cam_down": [["axis", JOY_AXIS_RIGHT_Y, 1]],
	# Match. Pause is its own action: Godot's ui_cancel includes the
	# gamepad's B, which is grind.
	"pause": [["key", KEY_ESCAPE], ["button", JOY_BUTTON_START]],
	"scoreboard": [["key", KEY_TAB], ["button", JOY_BUTTON_BACK]],
	# Restart the match (Freeskate: back to the start). Keyboard only, so a
	# stray gamepad press can't end a match; the pause menu has it too.
	"reset_skater": [["key", KEY_R]],
	# Debug
	"toggle_tuning": [["key", KEY_F1]],
	"toggle_debug": [["key", KEY_F3]],
}


func _init() -> void:
	for action: String in BINDINGS:
		var events: Array[InputEvent] = []
		for spec: Array in BINDINGS[action]:
			events.append(_make_event(spec))
		ProjectSettings.set_setting("input/" + action, {"deadzone": DEADZONE, "events": events})
	var err := ProjectSettings.save()
	if err != OK:
		push_error("Failed to save project settings: %s" % error_string(err))
		quit(1)
		return
	print("Wrote %d input actions to project.godot" % BINDINGS.size())
	quit(0)


func _make_event(spec: Array) -> InputEvent:
	match spec[0]:
		"key":
			var e := InputEventKey.new()
			e.physical_keycode = spec[1]
			e.device = -1
			return e
		"mouse":
			var e := InputEventMouseButton.new()
			e.button_index = spec[1]
			e.device = -1
			return e
		"button":
			var e := InputEventJoypadButton.new()
			e.button_index = spec[1]
			e.device = -1
			return e
		"axis":
			var e := InputEventJoypadMotion.new()
			e.axis = spec[1]
			e.axis_value = spec[2]
			e.device = -1
			return e
	push_error("Unknown binding kind: %s" % spec[0])
	return null
