class_name HintHud
extends CanvasLayer
## Button hints for new players, in the bottom-left corner: what you can do
## right now with the button for your current device. Near a rail: hold
## grind. In the air: flip and grab. Ball in reach: kick. Grinding or
## manualing: which way balances. Low on boost: where boost comes from.
## Each hint retires once you've done the thing a few times. Off in the
## settings ("Button hints").

@export var skater: Skater
@export var soccer: SoccerMatch

## Times each action has to be done before its hint stops showing.
const RETIRE := {"grind": 3, "trick": 6, "kick": 4, "balance": 2, "boost": 3, "ballcam": 1}

var _canvas: Control
var _done := {}
var _text := ""
var _alpha := 0.0
var _low_boost_time := 0.0
var _boost_hint_left := 0.0
var _match_time := 0.0
var _prev := {}


func _ready() -> void:
	layer = 5
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hint)
	add_child(_canvas)
	if skater:
		_snapshot()


func _snapshot() -> void:
	var s := skater
	_prev = {"grinding": s.is_grinding(), "flip": s.flip_trick, "grab": s.grab_trick,
		"kick_cd": s.kick_cooldown, "hold": s.hold_trick, "ball_cam": s.input.ball_cam}


func _process(delta: float) -> void:
	if skater == null or not is_instance_valid(skater):
		return
	_count_done()
	_snapshot()
	var want := _pick(delta) if Settings.get_value("show_hints") else ""
	if want != "":
		_text = want
	_alpha = move_toward(_alpha, 1.0 if want != "" else 0.0, delta * (6.0 if want != "" else 3.0))
	_canvas.queue_redraw()


func _count_done() -> void:
	var s := skater
	if s.is_grinding() and not _prev.grinding:
		_bump("grind")
	if (s.flip_trick >= 0 and _prev.flip < 0) or (s.grab_trick >= 0 and _prev.grab < 0):
		_bump("trick")
	if s.kick_cooldown > _prev.kick_cd + 0.05:
		_bump("kick")
	if s.hold_trick >= 0 and _prev.hold < 0:
		_bump("balance")
	if s.input.ball_cam != _prev.ball_cam:
		_bump("ballcam")


func _bump(what: String) -> void:
	_done[what] = _done.get(what, 0) + 1


func _retired(what: String) -> bool:
	return _done.get(what, 0) >= RETIRE[what]


## The hint for right now, or "". Keys go in [brackets].
func _pick(delta: float) -> String:
	var s := skater
	var pad: bool = Settings.pad_for(s.input)
	if s.frozen or s.is_knocked_down():
		return ""
	_match_time += delta
	if s.hold_trick >= 0 and not _retired("balance"):
		if s.is_manualing():
			return "Balance the manual: push [%s] / [%s] against the lean" % [_key(&"stick_up", pad, "Up"), _key(&"stick_down", pad, "Down")]
		return "Balance the grind: push [%s] / [%s] against the lean" % [_key(&"steer_left", pad, "Left"), _key(&"steer_right", pad, "Right")]
	if not s.is_grinding() and not _retired("grind") and _near_rail(s):
		return "Hold [%s] to grind" % InputGlyphs.first(&"grind", pad)
	if not s.grounded and not s.is_grinding() and s.air_time > 0.2 and s.flip_trick < 0 and s.grab_trick < 0 \
			and not _retired("trick"):
		return "[%s] flip    hold [%s] grab    + a direction for other tricks" % [
			InputGlyphs.first(&"flip", pad), InputGlyphs.first(&"grab", pad)]
	if not _retired("kick") and _ball_in_reach(s):
		return "[%s] kick" % InputGlyphs.first(&"kick", pad)
	# Low on boost for a while: say where it comes from, a few times.
	if s.boost < 12.0 and soccer and not soccer.unlimited_boost:
		_low_boost_time += delta
	else:
		_low_boost_time = 0.0
	if _low_boost_time > 5.0 and not _retired("boost"):
		_low_boost_time = 0.0
		_boost_hint_left = 5.0
		_bump("boost")
	if _boost_hint_left > 0.0:
		_boost_hint_left -= delta
		return "Low on boost: land tricks off ramps, rails and the bowl walls to earn more"
	if _match_time > 25.0 and _match_time < 32.0 and not _retired("ballcam") and soccer and soccer.ball:
		return "[%s] ball cam keeps the ball in view" % InputGlyphs.first(&"ball_cam", pad)
	return ""


func _key(action: StringName, pad: bool, pad_word: String) -> String:
	return ("Stick " + pad_word.to_lower()) if pad else InputGlyphs.first(action, false)


func _near_rail(s: Skater) -> bool:
	var t := s.tuning
	if s.grind_cooldown > 0.0 or s.velocity.length() < t.grind_min_speed:
		return false
	var pos := s.global_position
	for r in GrindRail.all(s):
		var rail := r as GrindRail
		var u := rail.closest_offset(pos)
		var p := rail.point_at(u)
		if pos.distance_to(p) < t.grind_snap_radius * 2.0 and pos.y > p.y - t.grind_snap_below \
				and absf(s.velocity.dot(rail.tangent_at(u))) >= t.grind_min_speed:
			return true
	return false


func _ball_in_reach(s: Skater) -> bool:
	var ball := soccer.ball if soccer else null
	if ball == null or not is_instance_valid(ball) or ball.frozen or s.kick_cooldown > 0.0:
		return false
	var gap := ball.global_position.distance_to(s.body_center()) - ball.radius() - s.tuning.body_radius
	return gap < ball.tuning.kick_reach + 1.0


func _draw_hint() -> void:
	if _alpha <= 0.01 or _text == "":
		return
	var font := ThemeDB.fallback_font
	var vp := _canvas.get_viewport_rect().size
	var scale := clampf(vp.y / 900.0, 0.65, 1.0)
	var size := int(20 * scale)
	var x := 40.0 * scale
	var y := vp.y - 56.0 * scale
	# Split "[key]" tokens out to draw them as keycaps.
	var parts := _text.replace("]", "[").split("[")
	var total := 0.0
	for i in parts.size():
		total += font.get_string_size(parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + (16.0 if i % 2 == 1 else 0.0)
	_canvas.draw_rect(Rect2(x - 14, y - size - 10, total + 28, size + 24), Color(0.03, 0.04, 0.06, 0.6 * _alpha))
	for i in parts.size():
		var w := font.get_string_size(parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if i % 2 == 1:
			var cap := Rect2(x, y - size - 2, w + 12, size + 10)
			_canvas.draw_rect(cap, Color(1, 1, 1, 0.92 * _alpha))
			_canvas.draw_string(font, Vector2(x + 6, y), parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.05, 0.06, 0.08, _alpha))
			x += w + 16
		else:
			_canvas.draw_string(font, Vector2(x, y), parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, _alpha))
			x += w
