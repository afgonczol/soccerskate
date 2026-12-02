class_name PlayerView
extends RefCounted
## One player's view of a match: a chase camera and their HUD (boost meter,
## combo, scoreboard). Used by the local match (one view, or one per
## split-screen viewport) and the online match.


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
	hud.events = events
	parent.add_child(hud)
	return cam
