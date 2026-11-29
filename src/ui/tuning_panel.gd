class_name TuningPanel
extends CanvasLayer
## Live tuning panel (F1). Shows a slider for every ranged number exported by
## the target resources and applies changes immediately, so feel can be
## tuned while playing. "Save" writes the values back to the resource file.

@export var targets: Array[Resource] = []

var _rows: Array[Dictionary] = []  # {resource, property, slider, spin}
var _status: Label


func _ready() -> void:
	layer = 10
	visible = false
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_tuning"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _build() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -460.0
	panel.offset_top = 8.0
	panel.offset_right = -8.0
	panel.offset_bottom = -8.0
	add_child(panel)

	var outer := VBoxContainer.new()
	panel.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)
	var title := Label.new()
	title.text = "Tuning (F1)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.focus_mode = Control.FOCUS_NONE
	save_btn.pressed.connect(_save)
	header.add_child(save_btn)
	var reset_btn := Button.new()
	reset_btn.text = "Defaults"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_reset_defaults)
	header.add_child(reset_btn)

	_status = Label.new()
	_status.modulate = Color(1, 1, 1, 0.7)
	outer.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for res in targets:
		if res == null:
			continue
		var res_title := Label.new()
		res_title.text = res.resource_path.get_file() if res.resource_path else str(res)
		res_title.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.4))
		list.add_child(res_title)
		for prop in res.get_property_list():
			if prop.usage & PROPERTY_USAGE_GROUP:
				var group := Label.new()
				group.text = "— %s" % prop.name
				group.modulate = Color(0.7, 0.9, 1.0)
				list.add_child(group)
			elif _is_tunable(prop):
				list.add_child(_make_row(res, prop))


func _is_tunable(prop: Dictionary) -> bool:
	return (prop.usage & PROPERTY_USAGE_EDITOR != 0
		and prop.hint == PROPERTY_HINT_RANGE
		and (prop.type == TYPE_FLOAT or prop.type == TYPE_INT))


func _make_row(res: Resource, prop: Dictionary) -> Control:
	var parts: PackedStringArray = prop.hint_string.split(",")
	var min_v := float(parts[0])
	var max_v := float(parts[1])
	var step := float(parts[2]) if parts.size() > 2 else (1.0 if prop.type == TYPE_INT else 0.01)

	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = prop.name
	label.custom_minimum_size.x = 170.0
	label.clip_text = true
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.custom_minimum_size.x = 90.0
	row.add_child(spin)

	var name: StringName = prop.name
	slider.value = res.get(name)
	spin.value = res.get(name)
	slider.value_changed.connect(func(v: float) -> void:
		_apply(res, name, v, prop.type)
		spin.set_value_no_signal(v))
	spin.value_changed.connect(func(v: float) -> void:
		_apply(res, name, v, prop.type)
		slider.set_value_no_signal(v))
	_rows.append({"resource": res, "property": name, "slider": slider, "spin": spin})
	return row


func _apply(res: Resource, property: StringName, value: float, type: int) -> void:
	res.set(property, int(value) if type == TYPE_INT else value)
	_status.text = "Unsaved changes"


func _refresh() -> void:
	for row in _rows:
		var v: float = row.resource.get(row.property)
		row.slider.set_value_no_signal(v)
		row.spin.set_value_no_signal(v)


func _reset_defaults() -> void:
	for res in targets:
		if res == null or res.get_script() == null:
			continue
		var fresh: Resource = res.get_script().new()
		for prop in res.get_property_list():
			if _is_tunable(prop):
				res.set(prop.name, fresh.get(prop.name))
	_refresh()
	_status.text = "Reset to defaults (not saved)"


func _save() -> void:
	var saved: PackedStringArray = []
	for res in targets:
		if res == null:
			continue
		var path := res.resource_path
		# res:// is only writable when running from the editor.
		if path.is_empty() or not OS.has_feature("editor"):
			path = "user://tuning/%s" % (path.get_file() if path else "tuning.tres")
			DirAccess.make_dir_recursive_absolute("user://tuning")
		var err := ResourceSaver.save(res, path)
		saved.append("%s (%s)" % [path, "ok" if err == OK else error_string(err)])
	_status.text = "Saved: " + ", ".join(saved)
