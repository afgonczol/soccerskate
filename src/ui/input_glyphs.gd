class_name InputGlyphs
extends RefCounted
## Readable names for input bindings ("Space", "LMB", "A", "RT"), read from
## the InputMap so the controls screen and button hints always match the
## real bindings. Gamepad names use the Xbox layout.

const _PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const _MOUSE := {
	MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB",
}


## Every binding of [param action] for a gamepad ([param pad]) or the
## keyboard and mouse, e.g. ["Shift", "RMB"].
static func names(action: StringName, pad: bool) -> PackedStringArray:
	var out := PackedStringArray()
	if not InputMap.has_action(action):
		return out
	for e in InputMap.action_get_events(action):
		var n := event_name(e, pad)
		if n != "" and not out.has(n):
			out.append(n)
	return out


## The first binding of [param action], or "?" if it has none.
static func first(action: StringName, pad: bool) -> String:
	var n := names(action, pad)
	return n[0] if not n.is_empty() else "?"


## [param e]'s name, or "" if it isn't for that kind of device.
static func event_name(e: InputEvent, pad: bool) -> String:
	if pad:
		if e is InputEventJoypadButton:
			return _PAD_BUTTONS.get((e as InputEventJoypadButton).button_index, "Button %d" % (e as InputEventJoypadButton).button_index)
		if e is InputEventJoypadMotion:
			var m := e as InputEventJoypadMotion
			var neg := m.axis_value < 0.0
			match m.axis:
				JOY_AXIS_TRIGGER_LEFT:
					return "LT"
				JOY_AXIS_TRIGGER_RIGHT:
					return "RT"
				JOY_AXIS_LEFT_X:
					return "Left stick ←" if neg else "Left stick →"
				JOY_AXIS_LEFT_Y:
					return "Left stick ↑" if neg else "Left stick ↓"
				JOY_AXIS_RIGHT_X:
					return "Right stick ←" if neg else "Right stick →"
				JOY_AXIS_RIGHT_Y:
					return "Right stick ↑" if neg else "Right stick ↓"
		return ""
	if e is InputEventKey:
		var k := e as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		if k.physical_keycode != KEY_NONE and DisplayServer.get_name() != "headless":
			code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
		return _key_name(code)
	if e is InputEventMouseButton:
		return _MOUSE.get((e as InputEventMouseButton).button_index, "Mouse %d" % (e as InputEventMouseButton).button_index)
	return ""


static func _key_name(code: Key) -> String:
	match code:
		KEY_CTRL:
			return "Ctrl"
		KEY_SHIFT:
			return "Shift"
		KEY_ESCAPE:
			return "Esc"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
	return OS.get_keycode_string(code)
