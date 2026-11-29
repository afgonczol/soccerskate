class_name LatencyProxy
extends Node
## A UDP proxy that delays (and optionally drops) packets in both directions,
## for testing netcode under lag (DESIGN §13 debug tools). Clients connect to
## [member listen_port] on localhost; packets are forwarded to the real
## server at [member target_address]:[member target_port] after
## [member latency_ms], and replies come back the same way. Round-trip time
## grows by about twice [member latency_ms].
##
## It can run next to the server (the sync spike) or inside a client that
## wants to play with extra lag ("Join" with simulated lag in the menu).

## Local port clients connect to. 0 picks a free one; read it back from
## [method get_port] after [method start].
@export var listen_port: int = 20000
@export var target_address: String = "127.0.0.1"
@export var target_port: int = 19999
@export var latency_ms: int = 50
@export_range(0.0, 1.0) var loss: float = 0.0

var _listener := PacketPeerUDP.new()
## Client port -> socket talking to the server for that client.
var _upstream := {}
var _client_ip := {}
## Pending packets: [deliver_at_msec, to_server, client_port, data].
var _queue: Array[Array] = []
var _rng := RandomNumberGenerator.new()


func start() -> Error:
	_rng.seed = 12345
	var err := _listener.bind(listen_port, "127.0.0.1")
	if err != OK:
		push_error("LatencyProxy: can't bind port %d: %s" % [listen_port, error_string(err)])
	return err


## The local port clients should connect to.
func get_port() -> int:
	return _listener.get_local_port()


func _process(_delta: float) -> void:
	pump()


func _physics_process(_delta: float) -> void:
	pump()


## Moves packets along. Called every frame; call more often for finer timing.
func pump() -> void:
	if not _listener.is_bound():
		return
	var now := Time.get_ticks_msec()
	while _listener.get_available_packet_count() > 0:
		var data := _listener.get_packet()
		var port := _listener.get_packet_port()
		if not _upstream.has(port):
			var up := PacketPeerUDP.new()
			up.bind(0)
			up.set_dest_address(target_address, target_port)
			_upstream[port] = up
			_client_ip[port] = _listener.get_packet_ip()
		_enqueue(now, true, port, data)
	for port: int in _upstream:
		var up: PacketPeerUDP = _upstream[port]
		while up.get_available_packet_count() > 0:
			_enqueue(now, false, port, up.get_packet())

	var keep: Array[Array] = []
	for entry in _queue:
		if entry[0] > now:
			keep.append(entry)
		elif entry[1]:
			(_upstream[entry[2]] as PacketPeerUDP).put_packet(entry[3])
		else:
			_listener.set_dest_address(_client_ip[entry[2]], entry[2])
			_listener.put_packet(entry[3])
	_queue = keep


func _enqueue(now: int, to_server: bool, port: int, data: PackedByteArray) -> void:
	if loss > 0.0 and _rng.randf() < loss:
		return
	_queue.append([now + latency_ms, to_server, port, data])
