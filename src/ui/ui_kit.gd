class_name UiKit
extends RefCounted
## Shared look and widgets for the menus: a dark theme with team-color
## accents and a clear focus ring (menus work with a gamepad's D-pad and A),
## and helpers that build labelled rows, sliders and buttons with menu
## sounds.

const ACCENT := Color(0.33, 0.86, 0.8)
const TEXT_DIM := Color(1, 1, 1, 0.65)
const PANEL_BG := Color(0.06, 0.07, 0.09, 0.94)

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 20
	var normal := _box(Color(0.13, 0.15, 0.19), Color(0, 0, 0, 0))
	var hover := _box(Color(0.17, 0.2, 0.25), Color(ACCENT, 0.45))
	var focus := _box(Color(0, 0, 0, 0), ACCENT, 3)
	var pressed := _box(Color(ACCENT.darkened(0.55)), ACCENT)
	var disabled := _box(Color(0.1, 0.11, 0.13), Color(0, 0, 0, 0))
	for type in [&"Button", &"OptionButton", &"CheckBox", &"CheckButton"]:
		t.set_stylebox(&"normal", type, normal)
		t.set_stylebox(&"hover", type, hover)
		t.set_stylebox(&"pressed", type, pressed)
		t.set_stylebox(&"hover_pressed", type, pressed)
		t.set_stylebox(&"focus", type, focus)
		t.set_stylebox(&"disabled", type, disabled)
		t.set_color(&"font_disabled_color", type, Color(1, 1, 1, 0.3))
		t.set_color(&"font_hover_color", type, Color.WHITE)
		t.set_color(&"font_focus_color", type, Color.WHITE)
	for type in [&"CheckBox", &"CheckButton"]:
		t.set_stylebox(&"pressed", type, normal)
		t.set_stylebox(&"hover_pressed", type, hover)
	var field := _box(Color(0.1, 0.11, 0.14), Color(1, 1, 1, 0.12))
	t.set_stylebox(&"normal", &"LineEdit", field)
	t.set_stylebox(&"focus", &"LineEdit", focus)
	var panel := _box(PANEL_BG, Color(1, 1, 1, 0.08))
	panel.content_margin_left = 28
	panel.content_margin_right = 28
	panel.content_margin_top = 22
	panel.content_margin_bottom = 22
	t.set_stylebox(&"panel", &"PanelContainer", panel)
	t.set_stylebox(&"slider", &"HSlider", _box(Color(1, 1, 1, 0.15), Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox(&"grabber_area", &"HSlider", _box(Color(ACCENT, 0.75), Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", _box(ACCENT, Color(0, 0, 0, 0), 0, 3))
	t.set_stylebox(&"focus", &"HSlider", _box(Color(0, 0, 0, 0), ACCENT, 2))
	t.set_stylebox(&"panel", &"TabContainer", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	_theme = t
	return t


static func _box(bg: Color, border: Color, border_w := 2, radius := 6) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w if border.a > 0.0 else 0)
	b.set_corner_radius_all(radius)
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 7
	b.content_margin_bottom = 7
	return b


## A label. With [param wrap_width] it wraps at that width.
static func label(parent: Node, text: String, size := 20, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT,
		wrap_width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if wrap_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wrap_width
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	parent.add_child(l)
	return l


static func heading(parent: Node, text: String) -> Label:
	var l := label(parent, text.to_upper(), 16, Color(ACCENT, 0.9))
	l.add_theme_constant_override(&"line_spacing", 0)
	return l


static func button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void:
		click(b)
		action.call())
	b.focus_entered.connect(func() -> void: _ui_sound(b, &"ui_move"))
	parent.add_child(b)
	return b


static func row(parent: Node, label_text := "", label_width := 200.0) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 12)
	parent.add_child(r)
	if label_text != "":
		var l := label(r, label_text, 18, TEXT_DIM)
		l.custom_minimum_size.x = label_width
	return r


static func slider(parent: Node, lo: float, hi: float, step: float, value: float, on_change: Callable,
		fmt := "%d%%", scale := 100.0) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(220, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(s)
	var readout := label(parent, fmt % (value * scale), 18)
	readout.custom_minimum_size.x = 64
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		readout.text = fmt % (v * scale)
		on_change.call(v))
	s.focus_entered.connect(func() -> void: _ui_sound(s, &"ui_move"))
	return s


static func check(parent: Node, text: String, on: bool, on_toggle: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(func(v: bool) -> void:
		click(c)
		on_toggle.call(v))
	c.focus_entered.connect(func() -> void: _ui_sound(c, &"ui_move"))
	parent.add_child(c)
	return c


## A row of mutually exclusive choices (like tabs) that a gamepad can step
## through; calls [param on_pick] with the chosen index.
static func choice(parent: Node, options: PackedStringArray, selected: int, on_pick: Callable) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	parent.add_child(box)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		b.toggled.connect(func(on: bool) -> void:
			if on:
				click(b)
				on_pick.call(i))
		b.focus_entered.connect(func() -> void: _ui_sound(b, &"ui_move"))
		box.add_child(b)
	return box


## Menu click sound from [param from]'s place in the tree.
static func click(from: Node) -> void:
	_ui_sound(from, &"ui_click")


static func _ui_sound(from: Node, id: StringName) -> void:
	if DisplayServer.get_name() == "headless" or from == null or not from.is_inside_tree():
		return
	Sfx.play_2d(from.get_tree().root, id, 0.0, 1.0, Sfx.BUS_UI)


## Gives keyboard/gamepad focus to the first focusable control under
## [param root] (deferred, after the menu is laid out).
static func focus_first(root: Node) -> void:
	var f := _first_focusable(root)
	if f:
		grab_later(f)


## Focuses [param c] once the menu is laid out, if it's still there by then
## (menus rebuild quickly when the connection state changes).
static func grab_later(c: Control) -> void:
	(func() -> void:
		if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
			c.grab_focus()).call_deferred()


static func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if c is Control and (c as Control).visible:
			var ctrl := c as Control
			if ctrl.focus_mode == Control.FOCUS_ALL and not (ctrl is BaseButton and (ctrl as BaseButton).disabled):
				return ctrl
			var inner := _first_focusable(c)
			if inner:
				return inner
	return null
