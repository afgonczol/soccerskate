extends Node3D
## An online match (docs/DESIGN.md §13, Phase 4). Every peer builds the same
## match from Net.slots, in the same order and with the same node names, so
## netfox can match nodes up and ball touches name the same skater
## everywhere.
##
## The host owns all simulation state. Each player owns their skater's
## input; the host also drives bots (and anyone who leaves mid-match). The
## scoreboard and goal effects only show goals the host has confirmed
## (MatchEvents). Remote skaters and the ball have their rollback
## corrections smoothed out (NetSmoother).
##
## Esc opens the match menu; F2 the network overlay; R (host) a rematch.

const SKATER_SCENE := preload("res://src/skater/skater.tscn")

var skaters: Array[Skater] = []
var _bots := {}  # slot index -> BallChaser (host only)
var _menu: Control
var _net_log: NetLog

@onready var arena: ArenaBuilder = $UrbanLot/Layout
@onready var ball: Ball = $Ball
@onready var soccer: SoccerMatch = $Match
@onready var events: MatchEvents = $Events
@onready var _skater_root: Node3D = $Skaters


func _ready() -> void:
	if not Net.is_online() or Net.slots.is_empty():
		get_tree().change_scene_to_file.call_deferred(Net.MENU_SCENE)
		return
	var me := Net.my_peer()
	var autoplay := Net.cli.has("autoplay")
	for slot: Dictionary in Net.slots:
		var s: Skater = SKATER_SCENE.instantiate()
		s.name = "Skater_%d" % slot.index
		s.team = slot.team
		_skater_root.add_child(s)
		# Authority before the RollbackSynchronizer sets itself up (deferred).
		s.set_multiplayer_authority(1)
		s.input.set_multiplayer_authority(slot.peer if slot.peer != 0 else 1)
		s.input.source = PlayerInput.Source.EXTERNAL
		if slot.peer == me and not autoplay:
			s.input.source = PlayerInput.Source.LOCAL
			s.input.device = PlayerInput.DEVICE_ANY
		skaters.append(s)
		if (slot.peer == 0 and Net.is_host()) or (slot.peer == me and autoplay):
			_add_bot(slot.index)

	soccer.arena = arena
	soccer.ball = ball
	soccer.skaters = skaters
	soccer.restart()

	if Net.is_host():
		for i in skaters.size():
			var peer: int = Net.slots[i].peer
			if peer != 0 and peer != 1:
				events.remote_skaters.append(skaters[i])
		Net.player_left.connect(_on_player_left)

	# The ball moves up to twice as fast as a skater, and a mispredicted hit
	# can put it 12 m off; kickoff resets are still far bigger.
	var smoothers := {"ball": _smooth(ball, 16.0)}
	for s in skaters:
		smoothers[s.name] = _smooth(s)
	var mine := _my_skater()
	PlayerView.add(self, mine if mine else skaters[0], ball, soccer, false, events)
	for child in get_children():
		if child is MatchHud and not Net.is_host():
			(child as MatchHud).rematch_hint = "Waiting for the host"
	var overlay := NetOverlay.new()
	overlay.skaters = skaters
	overlay.smoothers = smoothers
	add_child(overlay)
	overlay.visible = Net.cli.has("net-overlay")
	_build_menu()

	if Net.cli.has("log"):
		_net_log = NetLog.new()
		_net_log.skaters = skaters
		_net_log.ball = ball
		_net_log.events = events
		_net_log.soccer = soccer
		add_child(_net_log)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_menu.visible = not _menu.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"reset_skater") and Net.is_host():
		soccer.request_restart()
		get_viewport().set_input_as_handled()


func _my_skater() -> Skater:
	for i in skaters.size():
		if Net.slots[i].peer == Net.my_peer():
			return skaters[i]
	return null


func _add_bot(index: int) -> void:
	var bot := BallChaser.new()
	bot.name = "Bot_%d" % index
	bot.skater = skaters[index]
	bot.ball = ball
	bot.arena = arena
	add_child(bot)
	_bots[index] = bot


func _smooth(body: Node3D, max_correction: float = 8.0) -> NetSmoother:
	var sm := NetSmoother.new()
	sm.name = "Smooth_%s" % body.name
	sm.body = body
	sm.max_correction = max_correction
	add_child(sm)
	return sm


# --- Players leaving ------------------------------------------------------

func _on_player_left(peer: int) -> void:
	for i in Net.slots.size():
		if Net.slots[i].peer == peer:
			_slot_to_bot.rpc(i)


## A player left: their skater becomes a bot, driven by the host.
@rpc("authority", "reliable", "call_local")
func _slot_to_bot(index: int) -> void:
	var s := skaters[index]
	s.input.set_multiplayer_authority(1)
	s.input.source = PlayerInput.Source.EXTERNAL
	(s.get_node(^"RollbackSynchronizer") as RollbackSynchronizer).process_authority()
	Net.slots[index].peer = 0
	if Net.is_host():
		events.remote_skaters.erase(s)
		if not _bots.has(index):
			_add_bot(index)


# --- Match menu -----------------------------------------------------------

func _build_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_menu = PanelContainer.new()
	_menu.visible = false
	_menu.set_anchors_preset(Control.PRESET_CENTER)
	_menu.custom_minimum_size = Vector2(320, 0)
	layer.add_child(_menu)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)
	_menu.add_child(box)
	var title := Label.new()
	title.text = "Online match"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_menu_button(box, "Resume", func() -> void: _menu.visible = false)
	if Net.is_host():
		_menu_button(box, "Rematch (R)", func() -> void:
			soccer.request_restart()
			_menu.visible = false)
		_menu_button(box, "Back to lobby (everyone)", Net.back_to_lobby)
	_menu_button(box, "Leave", func() -> void: Net.leave(true, "You left the match"))
	_menu.position = -_menu.get_combined_minimum_size() * 0.5


func _menu_button(box: Container, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	box.add_child(b)
