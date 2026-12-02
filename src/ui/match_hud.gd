class_name MatchHud
extends CanvasLayer
## Scoreboard and match calls (docs/DESIGN.md §9): score and clock at the
## top, the kickoff countdown, GOAL banners with who scored and assisted,
## and the final result. In Freeskate the clock reads FREESKATE. Reads the
## match only.

@export var soccer: SoccerMatch
## Online: score and goals come from here, confirmed by the host (see
## MatchEvents). Unset offline.
@export var events: MatchEvents
## Shown under the final result.
@export var rematch_hint: String = "R: rematch    Esc: menu"

var _canvas: Control
var _prev_goals := 0
var _prev_phase := -1
var _goal_age := INF
var _go_age := INF


func _ready() -> void:
	layer = 6
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	if soccer:
		_prev_goals = _goals()


func _process(delta: float) -> void:
	if soccer == null:
		return
	if _goals() != _prev_goals:
		if _goals() > _prev_goals:
			_goal_age = 0.0
		_prev_goals = _goals()
	if soccer.phase == SoccerMatch.Phase.PLAYING and _prev_phase == SoccerMatch.Phase.KICKOFF:
		_go_age = 0.0
	_prev_phase = soccer.phase
	_goal_age += delta
	_go_age += delta
	_canvas.queue_redraw()


func _goals() -> int:
	return events.goals if events else soccer.goals


func _draw_hud() -> void:
	var m := soccer
	var score := events.score if events else m.score
	var goal_team := events.last_goal_team if events else m.last_goal_team
	var goal_style := events.last_goal_style if events else m.last_goal_style
	var scorer := events.last_goal_scorer if events else m.last_goal_scorer
	var assist := events.last_goal_assist if events else m.last_goal_assist
	var vp := _canvas.get_viewport_rect().size
	var font := ThemeDB.fallback_font
	var cx := vp.x * 0.5
	var scale := clampf(vp.y / 900.0, 0.6, 1.0)

	# Scoreboard: [A] clock [B].
	var h := 54.0 * scale
	var top := 14.0 * scale
	var clock_w := 130.0 * scale
	var score_w := 74.0 * scale
	var clock_rect := Rect2(cx - clock_w * 0.5, top, clock_w, h)
	_canvas.draw_rect(clock_rect, Color(0.03, 0.04, 0.06, 0.75))
	if m.free_play:
		_text(font, "FREESKATE", Vector2(cx, top + h * 0.66), int(21 * scale), Color.WHITE)
		_text(font, "%s: trick list" % InputGlyphs.first(&"scoreboard", Settings.using_pad), Vector2(cx, top + h + 20 * scale),
				int(15 * scale), Color(1, 1, 1, 0.7))
	else:
		_text(font, m.clock_text(), Vector2(cx, top + h * 0.72), int(34 * scale), Color.WHITE)
	if m.overtime:
		_text(font, "OVERTIME", Vector2(cx, top + h + 20 * scale), int(16 * scale), Color(1, 0.85, 0.4))
	for team in 2:
		var col := Palette.team_color(team)
		var x := cx - clock_w * 0.5 - score_w if team == 0 else cx + clock_w * 0.5
		var r := Rect2(x, top, score_w, h)
		_canvas.draw_rect(r, Color(col.darkened(0.35), 0.9))
		_canvas.draw_rect(Rect2(x, top + h - 5 * scale, score_w, 5 * scale), col.lightened(0.2))
		var goals := score.x if team == 0 else score.y
		_text(font, str(goals), Vector2(x + score_w * 0.5, top + h * 0.74), int(38 * scale), Color.WHITE)

	var mid := Vector2(cx, vp.y * 0.42)
	match m.phase:
		SoccerMatch.Phase.KICKOFF:
			var n := int(ceil(m.phase_left))
			if n > 0:
				var frac := m.phase_left - floorf(m.phase_left)
				_text(font, str(n), mid, int((110 + 40 * frac) * scale), Color(1, 1, 1, 0.5 + 0.5 * frac))
		SoccerMatch.Phase.ENDED:
			var winner := 0 if score.x > score.y else 1
			_text(font, "FULL TIME", mid - Vector2(0, 50 * scale), int(36 * scale), Color.WHITE)
			_text(font, "%s WINS  %d – %d" % ["TEAM A" if winner == 0 else "TEAM B", score.x, score.y], mid + Vector2(0, 20 * scale),
					int(64 * scale), Palette.team_color(winner).lightened(0.25))
			_text(font, rematch_hint, mid + Vector2(0, 70 * scale), int(20 * scale), Color(1, 1, 1, 0.8))
	if _go_age < 0.8 and m.phase == SoccerMatch.Phase.PLAYING:
		var a := 1.0 - _go_age / 0.8
		_text(font, "GO!", mid, int((120 + 60 * _go_age) * scale), Color(1, 1, 1, a))
	if _goal_age < m.celebration_time and goal_team >= 0:
		var a := clampf((m.celebration_time - _goal_age) / 0.5, 0.0, 1.0)
		var pop := 1.0 + 0.35 * maxf(1.0 - _goal_age * 5.0, 0.0)
		var col := Palette.team_color(goal_team).lightened(0.3)
		_text(font, "STYLE GOAL!" if goal_style else "GOAL!", mid, int(96 * pop * scale), Color(col, a))
		var by := _name_of(scorer, goal_team)
		var line := ("%s scored" % by) if by != "" else ("TEAM A" if goal_team == 0 else "TEAM B")
		var helper := _name_of(assist, goal_team)
		if helper != "":
			line += "    assist %s" % helper
		_text(font, line, mid + Vector2(0, 46 * scale), int(26 * scale), Color(1, 1, 1, a * 0.9))


## The name of skater [param index] if they're on [param team] (an own
## goal names nobody), or "".
func _name_of(index: int, team: int) -> String:
	if index < 0 or index >= soccer.skaters.size():
		return ""
	var s := soccer.skaters[index]
	if not is_instance_valid(s) or s.team != team:
		return ""
	return s.display_name if s.display_name != "" else String(s.name)


func _text(font: Font, text: String, pos: Vector2, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * 0.5, 0)
	_canvas.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(int(size / 9.0), 3),
			Color(0, 0, 0, color.a * 0.6))
	_canvas.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
