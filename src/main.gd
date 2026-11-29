extends Node3D
## A local 1v1 match in the Urban Lot (Phase 3): you (team A) against the
## test bot, or two players in split-screen (F4). Runs on netfox's 60 Hz tick
## loop with the default offline multiplayer peer.
##
## Split-screen devices: with two or more joypads, each player gets one;
## otherwise player 1 uses the keyboard and mouse and player 2 the first
## joypad.

const ChaseCam := preload("res://src/presentation/chase_camera.gd")

@onready var p1: Skater = $P1
@onready var p2: Skater = $P2
@onready var ball: Ball = $Ball
@onready var soccer: SoccerMatch = $Match
@onready var arena: ArenaBuilder = $UrbanLot/Layout

var split := false
var _views: Node
var _bot: BallChaser


func _ready() -> void:
	soccer.arena = arena
	soccer.ball = ball
	soccer.skaters = [p1, p2]
	soccer.restart()
	_set_split(false)
	NetworkTime.start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_skater"):
		soccer.request_restart()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F4:
		_set_split(not split)
		get_viewport().set_input_as_handled()


func _set_split(on: bool) -> void:
	split = on
	if _views:
		_views.queue_free()
	if _bot:
		_bot.queue_free()
		_bot = null
	_views = Node.new()
	_views.name = "Views"
	add_child(_views)
	if not on:
		p1.input.source = PlayerInput.Source.LOCAL
		p1.input.device = PlayerInput.DEVICE_ANY
		_bot = BallChaser.new()
		_bot.name = "Bot"
		_bot.skater = p2
		_bot.ball = ball
		_bot.arena = arena
		add_child(_bot)
		_add_view(_views, p1, false)
		return
	var pads := Input.get_connected_joypads()
	p1.input.source = PlayerInput.Source.LOCAL
	p2.input.source = PlayerInput.Source.LOCAL
	p1.input.device = pads[0] if pads.size() >= 2 else PlayerInput.DEVICE_KEYBOARD
	p2.input.device = pads[1] if pads.size() >= 2 else (pads[0] if pads.size() == 1 else 0)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override(&"separation", 2)
	var layer := CanvasLayer.new()
	layer.layer = -1
	layer.add_child(box)
	_views.add_child(layer)
	for s in [p1, p2]:
		var container := SubViewportContainer.new()
		container.stretch = true
		container.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(container)
		var vp := SubViewport.new()
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		vp.audio_listener_enable_3d = s == p1
		container.add_child(vp)
		_add_view(vp, s, true)


## A chase camera and the player's HUD under [param parent] (the root view
## or a split-screen SubViewport).
func _add_view(parent: Node, s: Skater, wide: bool) -> void:
	var cam: ChaseCamera = ChaseCam.new()
	cam.target = s
	cam.ball = ball
	if wide:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
	parent.add_child(cam)
	cam.make_current()
	var boost := BoostMeter.new()
	boost.skater = s
	parent.add_child(boost)
	var combo := ComboHud.new()
	combo.skater = s
	if wide:
		combo.bottom_margin = 120.0
	parent.add_child(combo)
	var hud := MatchHud.new()
	hud.soccer = soccer
	parent.add_child(hud)
