class_name Scoreboard
extends CanvasLayer
## Hold Tab / View for the scoreboard (docs/DESIGN.md §9): every player's
## goals, assists, saves and shots, and the trick side of the game: combos
## landed, best combo and boost earned from tricks. It also comes up at
## full time, with the MVP.
##
## In Freeskate the same button shows the trick list instead: every trick,
## how to do it, and a check for each one landed this session.

@export var soccer: SoccerMatch
## The skater this view follows (highlighted; its tricks fill the list).
@export var viewer: Skater

const COLUMNS := [
	["GOALS", MatchStats.GOALS], ["ASSISTS", MatchStats.ASSISTS], ["SAVES", MatchStats.SAVES],
	["SHOTS", MatchStats.SHOTS], ["COMBOS", MatchStats.COMBOS], ["BEST COMBO", MatchStats.BEST_COMBO],
	["TRICK BOOST", MatchStats.BOOST_EARNED],
]
## Rotation tricks for the list, with how to do them.
const ROTATION_TRICKS := [
	["FS 180", "Spin a half turn in the air (stick left/right)"],
	["BS 180", "The other way"],
	["FS 360", "A full spin"],
	["BS 360", "A full spin the other way"],
	["Backflip", "Pull back through a full turn"],
	["Frontflip", "Push forward through a full turn"],
	["Rocket Roll", "Air roll through a full turn"],
	["Ball Touch", "Kick the ball mid-combo"],
]

var _root: CenterContainer
var _panel: PanelContainer
var _refresh := 0.0
var _shown_key := ""
## Trick names this viewer has landed in a combo (Freeskate list).
var _landed := {}
var _live_names := PackedStringArray()
var _prev_banks := -1


func _ready() -> void:
	layer = 7
	# Follows the button even over a paused game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = CenterContainer.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.theme = UiKit.theme()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)
	if viewer:
		_prev_banks = viewer.banks


func _process(delta: float) -> void:
	if soccer == null:
		return
	_track_tricks()
	var ended := soccer.phase == SoccerMatch.Phase.ENDED and not soccer.free_play
	var want := Input.is_action_pressed(&"scoreboard") or ended
	_root.visible = want
	if not want:
		return
	# Full time sits under the result banner.
	_root.offset_top = _root.get_viewport_rect().size.y * 0.3 if ended else 0.0
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	var key := ("list" if soccer.free_play else "board") + str(soccer.stats) + str(_landed.size()) + str(ended)
	if key == _shown_key:
		return
	_shown_key = key
	for c in _panel.get_children():
		c.queue_free()
	if soccer.free_play:
		_build_trick_list()
	else:
		_build_board(ended)


# --- Scoreboard -------------------------------------------------------------

func _build_board(ended: bool) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	_panel.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2 + COLUMNS.size()
	grid.add_theme_constant_override(&"h_separation", 22)
	grid.add_theme_constant_override(&"v_separation", 4)
	box.add_child(grid)
	var mvp := _mvp() if ended else -1
	var score := soccer.score
	for team in 2:
		var head := UiKit.label(grid, "TEAM %s   %d" % ["A" if team == 0 else "B", score.x if team == 0 else score.y], 20,
				Palette.team_color(team).lightened(0.3))
		head.custom_minimum_size.x = 240
		UiKit.label(grid, "SCORE", 13, UiKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		for c: Array in COLUMNS:
			UiKit.label(grid, c[0], 13, UiKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in _team_order(team):
			var s := soccer.skaters[i]
			var me := s == viewer
			var col := Color.WHITE if not me else Palette.team_color(team).lightened(0.55)
			var who := s.display_name if s.display_name != "" else String(s.name)
			if i == mvp:
				who = "★ " + who + "   MVP"
			UiKit.label(grid, who, 19, Color(1, 0.88, 0.45) if i == mvp else col)
			UiKit.label(grid, str(roundi(MatchStats.score(soccer.stats, i))), 19, col, HORIZONTAL_ALIGNMENT_RIGHT)
			for c: Array in COLUMNS:
				var v := MatchStats.value(soccer.stats, i, c[1])
				UiKit.label(grid, ComboHud._thousands(v), 19, col, HORIZONTAL_ALIGNMENT_RIGHT)
		if team == 0:
			for k in grid.columns:
				var gap := Control.new()
				gap.custom_minimum_size.y = 10
				grid.add_child(gap)


## Skater indices on [param team], best score first.
func _team_order(team: int) -> Array[int]:
	var out: Array[int] = []
	for i in soccer.skaters.size():
		if soccer.skaters[i].team == team:
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return MatchStats.score(soccer.stats, a) > MatchStats.score(soccer.stats, b))
	return out


## The winning team's top scorer.
func _mvp() -> int:
	var winner := 0 if soccer.score.x > soccer.score.y else 1
	var order := _team_order(winner)
	return order[0] if not order.is_empty() else -1


# --- Freeskate trick list ----------------------------------------------------

func _track_tricks() -> void:
	if viewer == null or not soccer.free_play:
		return
	if viewer.in_combo() or not viewer.combo_keys.is_empty():
		_live_names = TrickSystem.preview(viewer).names
	if viewer.banks != _prev_banks:
		_prev_banks = viewer.banks
		for n in _live_names:
			_landed[n] = true
		_live_names = PackedStringArray()
	elif viewer.grounded and not viewer.in_combo():
		_live_names = PackedStringArray()


func _build_trick_list() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	_panel.add_child(box)
	var pad: bool = Settings.pad_for(viewer.input if viewer else null)
	UiKit.label(box, "TRICK LIST", 22, UiKit.ACCENT)
	UiKit.label(box, "Landed this session: %d" % _landed.size(), 15, UiKit.TEXT_DIM)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override(&"h_separation", 16)
	grid.add_theme_constant_override(&"v_separation", 3)
	box.add_child(grid)
	var book := viewer.trick_book if viewer else (load("res://data/tricks/trick_book.tres") as TrickBook)
	var entries: Array = []  # [name, how]
	for def in book.tricks:
		entries.append([def.display_name, _how(def, pad)])
	for r: Array in ROTATION_TRICKS:
		entries.append(r)
	for e: Array in entries:
		var done := _landed.has(e[0])
		UiKit.label(grid, "✓" if done else "·", 18, UiKit.ACCENT if done else UiKit.TEXT_DIM)
		UiKit.label(grid, e[0], 18, Color.WHITE if done else Color(1, 1, 1, 0.8))
		UiKit.label(grid, e[1], 15, UiKit.TEXT_DIM).custom_minimum_size.x = 210
	if soccer.stats.size() >= MatchStats.COUNT and viewer:
		var i := soccer.skaters.find(viewer)
		UiKit.label(box, "Combos landed %d    best combo %s    boost earned %d" % [
			MatchStats.value(soccer.stats, i, MatchStats.COMBOS),
			ComboHud._thousands(MatchStats.value(soccer.stats, i, MatchStats.BEST_COMBO)),
			MatchStats.value(soccer.stats, i, MatchStats.BOOST_EARNED)], 16, Color(1, 1, 1, 0.85))


static func _how(def: TrickDef, pad: bool) -> String:
	var button: String = InputGlyphs.first({
		TrickDef.Kind.FLIP: &"flip", TrickDef.Kind.GRAB: &"grab",
		TrickDef.Kind.GRIND: &"grind", TrickDef.Kind.MANUAL: &"grind",
	}[def.kind], pad)
	var dir := ""
	match def.direction:
		TrickDef.Dir.UP:
			dir = " + up"
		TrickDef.Dir.DOWN:
			dir = " + down"
		TrickDef.Dir.LEFT:
			dir = " + left"
		TrickDef.Dir.RIGHT:
			dir = " + right"
	match def.kind:
		TrickDef.Kind.GRAB:
			return "hold %s%s" % [button, dir]
		TrickDef.Kind.GRIND:
			return "hold %s%s on a rail" % [button, dir]
		TrickDef.Kind.MANUAL:
			return "hold %s%s landing" % [button, dir]
	return button + dir
