extends Node3D
## A local game in the Urban Lot (docs/DESIGN.md §9), set up by the title
## menu's Play screen (LocalSetup): a match against bots from 1v1 to 3v3,
## with a friend in split-screen (versus or on your team), or Freeskate (no
## clock, optional ball). Opened straight from the editor it's a 1v1 against
## a bot. Runs on netfox's 60 Hz tick loop with the default offline peer.
##
## Esc / Start pauses. F4 turns split-screen on and off mid-game: player 2
## takes over a bot (the first on the other team, or your teammate in
## co-op). R restarts the match (Freeskate: back to the start).
##
## Split-screen devices: with two or more joypads, each player gets one;
## otherwise player 1 uses the keyboard and mouse and player 2 the first
## joypad.

const SKATER_SCENE := preload("res://src/skater/skater.tscn")

@onready var p1: Skater = $P1
@onready var p2: Skater = $P2
@onready var ball: Ball = $Ball
@onready var soccer: SoccerMatch = $Match
@onready var arena: ArenaBuilder = $UrbanLot/Layout

var split := false
var skaters: Array[Skater] = []
## Which skater player 2 plays when split-screen is on, and its name when
## a bot has it.
var _p2_slot := -1
var _p2_bot_name := "Bot"
var _views: Node
var _bots := {}  # skater index -> BallChaser
var _pause: PauseMenu
var _audio: MatchAudio


func _ready() -> void:
	var freeskate := LocalSetup.mode == LocalSetup.Mode.FREESKATE
	_build_line_up()
	if freeskate and not LocalSetup.freeskate_ball:
		ball.queue_free()
		ball = null
		($GoalFx as GoalFx).ball = null
	soccer.arena = arena
	soccer.ball = ball
	soccer.skaters = skaters
	soccer.match_length = LocalSetup.minutes * 60.0
	soccer.free_play = freeskate
	soccer.unlimited_boost = freeskate and LocalSetup.freeskate_unlimited_boost
	soccer.restart()
	_audio = MatchAudio.attach(self, soccer)
	if _audio:
		_audio.follow(p1)
	_build_pause_menu()
	_set_split(LocalSetup.split and _p2_slot >= 0)
	NetworkTime.start()


## Skaters from LocalSetup.line_up(): the scene's P1 and P2 are the first of
## each team, the rest are added before the ball (netfox ticks in tree
## order, and the ball must come after the skaters).
func _build_line_up() -> void:
	var line_up := LocalSetup.line_up()
	var used_p2 := false
	var last: Node = p2
	var bots := 0
	for i in line_up.size():
		var slot: Dictionary = line_up[i]
		var s: Skater
		if i == 0:
			s = p1
		elif slot.team == 1 and not used_p2:
			s = p2
			used_p2 = true
		else:
			s = SKATER_SCENE.instantiate()
			s.name = "Skater_%d" % i
			s.team = slot.team
			last.add_sibling(s)
			last = s
		if slot.human == 2:
			_p2_slot = i
		if slot.human == 1:
			s.display_name = LocalSetup.player_name()
		elif slot.human == 2:
			s.display_name = "Player 2"
		else:
			bots += 1
			s.display_name = "Bot %d" % bots
		skaters.append(s)
	if not used_p2:
		p2.queue_free()
		p2 = null
	# Without split-screen chosen, F4 still needs someone for player 2.
	if _p2_slot < 0 and skaters.size() > 1:
		for i in skaters.size():
			if skaters[i].team == 1:
				_p2_slot = i
				break
	if _p2_slot >= 0 and skaters[_p2_slot].display_name.begins_with("Bot"):
		_p2_bot_name = skaters[_p2_slot].display_name


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_skater"):
		_restart()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F4:
		if _p2_slot >= 0:
			_set_split(not split)
		get_viewport().set_input_as_handled()


func _restart() -> void:
	if soccer.free_play:
		var counts := [0, 0]
		var sizes := [0, 0]
		for s in skaters:
			sizes[s.team] += 1
		for s in skaters:
			s.request_reset(soccer.kickoff_transform(s.team, counts[s.team], sizes[s.team]))
			counts[s.team] += 1
		if ball:
			ball.request_reset(Vector3(0, ball.radius(), 0))
	else:
		soccer.request_restart()


func _quit_to_menu() -> void:
	NetworkTime.stop()
	get_tree().change_scene_to_file(Net.MENU_SCENE)


func _build_pause_menu() -> void:
	_pause = PauseMenu.new()
	_pause.name = "PauseMenu"
	_pause.title = "Freeskate" if soccer.free_play else "Paused"
	_pause.add_item("Back to the start (R)" if soccer.free_play else "Restart match (R)", _restart)
	_pause.add_item("Quit to title", _quit_to_menu)
	add_child(_pause)


func _set_split(on: bool) -> void:
	split = on
	if _views:
		_views.queue_free()
	for bot: BallChaser in _bots.values():
		bot.queue_free()
	_bots.clear()
	_views = Node.new()
	_views.name = "Views"
	add_child(_views)

	var pads := Input.get_connected_joypads()
	for i in skaters.size():
		var s := skaters[i]
		var human := i == 0 or (on and i == _p2_slot)
		if not human:
			_add_bot(i)
			continue
		s.input.source = PlayerInput.Source.LOCAL
		if not on:
			s.input.device = PlayerInput.DEVICE_ANY
		elif i == 0:
			s.input.device = pads[0] if pads.size() >= 2 else PlayerInput.DEVICE_KEYBOARD
		else:
			s.input.device = pads[1] if pads.size() >= 2 else (pads[0] if pads.size() == 1 else 0)
	if _p2_slot >= 0:
		skaters[_p2_slot].display_name = "Player 2" if on else _p2_bot_name

	if not on:
		PlayerView.add(_views, p1, ball, soccer, false)
		return
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override(&"separation", 2)
	var layer := CanvasLayer.new()
	layer.layer = -1
	layer.add_child(box)
	_views.add_child(layer)
	for s in [p1, skaters[_p2_slot]]:
		var container := SubViewportContainer.new()
		container.stretch = true
		container.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(container)
		var vp := SubViewport.new()
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		vp.audio_listener_enable_3d = s == p1
		container.add_child(vp)
		PlayerView.add(vp, s, ball, soccer, true)


func _add_bot(index: int) -> void:
	var bot := BallChaser.new()
	bot.name = "Bot_%d" % index
	bot.skater = skaters[index]
	bot.ball = ball
	bot.arena = arena
	bot.skaters = skaters
	add_child(bot)
	_bots[index] = bot
	# Whatever a player was holding when a bot took over is let go.
	skaters[index].input.clear()
