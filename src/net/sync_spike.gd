extends Node3D
## Netcode sync spike (DESIGN §16, Phase 1): a host and a client, each with a
## bot-driven skater, over ENet through a latency proxy. Both sides log every
## simulated skater state so tools/analyze_sync_spike.py can measure how well
## prediction and rollback hold up.
##
## Usually launched by tools/run_sync_spike.sh. Arguments (after --):
##   --host | --join      role
##   --port=19999         server port (the proxy listens on port + 1)
##   --latency=50         one-way delay in ms (round trip is double)
##   --loss=0.0           packet loss chance, 0..1
##   --seconds=12         how long to run after the client has synced
##   --out=path.json      where to write the log

const SKATER_SCENE := preload("res://src/skater/skater.tscn")
const LEVEL_SCENE := preload("res://src/arena/levels/urban_lot.tscn")

var _args := {}
var _skaters := {}  # peer id -> Skater
## skater name -> {tick: [x, y, z]}: the first simulation of each tick, i.e.
## what this peer showed at the time.
var _fresh := {}
## skater name -> {tick: [x, y, z]}: the last simulation of each tick.
var _final := {}
var _resims := {}
var _synced_at_msec := -1
var _done := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	Engine.max_fps = 240
	add_child(LEVEL_SCENE.instantiate())

	var port := int(_args.get("port", "19999"))
	var latency := int(_args.get("latency", "50"))
	var loss := float(_args.get("loss", "0"))
	var peer := ENetMultiplayerPeer.new()
	if _args.has("host"):
		var err := peer.create_server(port, 2)
		assert(err == OK, "can't host on %d" % port)
		multiplayer.multiplayer_peer = peer
		if latency > 0 or loss > 0.0:
			var proxy := LatencyProxy.new()
			proxy.listen_port = port + 1
			proxy.target_port = port
			proxy.latency_ms = latency
			proxy.loss = loss
			add_child(proxy)
			proxy.start()
		multiplayer.peer_connected.connect(_spawn)
		NetworkTime.after_client_sync.connect(func(_id: int) -> void: _synced_at_msec = Time.get_ticks_msec())
		# NetworkEvents starts NetworkTime when hosting/joining.
		_spawn(1)
	else:
		var connect_port := port + 1 if latency > 0 or loss > 0.0 else port
		peer.create_client("127.0.0.1", connect_port)
		multiplayer.multiplayer_peer = peer
		multiplayer.connected_to_server.connect(_on_connected)
	NetworkTime.before_tick_loop.connect(_drive_bots)
	print("[spike] %s started" % ("host" if _args.has("host") else "client"))


func _on_connected() -> void:
	_spawn(1)
	_spawn(multiplayer.get_unique_id())
	await NetworkTime.after_sync
	_synced_at_msec = Time.get_ticks_msec()
	print("[spike] client synced at tick %d" % NetworkTime.tick)


func _spawn(peer_id: int) -> void:
	if _skaters.has(peer_id):
		return
	var s: Skater = SKATER_SCENE.instantiate()
	s.name = "Skater_%d" % peer_id
	add_child(s)
	s.input.source = PlayerInput.Source.EXTERNAL
	var x := -8.0 if peer_id == 1 else 8.0
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(x, 0.05, 20.0)))
	s.set_multiplayer_authority(1)
	s.input.set_multiplayer_authority(peer_id)
	_skaters[peer_id] = s
	_fresh[s.name] = {}
	_final[s.name] = {}
	_resims[s.name] = 0
	s.ticked.connect(_on_ticked.bind(s))


func _on_ticked(tick: int, is_fresh: bool, s: Skater) -> void:
	var p := s.global_position
	var rec := [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]
	_final[s.name][tick] = rec
	if is_fresh:
		_fresh[s.name][tick] = rec
	else:
		_resims[s.name] += 1


## Each peer drives only its own skater, with an input pattern that depends
## only on the tick: carving, jumps, boosts and air rotation.
func _drive_bots() -> void:
	var me := multiplayer.get_unique_id()
	var tick := NetworkTime.tick
	for peer_id: int in _skaters:
		var s: Skater = _skaters[peer_id]
		if s.input.get_multiplayer_authority() != me:
			continue
		var phase := 0.0 if peer_id == 1 else 1.7
		var steer := Vector2(sin(tick * 0.021 + phase) * 0.8, 0.0)
		var buttons := 0
		var cycle := (tick + int(phase * 100)) % 240
		if cycle < 3:
			buttons |= PlayerInput.JUMP
		if cycle >= 20 and cycle < 40:
			steer.y = -0.7
		if cycle > 100 and cycle < 115:
			buttons |= PlayerInput.BOOST
		s.input.set_values(steer, 1.0, 0.0, buttons)


func _process(_delta: float) -> void:
	if _done or _synced_at_msec < 0:
		return
	var run_ms := int(float(_args.get("seconds", "12")) * 1000.0)
	if _args.has("host"):
		run_ms += 3000  # outlive the client so its last ticks get confirmed
	if Time.get_ticks_msec() - _synced_at_msec >= run_ms:
		_done = true
		_write_log()
		get_tree().quit()


func _write_log() -> void:
	var out: String = _args.get("out", "user://sync_spike_%s.json" % ("host" if _args.has("host") else "client"))
	var data := {
		"role": "host" if _args.has("host") else "client",
		"peer": multiplayer.get_unique_id(),
		"latency_ms": int(_args.get("latency", "50")),
		"loss": float(_args.get("loss", "0")),
		"tickrate": NetworkTime.tickrate,
		"fresh": _fresh,
		"final": _final,
		"resims": _resims,
	}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("[spike] wrote %s" % out)
