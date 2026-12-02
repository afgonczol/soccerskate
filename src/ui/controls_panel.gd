class_name ControlsPanel
extends VBoxContainer
## The controls screen: every action with its keyboard/mouse and gamepad
## buttons (read from the InputMap, so it always matches), and a short "how
## to play" on the boost loop. Used by the title menu and the pause menu.

signal back

## [label, action or [actions], note]. A note replaces the bindings for
## combos that aren't a single action.
const ROWS := [
	["Skating", null],
	["Steer", [&"steer_left", &"steer_right"], ""],
	["Push", &"push", ""],
	["Brake / powerslide (+ steer)", &"brake", ""],
	["Jump (hold for higher)", &"jump", ""],
	["Boost", &"boost", ""],
	["Air", null],
	["Pitch and yaw", [&"stick_up", &"steer_left"], ""],
	["Air roll (hold, then steer)", &"air_roll", ""],
	["Second jump (tap jump again)", &"jump", ""],
	["Board whack (second jump + direction)", &"jump", "+dir"],
	["Tricks", null],
	["Flip trick (direction picks it)", &"flip", "+dir"],
	["Grab trick (hold; direction picks it)", &"grab", "+dir"],
	["Grind (hold near a rail, ledge or coping)", &"grind", ""],
	["Manual (hold grind as you land)", &"grind", ""],
	["Soccer", null],
	["Kick (direction aims)", &"kick", ""],
	["Ball cam on/off", &"ball_cam", ""],
	["Look around", [&"cam_left"], ""],
	["Scoreboard (hold)", &"scoreboard", ""],
	["Pause", &"pause", ""],
	["Restart match / Freeskate: back to start", &"reset_skater", ""],
]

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
		for pad in [false, true]:
			UiKit.label(grid, _binding_text(r[1], r[2], pad), 18, UiKit.ACCENT.lightened(0.35))

	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	list.add_child(gap)
	UiKit.heading(list, "How to play")
	for tip: String in TIPS:
		UiKit.label(list, "•  " + tip, 17, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT, 720.0)
	UiKit.label(list, "Gamepads use the Xbox layout. F11 toggles fullscreen.", 15, UiKit.TEXT_DIM)

	var buttons := HBoxContainer.new()
	add_child(buttons)
	UiKit.button(buttons, "Back", func() -> void: back.emit())
	UiKit.focus_first(buttons)


static func _binding_text(actions: Variant, note: String, pad: bool) -> String:
	var parts := PackedStringArray()
	var list: Array = actions if actions is Array else [actions]
	if list.size() == 2 and list[0] == &"steer_left" and list[1] == &"steer_right":
		return "Left stick" if pad else "A / D"
	if list[0] == &"stick_up":
		return "Left stick" if pad else "W A S D"
	if list[0] == &"cam_left":
		return "Right stick" if pad else "—"
	for a: StringName in list:
		for n in InputGlyphs.names(a, pad):
			if not parts.has(n):
				parts.append(n)
	var text := " / ".join(parts) if not parts.is_empty() else "—"
	if note == "+dir":
		text += " + stick" if pad else " + WASD"
	return text


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		back.emit()
		get_viewport().set_input_as_handled()
