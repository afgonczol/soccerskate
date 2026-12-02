class_name SettingsPanel
extends VBoxContainer
## The settings screen, built from Settings.DEFS: sliders for numbers,
## switches for on/off, grouped by section. Changes apply and save at once.
## Used by the title menu and the pause menu.

signal back

const LABEL_W := 230.0


func _ready() -> void:
	add_theme_constant_override(&"separation", 8)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(620, 520)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 6)
	scroll.add_child(list)
	var section := ""
	for key: String in Settings.DEFS:
		var d: Array = Settings.DEFS[key]
		if d[0] != section:
			section = d[0]
			if list.get_child_count() > 0:
				var gap := Control.new()
				gap.custom_minimum_size.y = 6
				list.add_child(gap)
			UiKit.heading(list, section)
		if d[2] is bool:
			var r := UiKit.row(list)
			var c := UiKit.check(r, d[1], Settings.get_value(key), func(v: bool) -> void: Settings.set_value(key, v))
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			var r := UiKit.row(list, d[1], LABEL_W)
			var pct: bool = d[4] <= 1.0
			UiKit.slider(r, d[3], d[4], d[5], Settings.get_value(key),
					func(v: float) -> void: Settings.set_value(key, v),
					"%d%%" if pct else ("%.1f m" if key in ["camera_distance", "camera_height"] else "%d"),
					100.0 if pct else 1.0)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 10)
	add_child(buttons)
	UiKit.button(buttons, "Back", func() -> void: back.emit())
	UiKit.button(buttons, "Reset to defaults", func() -> void:
		Settings.reset_all()
		_rebuild())
	UiKit.focus_first(self)


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_ready.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		back.emit()
		get_viewport().set_input_as_handled()
