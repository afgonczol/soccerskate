class_name NetLog
extends Node
## Records what this peer simulated and showed during an online match, for
## tools/analyze_net_match.py (the multi-instance network test). Enabled with
## --log=path.json; --quit-after=seconds ends the run and writes the file.
## The host stays 3 s longer so the clients' last ticks get confirmed.

var skaters: Array[Skater] = []
var ball: Ball
var soccer: SoccerMatch
var events: MatchEvents

## body name -> {tick: [x, y, z]}: first simulation of each tick (what this
## peer showed at the time) and last simulation (its final word).
var _fresh := {}
var _final := {}
var _resims := {}
## Goals as this peer's prediction first saw them: [tick, goals].
var _predicted := []
## Goals as the HUD showed them: [tick, goals, score.x, score.y].
var _confirmed := []
var _start_msec := 0
var _done := false
## Rollback cost per tick loop: [ticks re-simulated, loop ms].
var _loops: Array[Vector2] = []


func _ready() -> void:
	_start_msec = Time.get_ticks_msec()
	for s in skaters:
		_track(s)
	_track(ball)
	soccer.ticked.connect(_on_match_ticked)
	events.goal_confirmed.connect(func() -> void:
		_confirmed.append([NetworkTime.tick, events.goals, events.score.x, events.score.y]))
	NetworkTime.after_tick_loop.connect(func() -> void:
		_loops.append(Vector2(NetworkPerformance.get_rollback_ticks(), NetworkPerformance.get_rollback_loop_duration_ms())))


func _track(body: Node3D) -> void:
	_fresh[body.name] = {}
	_final[body.name] = {}
	_resims[body.name] = 0
	body.connect(&"ticked", func(tick: int, is_fresh: bool) -> void:
		var p := body.global_position
		var rec := [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]
		_final[body.name][tick] = rec
		if is_fresh:
			_fresh[body.name][tick] = rec
		else:
			_resims[body.name] += 1)


func _on_match_ticked(tick: int, is_fresh: bool) -> void:
	var seen: int = _predicted.back()[1] if not _predicted.is_empty() else 0
	if is_fresh and soccer.goals != seen:
		_predicted.append([tick, soccer.goals])


func _process(_delta: float) -> void:
	if _done or not Net.cli.has("quit-after"):
		return
	var run_ms := int(float(Net.cli["quit-after"]) * 1000.0) + (3000 if Net.is_host() else 0)
	if Time.get_ticks_msec() - _start_msec >= run_ms:
		_done = true
		write(Net.cli["log"])
		get_tree().quit()


func write(path: String) -> void:
	var data := {
		"role": "host" if Net.is_host() else "client",
		"peer": Net.my_peer(),
		"slot": Net.my_slot().get("index", -1),
		"slots": Net.slots,
		"latency_ms": Net.sim_latency_ms,
		"loss": Net.sim_loss,
		"tickrate": NetworkTime.tickrate,
		"fresh": _fresh,
		"final": _final,
		"resims": _resims,
		"predicted_goals": _predicted,
		"confirmed_goals": _confirmed,
		"rollback_loops": _loops.map(func(v: Vector2) -> Array: return [int(v.x), snappedf(v.y, 0.001)]),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("[net] wrote %s" % path)
