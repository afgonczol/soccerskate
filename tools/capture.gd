extends SceneTree
## Runs a scene with rendering, optionally drives the first skater with a
## fixed input, and saves screenshots. Dev aid for checking visuals without
## sitting at the keyboard.
##
##   godot --script res://tools/capture.gd -- \
##       --scene=res://src/main.tscn --out=/tmp/shot --frames=120,240 \
##       --push=1 --steer=0.3 --buttons=32
##
## Writes <out>_<frame>.png for each listed frame, then quits.
## --cam=x,y,z --look=x,y,z swaps in a fixed camera (for checking scenery);
## --hud=0 hides the CanvasLayers; --split=1 starts in split-screen.
## (Untyped on purpose: --script compiles before autoloads exist.)

var _args := {}
var _frames: Array[int] = []
var _frame := 0
var _main: Node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for f in str(_args.get("frames", "120")).split(","):
		_frames.append(int(f))
	_main = load(_args.get("scene", "res://src/main.tscn")).instantiate()
	root.add_child(_main)
	if _args.has("cam"):
		var cam := Camera3D.new()
		cam.fov = float(_args.get("fov", "70"))
		cam.far = 2000.0
		_main.add_child(cam)
		cam.look_at_from_position(_vec(_args["cam"]), _vec(_args.get("look", "0,0,0")), Vector3.UP)
		cam.make_current()
	if _args.get("split", "0") == "1":
		_main.call_deferred("_set_split", true)
	if _args.get("hud", "1") == "0":
		for child in _main.get_children():
			if child is CanvasLayer:
				child.visible = false


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3 and (_args.has("push") or _args.has("steer") or _args.has("buttons")):
		var skater = _main.get_node_or_null("P1")
		if skater:
			skater.input.source = 1  # PlayerInput.Source.EXTERNAL
			skater.input.set_values(
				Vector2(float(_args.get("steer", "0")), float(_args.get("stick_y", "0"))),
				float(_args.get("push", "0")), float(_args.get("brake", "0")),
				int(_args.get("buttons", "0")))
	if _frame in _frames:
		var img := root.get_texture().get_image()
		var path := "%s_%d.png" % [_args.get("out", "user://capture"), _frame]
		img.save_png(path)
		print("saved ", path, "  fps ", Engine.get_frames_per_second())
	return _frame >= _frames.max()
