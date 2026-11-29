extends Control
## Title menu and online lobby (docs/DESIGN.md §13, Phase 4): play locally,
## host, or join by address (optionally with simulated lag); then pick teams
## and, as host, the team size and bot fill, and start.
##
## Command-line shortcuts (after "--"), for testing with several instances:
##   --host[=port]  --join=address[:port]  --name=Name
##   --latency=ms --loss=0.02   (join through the lag simulator)
##   --team=A|B  --team-size=1..3  --no-bots
##   --autostart=N   host starts once N players are in
##   --autoplay      a bot drives your skater
##   --net-overlay   start with the network overlay (F2) open
##   --log=path.json --quit-after=seconds   (see NetLog)

const CONFIG_PATH := "user://player.cfg"
const LOCAL_SCENE := "res://src/main.tscn"

static var _cli_done := false

var _root: VBoxContainer
var _shown_state := -1
var _name: LineEdit
var _host_port: SpinBox
var _address: LineEdit
var _join_port: SpinBox
var _latency: SpinBox
var _loss: SpinBox
var _config := ConfigFile.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_root = VBoxContainer.new()
	_root.custom_minimum_size = Vector2(560, 0)
	_root.add_theme_constant_override(&"separation", 12)
	center.add_child(_root)
	_config.load(CONFIG_PATH)
	Net.lobby_changed.connect(_rebuild)
	_rebuild()
	if not _cli_done:
		_cli_done = true
		_run_cli.call_deferred()


func _process(_delta: float) -> void:
	if Net.state != _shown_state:
		_rebuild()
	if Net.is_host() and Net.state == Net.State.LOBBY and Net.cli.has("autostart"):
		if Net.lobby.players.size() >= int(Net.cli["autostart"]) and Net.lobby.can_start():
			Net.start_match()


func _rebuild() -> void:
	_shown_state = Net.state
	for child in _root.get_children():
		child.queue_free()
	_title()
	match Net.state:
		Net.State.OFFLINE:
			_build_offline()
		Net.State.CONNECTING:
			_label("Connecting…", 22)
			_button(_root, "Cancel", func() -> void: Net.leave(false))
		Net.State.LOBBY, Net.State.IN_MATCH:
			_build_lobby()


func _title() -> void:
	var t := _label("GOAL KICKFLIP", 52)
	t.add_theme_color_override(&"font_color", Palette.TEAM_A.lightened(0.3))


# --- Offline: local play, host, join --------------------------------------

func _build_offline() -> void:
	if not Net.last_end_reason.is_empty():
		var err := _label(Net.last_end_reason, 18)
		err.add_theme_color_override(&"font_color", Color(1, 0.55, 0.45))

	var name_row := _row()
	_row_label(name_row, "Name")
	_name = LineEdit.new()
	_name.text = _config.get_value("player", "name", "Player")
	_name.max_length = 16
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name)

	_button(_root, "Play local (vs bot, F4 for split-screen)", func() -> void:
		get_tree().change_scene_to_file(LOCAL_SCENE))

	_section("Host a match")
	var host_row := _row()
	_row_label(host_row, "Port")
	_host_port = _spin(host_row, 1024, 65535, _config.get_value("net", "host_port", Net.DEFAULT_PORT))
	_button(host_row, "Host", _do_host)

	_section("Join a match")
	var join_row := _row()
	_row_label(join_row, "Address")
	_address = LineEdit.new()
	_address.text = _config.get_value("net", "address", "127.0.0.1")
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_address)
	_join_port = _spin(join_row, 1024, 65535, _config.get_value("net", "join_port", Net.DEFAULT_PORT))
	_button(join_row, "Join", _do_join)
	var lag_row := _row()
	_row_label(lag_row, "Test lag")
	_latency = _spin(lag_row, 0, 500, 0)
	lag_row.add_child(_small_label("ms each way"))
	_loss = _spin(lag_row, 0, 50, 0)
	lag_row.add_child(_small_label("% loss"))


func _do_host() -> void:
	_save()
	Net.host(int(_host_port.value), _name.text)
	_rebuild()


func _do_join() -> void:
	_save()
	Net.join(_address.text.strip_edges(), int(_join_port.value), _name.text, int(_latency.value), _loss.value / 100.0)
	_rebuild()


func _save() -> void:
	_config.set_value("player", "name", _name.text)
	_config.set_value("net", "host_port", int(_host_port.value))
	_config.set_value("net", "address", _address.text.strip_edges())
	_config.set_value("net", "join_port", int(_join_port.value))
	_config.save(CONFIG_PATH)


# --- Lobby ----------------------------------------------------------------

func _build_lobby() -> void:
	var lobby := Net.lobby
	if Net.is_host():
		var addrs: PackedStringArray = []
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
				addrs.append(a)
		var port := (Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.get_local_port() \
				if Net.multiplayer.multiplayer_peer is ENetMultiplayerPeer else 0
		_label("Hosting on port %d. Friends join at: %s" % [port, ", ".join(addrs) if addrs else "your IP"], 16)
	else:
		_label("In the lobby. Waiting for the host to start.", 16)

	var teams := HBoxContainer.new()
	teams.add_theme_constant_override(&"separation", 16)
	_root.add_child(teams)
	var line_up := lobby.slots()
	for team in [Lobby.TEAM_A, Lobby.TEAM_B]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		teams.add_child(col)
		var head := Label.new()
		head.text = "TEAM %s" % ("A" if team == 0 else "B")
		head.add_theme_color_override(&"font_color", Palette.team_color(team))
		head.add_theme_font_size_override(&"font_size", 24)
		col.add_child(head)
		for slot in line_up:
			if slot.team != team:
				continue
			var l := Label.new()
			l.text = ("%s (you)" % slot.name) if slot.peer == Net.my_peer() else str(slot.name)
			l.modulate = Color(1, 1, 1, 0.5) if slot.peer == 0 else Color.WHITE
			col.add_child(l)
		for empty in range(lobby.count(team) + (lobby.team_size - lobby.count(team) if lobby.fill_bots else 0), lobby.team_size):
			var l := Label.new()
			l.text = "(open)"
			l.modulate = Color(1, 1, 1, 0.3)
			col.add_child(l)
		var me := lobby.find(Net.my_peer())
		if me >= 0 and lobby.players[me].team != team:
			_button(col, "Join team %s" % ("A" if team == 0 else "B"), Net.request_team.bind(team))

	if Net.is_host():
		var settings := _row()
		_row_label(settings, "Team size")
		var size_pick := OptionButton.new()
		for n in range(1, Lobby.MAX_TEAM_SIZE + 1):
			size_pick.add_item("%dv%d" % [n, n], n)
		size_pick.select(lobby.team_size - 1)
		size_pick.item_selected.connect(func(i: int) -> void: Net.set_team_size(i + 1))
		settings.add_child(size_pick)
		var bots := CheckBox.new()
		bots.text = "Fill with bots"
		bots.button_pressed = lobby.fill_bots
		bots.toggled.connect(Net.set_fill_bots)
		settings.add_child(bots)
		var start := _button(_root, "Start match", Net.start_match)
		start.disabled = not lobby.can_start()
	_button(_root, "Leave", func() -> void: Net.leave(false))


# --- Command line ---------------------------------------------------------

func _run_cli() -> void:
	var cli := Net.cli
	var player_name: String = cli.get("name", _config.get_value("player", "name", "Player"))
	if cli.has("host"):
		var port := int(cli["host"]) if str(cli["host"]).is_valid_int() else Net.DEFAULT_PORT
		if Net.host(port, player_name) == OK:
			if cli.has("team-size"):
				Net.set_team_size(int(cli["team-size"]))
			if cli.has("no-bots"):
				Net.set_fill_bots(false)
			_request_cli_team()
	elif cli.has("join"):
		var parts := str(cli["join"]).split(":")
		var port := int(parts[1]) if parts.size() > 1 else Net.DEFAULT_PORT
		Net.join(parts[0], port, player_name, int(cli.get("latency", "0")), float(cli.get("loss", "0")))
		if cli.has("team"):
			Net.lobby_changed.connect(_request_cli_team, CONNECT_ONE_SHOT)
	_rebuild()


func _request_cli_team() -> void:
	if Net.cli.has("team"):
		Net.request_team(0 if str(Net.cli["team"]).to_upper() == "A" else 1)


# --- Widgets --------------------------------------------------------------

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", size)
	_root.add_child(l)
	return l


func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.7)
	return l


func _section(text: String) -> void:
	var l := _label(text, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.modulate = Color(0.75, 0.85, 1.0)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	_root.add_child(row)
	return row


func _row_label(row: HBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 80
	row.add_child(l)


func _spin(row: HBoxContainer, lo: int, hi: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.custom_minimum_size.x = 100
	row.add_child(s)
	return s


func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)
	return b
