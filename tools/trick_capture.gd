extends SceneTree
## Rides a scripted trick line in the Urban Lot with rendering on and saves
## screenshots at the interesting moments. Dev aid for checking trick
## visuals and the combo HUD.
##
##   godot --script res://tools/trick_capture.gd -- --out=/tmp/trick --line=kicker
##
## Lines: kicker (kicker → kickflip → rail grind → jump + grab → land),
## manual (ollie + flip → land into a manual), coping (coping grind), whack
## (ollie at the ball, board whack into it).
## (Untyped on purpose: --script compiles before autoloads exist.)

var _args := {}
var _main
var _s
var _frame := 0
var _shots := {}
var _phase := 0
var _phase_tick := 0
var _done_at := -1
## Velocity to give the skater from inside its next tick (state set between
## ticks is overwritten when netfox restores it).
var _kick = null
var _cam = null


func _on_ticked(_tick, _fresh) -> void:
	if _kick != null:
		_s.velocity = _s.nose() * _kick
		_s.boost = 33.0
		_kick = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_main = load("res://src/main.tscn").instantiate()
	# No kickoff countdown: ride straight away.
	_main.get_node("Match").kickoff_time = 0.0
	root.add_child(_main)
	if _args.has("near"):
		_cam = Camera3D.new()
		_cam.fov = 50.0
		_main.add_child(_cam)
		_cam.make_current()


func _shot(tag) -> void:
	if _shots.has(tag):
		return
	_shots[tag] = true
	var img = root.get_texture().get_image()
	var path := "%s_%s.png" % [_args.get("out", "user://trick"), tag]
	img.save_png(path)
	print("saved ", path, "  tick ", _s.sim_ticks, "  fps ", Engine.get_frames_per_second())


func _in(steer, buttons) -> void:
	_s.input.set_values(steer, 0.0, 0.0, buttons)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_s = _main.get_node("P1")
		_s.input.source = 1  # EXTERNAL
		var line = _args.get("line", "kicker")
		var xf := Transform3D.IDENTITY
		if line == "kicker":
			xf = Transform3D(Basis.IDENTITY, Vector3(68, 0.05, 82))
		elif line == "manual":
			xf = Transform3D(Basis.IDENTITY, Vector3(20, 0.05, 60))
		elif line == "whack":
			xf = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 18))
		elif line == "coping":
			xf = Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), Vector3(81.7, 16.6, 20))
		_s.request_reset(xf)
		_s.ticked.connect(_on_ticked)
		return false
	if _s == null or _frame < 6:
		return false
	if _cam:
		if not _cam.current:
			_cam.make_current()
		# Side-on, from the toe side, a few meters off.
		var p = _s.get_node("Visual").global_position
		var side = _s.global_basis.x
		side.y = 0.0
		side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
		_cam.look_at_from_position(p + side * 3.2 + Vector3.UP * 1.0, p + Vector3.UP * 0.6, Vector3.UP)
	var line = _args.get("line", "kicker")
	var G := 8   # PlayerInput.GRIND
	var F := 2
	var GR := 4
	var J := 1
	match line:
		"kicker":
			match _phase:
				0:
					if _s.grounded:
						_kick = 30.0
						_phase = 1
				1:
					_in(Vector2.ZERO, 0)
					_s.input.push = 1.0
					if _kick == null and not _s.grounded:
						_phase = 2
				2:
					_in(Vector2.ZERO, F)
					_phase = 3
				3:
					_in(Vector2.ZERO, G)
					if _s.flip_trick >= 0 and _s.flip_left < 0.22:
						_shot("1_kickflip")
					if _s.is_grinding():
						_phase = 4
						_phase_tick = _s.sim_ticks
				4:
					_in(Vector2(clampf(-(_s.balance * 3.0 + _s.balance_vel * 0.8), -1, 1), 0), G)
					if _s.sim_ticks - _phase_tick > 25:
						_shot("2_grind")
					if _s.sim_ticks - _phase_tick > 40:
						_in(Vector2.ZERO, J)
						_phase = 5
						_phase_tick = _s.sim_ticks
				5:
					_in(Vector2(0, -1) if _s.sim_ticks - _phase_tick > 3 else Vector2.ZERO, GR if _s.sim_ticks - _phase_tick > 3 else 0)
					if _s.grab_trick >= 0 and _s.grab_time > 0.22:
						_shot("3_grab")
					if _s.grab_trick >= 0 and _s.grab_time > 0.35:
						_in(Vector2.ZERO, 0)
						_phase = 6
				6:
					_in(Vector2.ZERO, 0)
					if _s.grounded:
						_phase = 7
						_done_at = _frame + 14
		"manual":
			match _phase:
				0:
					if _s.grounded:
						_kick = 18.0
						_phase = 1
				1:
					if _kick == null:
						_in(Vector2.ZERO, J)
						_phase = 2
				2:
					if not _s.grounded:
						_in(Vector2(0, -1), F)
						_phase = 3
				3:
					_in(Vector2.ZERO, G)
					if _s.flip_trick >= 0 and _s.flip_left < 0.2:
						_shot("1_shoveit")
					if _s.is_manualing():
						_phase = 4
						_phase_tick = _s.sim_ticks
				4:
					_in(Vector2(0, clampf(-(_s.balance * 3.0 + _s.balance_vel * 0.8), -1, 1)), G)
					if _s.sim_ticks - _phase_tick > 40:
						_shot("2_manual")
						_in(Vector2.ZERO, 0)
						_phase = 5
						_done_at = _frame + 14
		"whack":
			match _phase:
				0:
					if _s.grounded:
						_kick = 18.0
						_phase = 1
				1:
					if _kick == null and _s.global_position.z < 4.2:
						_in(Vector2.ZERO, J)
						_phase = 2
						_phase_tick = _s.sim_ticks
				2:
					_in(Vector2(0, 1), 0)
					if _s.sim_ticks - _phase_tick >= 6:
						_in(Vector2(0, 1), J)
						_phase = 3
				3:
					_in(Vector2.ZERO, 0)
					if _s.whack_left > 0.0 and _s.whack_left < 0.3:
						_shot("1_swing")
					if _s.whack_left > 0.0 and _s.whack_left < 0.18:
						_shot("2_follow")
					if _s.grounded:
						_phase = 4
						_done_at = _frame + 20
		"coping":
			match _phase:
				0:
					if _s.global_position.y > 6.4 and _kick == null and _phase_tick == 0:
						_kick = 22.0
						_phase_tick = 1
					_in(Vector2.ZERO, G)
					if _s.is_grinding():
						_phase = 1
						_phase_tick = _s.sim_ticks
				1:
					_in(Vector2(clampf(-(_s.balance * 3.0 + _s.balance_vel * 0.8), -1, 1), 0), G)
					if _s.sim_ticks - _phase_tick > 30:
						_shot("1_coping")
					if _s.sim_ticks - _phase_tick > 45:
						_in(Vector2.ZERO, J)
						_phase = 2
				2:
					_in(Vector2.ZERO, 0)
					if _s.grounded:
						_phase = 3
						_done_at = _frame + 14
	if _done_at > 0 and _frame >= _done_at:
		_shot("9_landed")
		print("banks ", _s.banks, " bails ", _s.bails, " boost ", _s.boost, " last ", _s.last_bank_score)
		var b = _main.get_node("Ball")
		print("ball ", b.global_position, " v ", b.velocity, " speed ", b.velocity.length())
		return true
	return _frame > 1500
