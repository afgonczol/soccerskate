class_name BoostMeter
extends CanvasLayer
## Boost gauge (docs/DESIGN.md §5, §9): a ring in the bottom-right corner
## that fills to 100 in the skater's team color, with a second glowing ring
## for overcharge above 100 and the exact number in the middle.

@export var skater: Skater
@export var team_color: Color = Palette.TEAM_A
@export var radius: float = 74.0
@export var margin: Vector2 = Vector2(48, 48)

var _gauge: Control
var _shown := 0.0


func _ready() -> void:
	layer = 5
	if skater:
		team_color = Palette.team_color(skater.team)
	_gauge = Control.new()
	_gauge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)


func _process(delta: float) -> void:
	if skater == null:
		return
	_shown = lerpf(_shown, skater.boost, 1.0 - exp(-14.0 * delta))
	_gauge.queue_redraw()


func _draw_gauge() -> void:
	var vp := _gauge.get_viewport_rect().size
	# Smaller in the short split-screen views, like the scoreboard.
	var k := clampf(vp.y / 900.0, 0.75, 1.0)
	var radius := self.radius * k
	var c := vp - margin * k - Vector2(radius, radius) - _gauge.global_position
	var ring := radius * 0.16
	var start := PI * 0.5 + 0.35
	var sweep := TAU - 0.7
	var frac := clampf(_shown / 100.0, 0.0, 1.0)
	var over := clampf((_shown - 100.0) / 100.0, 0.0, 1.0)

	_gauge.draw_circle(c, radius + ring * 0.9, Color(0.03, 0.04, 0.06, 0.55))
	_gauge.draw_arc(c, radius - ring * 0.5, start, start + sweep, 64, Color(1, 1, 1, 0.12), ring, true)
	if frac > 0.001:
		var col := team_color.lightened(0.15)
		if _shown < 20.0:
			col = col.lerp(Color(1, 0.35, 0.3), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
		_gauge.draw_arc(c, radius - ring * 0.5, start, start + sweep * frac, 64, col, ring, true)
		# Bright cap at the end of the fill.
		var tip := c + Vector2.from_angle(start + sweep * frac) * (radius - ring * 0.5)
		_gauge.draw_circle(tip, ring * 0.5, col.lightened(0.5))
	if over > 0.001:
		var glow := Color(1.0, 0.92, 0.55)
		_gauge.draw_arc(c, radius + ring * 0.35, start, start + sweep * over, 64, Color(glow, 0.35), ring * 0.9, true)
		_gauge.draw_arc(c, radius + ring * 0.35, start, start + sweep * over, 64, glow, ring * 0.35, true)

	var font := ThemeDB.fallback_font
	var text := str(int(roundf(_shown)))
	var size := int(54 * k)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := c + Vector2(-w * 0.5, size * 0.3)
	_gauge.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.6))
	_gauge.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
	var label := "BOOST"
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * k)).x
	_gauge.draw_string(font, c + Vector2(-lw * 0.5, size * 0.3 + 22 * k), label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * k),
			Color(1, 1, 1, 0.7))
