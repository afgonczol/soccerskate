extends Control
## Title menu and online lobby (docs/DESIGN.md §13): Play (a local match
## against bots or a friend in split-screen, or Freeskate), Online (host, or
## join by address, optionally with simulated lag), Settings, Controls and
## Quit; then, online, pick teams and, as host, the team size and bot fill,
## and start. Works with a mouse, the keyboard or a gamepad (D-pad/stick to
## move, A to pick, B to go back). The Urban Lot turns slowly behind it.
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
const BACKDROP_SCENE := "res://src/arena/levels/urban_lot.tscn"

static var _cli_done := false
## The page last shown, so coming back from a match lands on it.
static var _last_page := "main"

var _root: VBoxContainer
var _page := "main"
var _shown_state := -1
var _name: LineEdit
var _host_port: SpinBox
var _address: LineEdit
var _join_port: SpinBox
var _latency: SpinBox
var _loss: SpinBox
var _config := ConfigFile.new()
var _backdrop_cam: Camera3D
var _orbit := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_add_backdrop()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	_root = VBoxContainer.new()
	_root.custom_minimum_size = Vector2(600, 0)
	_root.add_theme_constant_override(&"separation", 12)
	panel.add_child(_root)
	_config.load(CONFIG_PATH)
	LocalSetup.load_saved()
	_page = _last_page if _last_page in ["main", "play", "online"] else "main"
	Net.lobby_changed.connect(_rebuild)
	_rebuild()
	if not _cli_done:
		_cli_done = true
		_run_cli.call_deferred()


## The arena behind the menu, seen from a camera circling high above the
## bowl, with a dark gradient over it so the menu reads.
func _add_backdrop() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if DisplayServer.get_name() == "headless" or Net.cli.has("autostart") or Net.cli.has("autoplay"):
		return
	var level: Node3D = (load(BACKDROP_SCENE) as PackedScene).instantiate()
	var world := Node3D.new()
	world.name = "Backdrop"
	world.add_child(level)
	_backdrop_cam = Camera3D.new()
	_backdrop_cam.fov = 60.0
	_backdrop_cam.far = 3000.0
	world.add_child(_backdrop_cam)
	add_child(world)
	_backdrop_cam.make_current()
	bg.visible = false
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.03, 0.05, 0.25))
	grad.set_color(1, Color(0.02, 0.03, 0.05, 0.85))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.1, 1.1)
	shade.texture = tex
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)


func _process(delta: float) -> void:
	if Net.state != _shown_state:
		_rebuild()
	if Net.is_host() and Net.state == Net.State.LOBBY and Net.cli.has("autostart"):
		if Net.lobby.players.size() >= int(Net.cli["autostart"]) and Net.lobby.can_start():
			Net.start_match()
	if _backdrop_cam:
		_orbit += delta * 0.04
		var p := Vector3(sin(_orbit) * 70.0, 34.0, cos(_orbit) * 92.0)
		_backdrop_cam.look_at_from_position(p, Vector3(0, 4, 0), Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and Net.state == Net.State.OFFLINE and _page != "main":
		_go("main")
		get_viewport().set_input_as_handled()


func _go(page: String) -> void:
	_page = page
	_last_page = page
	_rebuild()


func _rebuild() -> void:
	_shown_state = Net.state
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_title()
	match Net.state:
		Net.State.OFFLINE:
			match _page:
				"play":
					_build_play()
				"online":
					_build_online()
				"settings":
					_build_panel(SettingsPanel.new())
				"controls":
					_build_panel(ControlsPanel.new())
				_:
					_build_main()
		Net.State.CONNECTING:
			_label("Connecting…", 22)
			_button(_root, "Cancel", func() -> void: Net.leave(false))
			UiKit.focus_first(_root)
		Net.State.LOBBY, Net.State.IN_MATCH:
			_build_lobby()
			UiKit.focus_first(_root)


func _title() -> void:
	var t := _label("GOAL KICKFLIP", 52)
	t.add_theme_color_override(&"font_color", Palette.TEAM_A.lightened(0.3))
	if _page == "main" and Net.state == Net.State.OFFLINE:
		var sub := _label("Rocket-powered skateboard soccer", 18)
		sub.modulate = Color(1, 1, 1, 0.7)


# --- Main page ----------------------------------------------------------------

func _build_main() -> void:
	if not Net.last_end_reason.is_empty():
		var err := _label(Net.last_end_reason, 18)
		err.add_theme_color_override(&"font_color", Color(1, 0.55, 0.45))
	var name_row := _row()
	_row_label(name_row, "Name")
	_name = LineEdit.new()
	_name.text = _config.get_value("player", "name", "Player")
	_name.max_length = 16
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_changed.connect(func(_t: String) -> void: _save())
	name_row.add_child(_name)
	# Play takes the first focus, not the name field.
	var play := _button(_root, "Play", _go.bind("play"))
	_button(_root, "Online", _go.bind("online"))
	_button(_root, "Settings", _go.bind("settings"))
	_button(_root, "Controls", _go.bind("controls"))
	_button(_root, "Quit", func() -> void: get_tree().quit())
	UiKit.grab_later(play)


func _build_panel(panel: Control) -> void:
	_root.add_child(panel)
	panel.connect(&"back", _go.bind("main"))


# --- Play (local) -----------------------------------------------------------------

func _build_play() -> void:
	var freeskate := LocalSetup.mode == LocalSetup.Mode.FREESKATE
	var mode_row := _row()
	_row_label(mode_row, "Mode")
	UiKit.choice(mode_row, ["Match", "Freeskate"], LocalSetup.mode, func(i: int) -> void:
		LocalSetup.mode = i
		LocalSetup.save()
		_rebuild.call_deferred())
	if freeskate:
		_hint("No clock and no opponents: learn the tricks, farm combos, shoot at an empty net. "
				+ "Hold %s for the trick list." % InputGlyphs.first(&"scoreboard", Settings.using_pad))
		var ball_row := _row()
		UiKit.check(ball_row, "Ball", LocalSetup.freeskate_ball, func(v: bool) -> void:
			LocalSetup.freeskate_ball = v
			LocalSetup.save())
		UiKit.check(ball_row, "Unlimited boost", LocalSetup.freeskate_unlimited_boost, func(v: bool) -> void:
			LocalSetup.freeskate_unlimited_boost = v
			LocalSetup.save())
		var split_row := _row()
		_row_label(split_row, "Split-screen")
		UiKit.choice(split_row, ["Off", "2 players"], 1 if LocalSetup.split else 0, func(i: int) -> void:
			LocalSetup.split = i == 1
			LocalSetup.save())
	else:
		var size_row := _row()
		_row_label(size_row, "Teams")
		UiKit.choice(size_row, ["1v1", "2v2", "3v3"], LocalSetup.team_size - 1, func(i: int) -> void:
			LocalSetup.team_size = i + 1
			LocalSetup.save())
		var len_row := _row()
		_row_label(len_row, "Length")
		var lengths := [2.0, 3.0, 5.0, 10.0]
		var picked := lengths.find(LocalSetup.minutes)
		UiKit.choice(len_row, ["2 min", "3 min", "5 min", "10 min"], picked if picked >= 0 else 2, func(i: int) -> void:
			LocalSetup.minutes = lengths[i]
			LocalSetup.save())
		var split_row := _row()
		_row_label(split_row, "Split-screen")
		var split_pick := 0 if not LocalSetup.split else (1 if LocalSetup.split_versus else 2)
		UiKit.choice(split_row, ["Off", "Versus", "Co-op"], split_pick, func(i: int) -> void:
			LocalSetup.split = i > 0
			LocalSetup.split_versus = i != 2
			LocalSetup.save())
		_hint("Bots fill every open slot. Split-screen: two gamepads, or keyboard for player 1 and a gamepad for player 2.")
	var buttons := _row()
	var start := _button(buttons, "Start", _start_local)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(buttons, "Back", _go.bind("main"))
	UiKit.grab_later(start)


func _start_local() -> void:
	_save()
	LocalSetup.save()
	get_tree().change_scene_to_file(LOCAL_SCENE)


# --- Online: host or join -------------------------------------------------------

func _build_online() -> void:
	if not Net.last_end_reason.is_empty():
		var err := _label(Net.last_end_reason, 18)
		err.add_theme_color_override(&"font_color", Color(1, 0.55, 0.45))
	_section("Host a match")
	var host_row := _row()
	_row_label(host_row, "Port")
	_host_port = _spin(host_row, 1024, 65535, _config.get_value("net", "host_port", Net.DEFAULT_PORT))
	var host := _button(host_row, "Host", _do_host)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL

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
	_hint("Over the internet the host forwards UDP port %d, or everyone joins the same Tailscale network. Everyone needs the same build." % Net.DEFAULT_PORT)
	_button(_root, "Back", _go.bind("main"))
	UiKit.grab_later(host)


func _player_name() -> String:
	var n: String = _config.get_value("player", "name", "Player")
	return n if n.strip_edges() != "" else "Player"


func _do_host() -> void:
	_save()
	Net.host(int(_host_port.value), _player_name())
	_rebuild()


func _do_join() -> void:
	_save()
	Net.join(_address.text.strip_edges(), int(_join_port.value), _player_name(), int(_latency.value), _loss.value / 100.0)
	_rebuild()


func _save() -> void:
	if is_instance_valid(_name) and _name.is_inside_tree():
		_config.set_value("player", "name", _name.text.strip_edges())
	if is_instance_valid(_host_port) and _host_port.is_inside_tree():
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
		UiKit.choice(settings, ["1v1", "2v2", "3v3"], lobby.team_size - 1, func(i: int) -> void: Net.set_team_size(i + 1))
		var bots := _row()
		UiKit.check(bots, "Fill with bots", lobby.fill_bots, Net.set_fill_bots)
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


func _hint(text: String) -> void:
	UiKit.label(_root, text, 15, UiKit.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, 560.0)


func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.7)
	return l


func _section(text: String) -> void:
	UiKit.heading(_root, text)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	_root.add_child(row)
	return row


func _row_label(row: HBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 120
	row.add_child(l)


func _spin(row: HBoxContainer, lo: int, hi: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.custom_minimum_size.x = 110
	row.add_child(s)
	return s


func _button(parent: Container, text: String, action: Callable) -> Button:
	return UiKit.button(parent, text, action)
