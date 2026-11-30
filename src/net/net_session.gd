extends Node
## The online session, an autoload ("Net"): hosting or joining over ENet,
## the lobby, and switching between the lobby and the match (docs/DESIGN.md
## §13). It lives across scene changes, so the connection survives going
## from the menu into a match and back.
##
## The host is authoritative for the lobby too: clients ask for changes and
## the host sends everyone the result. netfox's NetworkEvents starts the
## tick loop as soon as a connection is up, so time is already synced by the
## time a match starts.

signal lobby_changed
## The session is over (we left, the host left, or joining failed).
signal session_ended(reason: String)
## Someone left during a match (host only).
signal player_left(peer: int)

enum State { OFFLINE, CONNECTING, LOBBY, IN_MATCH }

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 6
const MENU_SCENE := "res://src/menu.tscn"
const MATCH_SCENE := "res://src/net/online_match.tscn"

var state: State = State.OFFLINE
var lobby: Lobby = Lobby.new()
## Line-up of the current match (see Lobby.slots), fixed when it starts.
var slots: Array[Dictionary] = []
var local_name: String = ""
## Why the last session ended, for the menu to show.
var last_end_reason: String = ""
## Simulated lag this client added when joining (ms one way, loss 0..1).
var sim_latency_ms: int = 0
var sim_loss: float = 0.0

## Command-line options after "--" (--host, --join=addr[:port], --name=...,
## see the menu), parsed once at startup.
var cli := {}

var _proxy: LatencyProxy


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		cli[kv[0]] = kv[1] if kv.size() > 1 else ""
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	return state != State.OFFLINE


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func my_peer() -> int:
	return multiplayer.get_unique_id()


## Starts hosting on [param port]. Returns OK or the ENet error.
func host(port: int, player_name: String) -> Error:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		last_end_reason = "Can't host on port %d (%s)" % [port, error_string(err)]
		return err
	multiplayer.multiplayer_peer = peer
	local_name = player_name
	lobby = Lobby.new()
	lobby.add_player(1, player_name)
	state = State.LOBBY
	lobby_changed.emit()
	return OK


## Joins the host at [param address]:[param port]. With
## [param latency_ms] or [param loss] set, traffic goes through a local
## LatencyProxy to simulate a worse connection.
func join(address: String, port: int, player_name: String, latency_ms: int = 0, loss: float = 0.0) -> Error:
	leave(false)
	var ip := address if address.is_valid_ip_address() else IP.resolve_hostname(address)
	if ip.is_empty():
		last_end_reason = "Can't find host %s" % address
		return ERR_CANT_RESOLVE
	var connect_ip := ip
	var connect_port := port
	sim_latency_ms = latency_ms
	sim_loss = loss
	if latency_ms > 0 or loss > 0.0:
		_proxy = LatencyProxy.new()
		_proxy.name = "LatencyProxy"
		_proxy.listen_port = 0
		_proxy.target_address = ip
		_proxy.target_port = port
		_proxy.latency_ms = latency_ms
		_proxy.loss = loss
		add_child(_proxy)
		if _proxy.start() != OK:
			last_end_reason = "Couldn't start the lag simulator"
			leave(false)
			return ERR_CANT_CREATE
		connect_ip = "127.0.0.1"
		connect_port = _proxy.get_port()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(connect_ip, connect_port)
	if err != OK:
		last_end_reason = "Can't connect (%s)" % error_string(err)
		leave(false)
		return err
	multiplayer.multiplayer_peer = peer
	local_name = player_name
	state = State.CONNECTING
	return OK


## Closes the connection. With [param to_menu], also goes back to the menu.
func leave(to_menu: bool = true, reason: String = "") -> void:
	var was_online := state != State.OFFLINE
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	NetworkTime.stop()
	if _proxy:
		_proxy.queue_free()
		_proxy = null
	state = State.OFFLINE
	slots = []
	if was_online:
		if not reason.is_empty():
			last_end_reason = reason
		session_ended.emit(reason)
	if to_menu:
		get_tree().change_scene_to_file(MENU_SCENE)


# --- Lobby actions --------------------------------------------------------

## Asks to play on [param team]. The host decides.
func request_team(team: int) -> void:
	if is_host():
		_request_team(team)
	elif state == State.LOBBY:
		_request_team.rpc_id(1, team)


func set_team_size(size: int) -> void:
	if is_host():
		lobby.set_team_size(size)
		_sync_lobby.rpc(lobby.to_dict())


func set_fill_bots(on: bool) -> void:
	if is_host():
		lobby.fill_bots = on
		_sync_lobby.rpc(lobby.to_dict())


## Host: starts the match for everyone with the current line-up.
func start_match() -> void:
	if is_host() and state == State.LOBBY and lobby.can_start():
		_start_match.rpc(lobby.slots())


## Host: ends the match and takes everyone back to the lobby.
func back_to_lobby() -> void:
	if is_host() and state == State.IN_MATCH:
		_back_to_lobby.rpc()


## The slot this peer plays, or an empty dictionary.
func my_slot() -> Dictionary:
	for s in slots:
		if s.peer == my_peer():
			return s
	return {}


# --- RPCs -----------------------------------------------------------------

@rpc("any_peer", "reliable")
func _hello(player_name: String) -> void:
	if not is_host():
		return
	var peer := multiplayer.get_remote_sender_id()
	if state != State.LOBBY or not lobby.add_player(peer, player_name):
		_rejected.rpc_id(peer, "Match in progress" if state == State.IN_MATCH else "Lobby is full")
		return
	_sync_lobby.rpc(lobby.to_dict())


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave.call_deferred(true, reason)


@rpc("any_peer", "reliable", "call_local")
func _request_team(team: int) -> void:
	if not is_host():
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = 1
	if lobby.request_team(peer, team):
		_sync_lobby.rpc(lobby.to_dict())


@rpc("authority", "reliable", "call_local")
func _sync_lobby(d: Dictionary) -> void:
	if not is_host():
		lobby = Lobby.from_dict(d)
	if state == State.CONNECTING:
		state = State.LOBBY
	lobby_changed.emit()


@rpc("authority", "reliable", "call_local")
func _start_match(line_up: Array) -> void:
	slots.clear()
	for s: Dictionary in line_up:
		slots.append(s)
	state = State.IN_MATCH
	get_tree().change_scene_to_file(MATCH_SCENE)


@rpc("authority", "reliable", "call_local")
func _back_to_lobby() -> void:
	state = State.LOBBY
	slots = []
	get_tree().change_scene_to_file(MENU_SCENE)


# --- Connection events ----------------------------------------------------

func _on_connected() -> void:
	_hello.rpc_id(1, local_name)


func _on_connection_failed() -> void:
	leave.call_deferred(true, "Couldn't reach the host")


func _on_server_disconnected() -> void:
	leave.call_deferred(true, "The host left")


func _on_peer_connected(_peer: int) -> void:
	pass  # Clients announce themselves with _hello.


func _on_peer_disconnected(peer: int) -> void:
	if not is_host():
		return
	if state == State.LOBBY:
		lobby.remove_player(peer)
		_sync_lobby.rpc(lobby.to_dict())
	elif state == State.IN_MATCH:
		lobby.remove_player(peer)
		player_left.emit(peer)
