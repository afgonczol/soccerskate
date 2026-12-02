extends SceneTree
## Puts the first skater and the ball in fixed camera test spots (near walls,
## high balls, in the goal), lets the chase camera settle, and saves a
## screenshot of each. Prints where the camera ended up and whether the
## skater and the ball are on screen. Dev aid for camera work.
##
##   godot --script res://tools/cam_capture.gd -- --out=/tmp/cam [--ball_cam=0] [--only=wall_center]
##
## Writes <out>_<name>.png per spot, then quits.
## (Untyped on purpose: --script compiles before autoloads exist.)

const SETTLE_FRAMES := 90

## name, skater position, skater heading (nose, flattened), surface up,
## skater velocity, ball position. Floor is flat to |x| 74, |z| 94.5; the
## wall line is at |x| 82, |z| 102.5 and the coping at 16 m.
var _spots := [
	["center_overhead", Vector3(0, 0.05, 30), Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -12), Vector3(0, 14, 26)],
	["center_straight_up", Vector3(0, 0.05, 30), Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -12), Vector3(0, 12, 30.3)],
	["center_high_far", Vector3(0, 0.05, 40), Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -12), Vector3(0, 30, 10)],
	["wall_ball_center", Vector3(70, 0.05, 0), Vector3(-1, 0, 0), Vector3.UP, Vector3(-12, 0, 0), Vector3(40, 3, 5)],
	["wall_ball_high_center", Vector3(70, 0.05, 0), Vector3(-1, 0, 0), Vector3.UP, Vector3(-12, 0, 0), Vector3(50, 20, 0)],
	["wall_ball_overhead", Vector3(72, 0.05, 0), Vector3(1, 0, 0), Vector3.UP, Vector3(12, 0, 0), Vector3(70, 16, 0)],
	["wall_ball_up_wall", Vector3(60, 0.05, 0), Vector3(1, 0, 0), Vector3.UP, Vector3(12, 0, 0), Vector3(79, 18, 0)],
	["corner_ball_center", Vector3(62, 0.05, 86), Vector3(-0.6, 0, -0.8), Vector3.UP, Vector3(-7, 0, -9), Vector3(0, 4, 0)],
	["on_transition", Vector3(80.9, 4.0, 0), Vector3(0, 0, -1), Vector3(-0.866, 0.5, 0), Vector3(0, 0, -14), Vector3(30, 2, -20)],
	["high_on_wall", Vector3(81.9, 12.0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 2, -10), Vector3(30, 2, 0)],
	["at_coping", Vector3(81.8, 16.1, 0), Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -10), Vector3(30, 2, 0)],
	["in_goal", Vector3(0, 0.05, 108), Vector3(0, 0, 1), Vector3.UP, Vector3(0, 0, 6), Vector3(5, 6, 70)],
	["air_above_ball", Vector3(0, 22, 20), Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -15), Vector3(0, 1.8, 8)],
]

var _args := {}
var _main: Node
var _frame := 0
var _spot := 0
var _spot_frame := 0
var _ball_cam := true


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_ball_cam = _args.get("ball_cam", "1") == "1"
	if _args.has("only"):
		var names := str(_args["only"]).split(",")
		_spots = _spots.filter(func(s): return s[0] in names)
	_main = load("res://src/main.tscn").instantiate()
	root.add_child(_main)


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < 5:
		return false
	if _frame == 5:
		# Freeze the simulation: this tool places everything by hand.
		root.get_node("NetworkTime").stop()
		for c in _main.get_children():
			if c.name == "Bot":
				c.queue_free()
		for c in _main.find_children("*", "CanvasLayer", true, false):
			c.visible = false
	if _spot >= _spots.size():
		return true
	var s = _spots[_spot]
	var p1 = _main.get_node("P1")
	var p2 = _main.get_node("P2")
	var ball = _main.get_node("Ball")
	var up: Vector3 = s[3]
	var fwd: Vector3 = (s[2] - up * up.dot(s[2])).normalized()
	p1.global_transform = Transform3D(Basis(fwd.cross(up), up, -fwd), s[1])
	p1.velocity = s[4]
	p1.input.ball_cam = _ball_cam
	p2.global_position = Vector3(-60, 0.05, -80)
	ball.global_position = s[5]
	ball.velocity = Vector3.ZERO
	ball.frozen = true
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	if _spot_frame == 0:
		# Snap the camera to the new spot instead of flying over from the last.
		cam.set("_initialized", false)
	_spot_frame += 1
	if _spot_frame < SETTLE_FRAMES:
		return false
	var img := root.get_texture().get_image()
	var path := "%s_%s.png" % [_args.get("out", "user://cam"), s[0]]
	img.save_png(path)
	var ball_on: bool = cam.is_position_in_frustum(ball.global_position)
	var head_on: bool = cam.is_position_in_frustum(p1.global_position + up * 1.6)
	var feet_on: bool = cam.is_position_in_frustum(p1.global_position + up * 0.2)
	print("%-22s cam %s  look-pitch %5.1f  ball %s  skater head %s feet %s  dist %.1f" % [
		s[0], _fmt(cam.global_position), rad_to_deg(asin(clampf(-cam.global_basis.z.y, -1, 1))),
		"on " if ball_on else "OFF", "on " if head_on else "OFF", "on " if feet_on else "OFF",
		cam.global_position.distance_to(p1.global_position)])
	_spot += 1
	_spot_frame = 0
	return false


func _fmt(v: Vector3) -> String:
	return "(%6.1f %5.1f %6.1f)" % [v.x, v.y, v.z]
