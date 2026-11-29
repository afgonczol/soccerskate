class_name DebugHud
extends CanvasLayer
## Debug readout (F3): frame rate, tick, and the watched skater's state.

@export var skater: Skater

var _label: Label


func _ready() -> void:
	layer = 9
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 4)
	add_child(_label)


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
		lines.append("%s   air %.2fs   jumps %d" % [
			"GROUNDED" if skater.grounded else "AIR", skater.air_time, skater.jumps_used])
		lines.append("pos %s" % _fmt(skater.global_position))
	lines.append("F1 tuning  F3 debug  R reset")
	_label.text = "\n".join(lines)


func _fmt(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]
