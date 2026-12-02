class_name ComboHud
extends CanvasLayer
## Combo display (docs/DESIGN.md §9): the trick chain, score × trick count,
## whether this air is a ramp or flat launch, the balance meter during
## grinds and manuals, and a banner when a combo lands (boost earned) or is
## lost to a bail. Reads the skater only.

@export var skater: Skater
@export var team_color: Color = Palette.TEAM_A
## Distance of the combo block's baseline from the bottom of the screen.
@export var bottom_margin: float = 190.0

const BAIL_COLOR := Color(1.0, 0.33, 0.28)
const FLAT_COLOR := Color(1.0, 0.72, 0.35)
const MAX_NAMES := 6
const BANNER_TIME := 1.6

var _canvas: Control
var _prev_banks := 0
var _prev_bails := 0
## Last combo shown, kept briefly after it ends so the banner has context.
var _last_names := PackedStringArray()
var _banner_text := ""
var _banner_sub := ""
var _banner_color := Color.WHITE
var _banner_age := INF
var _score_pop := 0.0
var _prev_count := 0


func _ready() -> void:
	layer = 5
	if skater:
		team_color = Palette.team_color(skater.team)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	if skater:
		_prev_banks = skater.banks
		_prev_bails = skater.bails


func _process(delta: float) -> void:
	if skater == null:
		return
	if skater.banks != _prev_banks:
		_prev_banks = skater.banks
		_banner_text = "+%d BOOST" % roundi(skater.last_bank_boost)
		_banner_sub = "LANDED  %s" % _thousands(skater.last_bank_score)
		_banner_color = team_color.lightened(0.25)
		_banner_age = 0.0
	if skater.bails != _prev_bails:
		_prev_bails = skater.bails
		_banner_text = "BAILED"
		_banner_sub = ""
		_banner_color = BAIL_COLOR
		_banner_age = 0.0
	_banner_age += delta
	_score_pop = maxf(_score_pop - delta * 4.0, 0.0)
	_canvas.queue_redraw()


func _draw_hud() -> void:
	var vp := _canvas.get_viewport_rect().size
	var font := ThemeDB.fallback_font
	var cx := vp.x * 0.5
	var y := vp.y - bottom_margin
	var s := skater

	var view := TrickSystem.preview(s)
	var count: int = view.count
	if count > _prev_count:
		_score_pop = 1.0
	_prev_count = count
	if count > 0:
		_last_names = view.names
		# Trick chain, newest last; older ones fall off the front.
		var names: PackedStringArray = view.names
		var shown := names.slice(maxi(names.size() - MAX_NAMES, 0))
		var chain := " + ".join(shown)
		if names.size() > MAX_NAMES:
			chain = "… + " + chain
		_text_centered(font, chain, Vector2(cx, y - 52), 24, Color.WHITE)
		var size := int(44 + 8 * _score_pop)
		var score := "%s  ×  %d" % [_thousands(view.score / count), count]
		_text_centered(font, score, Vector2(cx, y), size, team_color.lightened(0.3 + 0.4 * _score_pop))

	# Launch chip while airborne or in a combo.
	if (not s.grounded and not s.frozen) or count > 0:
		var ramp := s.launch_kind == Surface.Kind.RAMP or s.is_grinding()
		var label := "RAMP" if ramp else "FLAT  %d%%" % roundi(s.tuning.flat_trick_value * 100.0)
		var col := team_color if ramp else FLAT_COLOR
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 22.0
		var rect := Rect2(cx - w * 0.5, y + 14, w, 26)
		_canvas.draw_rect(rect, Color(0.03, 0.04, 0.06, 0.55))
		_canvas.draw_rect(rect, col, false, 2.0)
		_text_centered(font, label, Vector2(cx, y + 33), 16, col)

	if s.hold_trick >= 0:
		_draw_balance(Vector2(cx, y - 100), s.balance, s.is_manualing())

	if _banner_age < BANNER_TIME:
		var a := clampf((BANNER_TIME - _banner_age) / 0.4, 0.0, 1.0)
		var rise := 18.0 * _banner_age
		var pop := 1.0 + 0.25 * maxf(1.0 - _banner_age * 6.0, 0.0)
		_text_centered(font, _banner_text, Vector2(cx, vp.y * 0.36 - rise), int(58 * pop), Color(_banner_color, a))
		if _banner_sub != "":
			_text_centered(font, _banner_sub, Vector2(cx, vp.y * 0.36 + 34 - rise), 22, Color(1, 1, 1, a * 0.85))


## Horizontal meter for grinds, vertical for manuals; the needle is the
## balance, red near either end.
func _draw_balance(center: Vector2, balance: float, vertical: bool) -> void:
	var length := 260.0
	var thick := 12.0
	var b := clampf(balance, -1.0, 1.0)
	var danger := absf(b)
	var col := Color.WHITE.lerp(BAIL_COLOR, smoothstep(0.4, 0.9, danger))
	if vertical:
		center += Vector2(170, 40)
		var rect := Rect2(center.x - thick * 0.5, center.y - length * 0.5, thick, length)
		_canvas.draw_rect(rect.grow(3), Color(0.03, 0.04, 0.06, 0.55))
		_canvas.draw_rect(Rect2(rect.position.x, center.y - 3, thick, 6), Color(1, 1, 1, 0.35))
		var ny := center.y - b * length * 0.5
		_canvas.draw_rect(Rect2(center.x - thick, ny - 4, thick * 2, 8), col)
	else:
		var rect := Rect2(center.x - length * 0.5, center.y - thick * 0.5, length, thick)
		_canvas.draw_rect(rect.grow(3), Color(0.03, 0.04, 0.06, 0.55))
		_canvas.draw_rect(Rect2(center.x - 3, rect.position.y, 6, thick), Color(1, 1, 1, 0.35))
		var nx := center.x + b * length * 0.5
		_canvas.draw_rect(Rect2(nx - 4, center.y - thick, 8, thick * 2), col)


func _text_centered(font: Font, text: String, pos: Vector2, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * 0.5, 0)
	_canvas.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, color.a * 0.6))
	_canvas.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func _thousands(v: float) -> String:
	var n := str(roundi(v))
	var out := ""
	while n.length() > 3:
		out = "," + n.right(3) + out
		n = n.left(n.length() - 3)
	return n + out
