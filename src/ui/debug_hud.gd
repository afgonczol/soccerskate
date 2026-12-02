class_name DebugHud
extends CanvasLayer
## Debug readout (F3): frame rate, tick, and the watched skater's state.
## Hidden at start; a short key hint shows instead and fades out.

@export var skater: Skater

var _label: Label
var _hint: Label


func _ready() -> void:
	layer = 9
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 4)
	add_child(_label)
	visible = false

	# The hint lives on its own layer so it shows while the readout is hidden.
	var hint_layer := CanvasLayer.new()
	hint_layer.layer = layer
	add_sibling.call_deferred(hint_layer)
	_hint = Label.new()
	_hint.text = "Esc menu   Tab scoreboard   C ball cam   F4 split-screen   F1 tuning   F3 debug"
	_hint.position = Vector2(16, 12)
	_hint.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.85))
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 4)
	hint_layer.add_child(_hint)
	var fade := _hint.create_tween()
	fade.tween_interval(6.0)
	fade.tween_property(_hint, ^"modulate:a", 0.0, 1.5)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines: PackedStringArray = [
		"FPS %d   tick %d" % [Engine.get_frames_per_second(), NetworkTime.tick],
	]
	if skater != null:
		var v := skater.velocity
		lines.append("speed %5.1f m/s   (fwd %5.1f, vert %5.1f)" % [v.length(), skater.forward_speed(), v.y])
		lines.append("boost %5.1f" % skater.boost)
		if skater.grounded:
			lines.append("GROUNDED on %s" % Surface.Kind.keys()[skater.surface_kind])
		else:
			lines.append("AIR %.2fs   %s launch   jumps %d   spin %s" % [
				skater.air_time, Surface.Kind.keys()[skater.launch_kind], skater.jumps_used, _fmt(skater.ang_vel)])
		lines.append("last landing: %s (%d)" % ["clean" if skater.last_landing_clean else "BAILED", skater.landings])
		if skater.is_grinding():
			lines.append("GRINDING rail %d at %.1f m" % [skater.grind_rail, skater.grind_s])
		if skater.hold_trick >= 0:
			lines.append("balance %+.2f" % skater.balance)
		lines.append("air rotation %s   combo %d tricks   banked %d   bailed %d" % [
			_fmt(skater.seg_rot * (180.0 / PI)), skater.combo_keys.size(), skater.banks, skater.bails])
		lines.append("pos %s" % _fmt(skater.global_position))
	lines.append("Esc menu  Tab scoreboard  C ball cam  F4 split-screen  F1 tuning  F3 debug  R restart")
	_label.text = "\n".join(lines)


func _fmt(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]
