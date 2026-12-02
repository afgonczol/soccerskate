class_name PlayerView
extends RefCounted
## One player's view of a match: a chase camera (with the player's camera
## settings) and their HUD: boost meter, combo, score and clock, name tags
## and the off-screen ball marker, button hints and the hold-to-show
## scoreboard. Used by the local match (one view, or one per split-screen
## viewport) and the online match.


## Adds [param s]'s view under [param parent] (the root view or a
## split-screen SubViewport) and returns its camera. [param wide] is for the
## short, wide split-screen views. Online, pass [param events] so the
## scoreboard only shows confirmed goals.
static func add(parent: Node, s: Skater, ball: Ball, soccer: SoccerMatch, wide: bool,
		events: MatchEvents = null) -> ChaseCamera:
	var cam := ChaseCamera.new()
	cam.target = s
	cam.ball = ball
	if soccer:
		cam.arena = soccer.arena
	if wide:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
	Settings.apply_camera(cam)
	cam.add_child(_CameraSettings.new())
	parent.add_child(cam)
	cam.make_current()
	if Settings.get_value("ball_cam_default") and ball:
		s.input.ball_cam = true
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
	hud.events = events
	parent.add_child(hud)
	var markers := WorldMarkers.new()
	markers.viewer = s
	markers.soccer = soccer
	parent.add_child(markers)
	var hints := HintHud.new()
	hints.skater = s
	hints.soccer = soccer
	parent.add_child(hints)
	var board := Scoreboard.new()
	board.soccer = soccer
	board.viewer = s
	parent.add_child(board)
	return cam


## Re-applies the camera settings to its parent camera when they change
## (the connection goes away with the camera).
class _CameraSettings extends Node:
	func _ready() -> void:
		Settings.changed.connect(_apply)

	func _apply() -> void:
		Settings.apply_camera(get_parent() as ChaseCamera)
