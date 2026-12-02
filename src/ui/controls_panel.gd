class_name ControlsPanel
extends VBoxContainer
## The controls screen: every action with its keyboard/mouse and gamepad
## buttons (read from the InputMap, so it always matches), and a short "how
## to play" on the boost loop. Click a binding (or pick it with A) and press
## a new key or button to rebind it; Settings saves it. Used by the title
## menu and the pause menu.

signal back

## [label, action or [actions], note]. Rows naming one action can be
## rebound; "+dir" adds the stick, "same" marks a repeat of an action
## listed above (shown, not rebindable there).
const ROWS := [
	["Skating", null],
	["Push", &"push", ""],
	["Brake / powerslide (+ steer)", &"brake", ""],
	["Steer left", &"steer_left", ""],
	["Steer right", &"steer_right", ""],
	["Jump (hold for higher)", &"jump", ""],
	["Boost", &"boost", ""],
	["Air", null],
	["Stick up: nose down", &"stick_up", ""],
	["Stick down: nose up", &"stick_down", ""],
	["Air roll (hold, then steer)", &"air_roll", ""],
	["Second jump (tap jump again)", &"jump", "same"],
	["Board whack (second jump + direction)", &"jump", "+dir"],
	["Tricks", null],
	["Flip trick (direction picks it)", &"flip", "+dir"],
	["Grab trick (hold; direction picks it)", &"grab", "+dir"],
	["Grind (hold near a rail, ledge or coping)", &"grind", ""],
	["Manual (hold grind as you land)", &"grind", "same"],
	["Soccer", null],
	["Kick (direction aims)", &"kick", ""],
	["Ball cam on/off", &"ball_cam", ""],
	["Look around", [&"cam_left"], ""],
	["Scoreboard (hold)", &"scoreboard", ""],
	["Pause", &"pause", ""],
	["Restart match / Freeskate: back to start", &"reset_skater", ""],
]

## The binding being changed: [action, pad, button], or empty.
var _listening: Array = []
var _status: Label

const TIPS := [
	"Boost only comes from tricks. Land a combo clean and it turns into boost.",
	"Tricks off a ramp, the bowl walls or a rail pay 4× what flat-ground jumps do.",
	"Chain tricks with grinds and manuals: the score is points × number of tricks.",
	"Land with the board flat and pointing where you're going. Landing mid-flip or still grabbing is a bail.",
	"Let go of the stick in the air and the board lines itself up for the landing.",
	"Kick the ball mid-combo for a Ball Touch: a big multiplier, and a style goal if it goes in.",
	"Boosting into someone at full speed knocks them down.",
]


func _ready() -> void:
	add_theme_constant_override(&"separation", 8)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(760, 520)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 4)
	scroll.add_child(list)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 18)
	grid.add_theme_constant_override(&"v_separation", 4)
	list.add_child(grid)
	for cell in ["", "KEYBOARD + MOUSE", "CONTROLLER"]:
		UiKit.label(grid, cell, 14, UiKit.TEXT_DIM)
	for r: Array in ROWS:
		if r[1] == null:
			UiKit.heading(grid, r[0])
			UiKit.label(grid, "", 14)
			UiKit.label(grid, "", 14)
			continue
		var name_label := UiKit.label(grid, r[0], 18)
		name_label.custom_minimum_size.x = 340
		var rebindable: bool = r[1] is StringName and r[2] != "same" and r[2] != "+dir" \
				and Settings.REBINDABLE.has(r[1])
		for pad in [false, true]:
			# Buttons for every cell, so rebindable and fixed ones line up.
			var b := Button.new()
			b.text = _binding_text(r[1], r[2], pad)
			b.flat = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_color_override(&"font_color", UiKit.ACCENT.lightened(0.35))
			b.add_theme_color_override(&"font_disabled_color", UiKit.ACCENT.lightened(0.35))
			b.add_theme_font_size_override(&"font_size", 18)
			if rebindable:
				b.tooltip_text = "Rebind"
				b.pressed.connect(_listen.bind(r[1], pad, b))
			else:
				b.disabled = true
				b.focus_mode = Control.FOCUS_NONE
				b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(b)

	_status = UiKit.label(list, "Pick a binding to change it.", 15, UiKit.TEXT_DIM)
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	list.add_child(gap)
	UiKit.heading(list, "How to play")
	for tip: String in TIPS:
		UiKit.label(list, "•  " + tip, 17, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 720.0)
	UiKit.label(list, "Gamepads use the Xbox layout. F11 toggles fullscreen.", 15, UiKit.TEXT_DIM)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 10)
	add_child(buttons)
	UiKit.button(buttons, "Back", func() -> void: back.emit())
	UiKit.button(buttons, "Default controls", func() -> void:
		Settings.reset_bindings()
		_rebuild())
	UiKit.focus_first(buttons)


func _rebuild() -> void:
	_listening = []
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_ready()


func _listen(action: StringName, pad: bool, button: Button) -> void:
	_listening = [action, pad, button]
	button.text = "press a button…" if pad else "press a key…"
	_status.text = ("Press a gamepad button, trigger or stick direction (Menu cancels)." if pad
			else "Press a key or mouse button (Esc cancels).")


## While listening, the next key, mouse button or gamepad input becomes the
## binding.
func _input(event: InputEvent) -> void:
	if _listening.is_empty() or not is_visible_in_tree():
		return
	var pad: bool = _listening[1]
	var bound: InputEvent = null
	if not pad:
		if event is InputEventKey and event.pressed and not event.echo:
			var k := event as InputEventKey
			if k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE:
				_cancel()
				return
			var e := InputEventKey.new()
			e.physical_keycode = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
			bound = e
		elif event is InputEventMouseButton and event.pressed:
			var e := InputEventMouseButton.new()
			e.button_index = (event as InputEventMouseButton).button_index
			bound = e
	else:
		if event is InputEventJoypadButton and event.pressed:
			var jb := event as InputEventJoypadButton
			if jb.button_index == JOY_BUTTON_START:
				_cancel()
				return
			var e := InputEventJoypadButton.new()
			e.button_index = jb.button_index
			bound = e
		elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
			var jm := event as InputEventJoypadMotion
			var e := InputEventJoypadMotion.new()
			e.axis = jm.axis
			e.axis_value = signf(jm.axis_value)
			bound = e
	if bound == null:
		return
	bound.device = -1
	get_viewport().set_input_as_handled()
	Settings.rebind(_listening[0], bound)
	_rebuild.call_deferred()


func _cancel() -> void:
	get_viewport().set_input_as_handled()
	_rebuild.call_deferred()


static func _binding_text(actions: Variant, note: String, pad: bool) -> String:
	var parts := PackedStringArray()
	var list: Array = actions if actions is Array else [actions]
	if list[0] == &"cam_left":
		return "Right stick" if pad else "—"
	for a: StringName in list:
		for n in InputGlyphs.names(a, pad):
			if not parts.has(n):
				parts.append(n)
	var text := " / ".join(parts) if not parts.is_empty() else "—"
	if note == "+dir":
		text += " + stick" if pad else " + direction"
	return text


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and _listening.is_empty() and event.is_action_pressed(&"ui_cancel"):
		back.emit()
		get_viewport().set_input_as_handled()
