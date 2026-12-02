class_name WorldMarkers
extends CanvasLayer
## Markers drawn over one player's view: name tags above the other skaters
## (teammates also show their boost, to see who should go farm tricks), and
## an arrow at the screen edge toward the ball when it's out of view, with
## its distance. Both can be turned off in the settings. Presentation only.

## The skater this view follows (gets no tag).
@export var viewer: Skater
@export var soccer: SoccerMatch

const TAG_HEIGHT := 2.5
const EDGE_MARGIN := 64.0

var _canvas: Control


func _ready() -> void:
	layer = 4
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_markers)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_markers() -> void:
	var cam := _canvas.get_viewport().get_camera_3d()
	if cam == null or soccer == null:
		return
	var font := ThemeDB.fallback_font
	var vp := _canvas.get_viewport_rect().size
	if vp.x < 320.0 or vp.y < 240.0:
		return  # Headless or minimized.
	var scale := clampf(vp.y / 900.0, 0.6, 1.0)
	if Settings.get_value("show_name_tags"):
		for s in soccer.skaters:
			if s != viewer and is_instance_valid(s):
				_name_tag(cam, font, s, scale)
	if Settings.get_value("show_ball_marker"):
		_ball_arrow(cam, font, vp, scale)


func _name_tag(cam: Camera3D, font: Font, s: Skater, scale: float) -> void:
	var p := s.global_position + Vector3.UP * TAG_HEIGHT
	if cam.is_position_behind(p):
		return
	var dist := cam.global_position.distance_to(p)
	var fade := clampf(1.0 - (dist - 90.0) / 60.0, 0.0, 1.0)
	if fade <= 0.0:
		return
	var at := cam.unproject_position(p)
	var size := int(clampf(26.0 - dist * 0.12, 14.0, 22.0) * scale)
	var col := Palette.team_color(s.team).lightened(0.35)
	var label := s.display_name if s.display_name != "" else String(s.name)
	if s.is_knocked_down():
		label += "  ✕"
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := at - Vector2(w * 0.5, 0)
	_canvas.draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.55 * fade))
	_canvas.draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, fade))
	if viewer and s.team == viewer.team:
		# Teammate's boost: a thin bar under the name.
		var bw := 54.0 * scale
		var r := Rect2(at.x - bw * 0.5, at.y + 6.0 * scale, bw, 5.0 * scale)
		_canvas.draw_rect(r.grow(1.5), Color(0, 0, 0, 0.5 * fade))
		var frac := clampf(s.boost / 100.0, 0.0, 1.0)
		var bar := Color(1, 0.4, 0.3) if s.boost < 20.0 else col
		_canvas.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), Color(bar, fade))


func _ball_arrow(cam: Camera3D, font: Font, vp: Vector2, scale: float) -> void:
	var ball := soccer.ball
	if ball == null or not is_instance_valid(ball) or ball.exploded:
		return
	var bp := ball.global_position
	var inner := Rect2(Vector2.ZERO, vp).grow(-EDGE_MARGIN * scale)
	if not cam.is_position_behind(bp) and inner.has_point(cam.unproject_position(bp)):
		return  # On screen: no marker needed.
	# Direction on screen, from the camera's point of view (works behind it
	# too: right is right, up is up).
	var local := cam.global_transform.affine_inverse() * bp
	var dir := Vector2(local.x, -local.y)
	if dir.length() < 0.001:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var center := vp * 0.5
	var half := vp * 0.5 - Vector2.ONE * EDGE_MARGIN * scale
	var t := minf(half.x / maxf(absf(dir.x), 1e-4), half.y / maxf(absf(dir.y), 1e-4))
	var at := center + dir * t
	var r := 20.0 * scale
	var tip := at + dir * (r + 14.0 * scale)
	var side := Vector2(-dir.y, dir.x) * 11.0 * scale
	var base := at + dir * (r + 1.0)
	_canvas.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color(1, 1, 1, 0.9))
	_canvas.draw_circle(at, r + 3.0 * scale, Color(0, 0, 0, 0.45))
	_canvas.draw_circle(at, r, Color(1, 1, 1, 0.92))
	_canvas.draw_circle(at, r * 0.42, Color(0.1, 0.1, 0.12, 0.9))
	var dist := "%d m" % roundi(cam.global_position.distance_to(bp))
	var size := int(16 * scale)
	var w := font.get_string_size(dist, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var label_at := at - dir * (r + 16.0 * scale) + Vector2(-w * 0.5, size * 0.35)
	_canvas.draw_string_outline(font, label_at, dist, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.6))
	_canvas.draw_string(font, label_at, dist, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
