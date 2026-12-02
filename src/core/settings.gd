extends Node
## Player settings, an autoload ("Settings"): audio volumes, display, camera,
## on-screen help and rebound controls, saved to user://settings.cfg. Also sets up the audio
## buses, builds the sound effects on a worker thread at startup, tracks
## whether the player last used a gamepad or the keyboard (for button
## prompts), and toggles fullscreen with F11 anywhere.
##
## Presentation only: nothing here reaches the simulation.

signal changed

const PATH := "user://settings.cfg"

## Every setting: key -> [section, label, default, min, max, step]. Bools
## have no range. The settings screen is built from this table, in order.
const DEFS := {
	"master_volume": ["Audio", "Master volume", 0.8, 0.0, 1.0, 0.05],
	"sfx_volume": ["Audio", "Effects", 1.0, 0.0, 1.0, 0.05],
	"crowd_volume": ["Audio", "Crowd", 0.7, 0.0, 1.0, 0.05],
	"ui_volume": ["Audio", "Menus", 0.7, 0.0, 1.0, 0.05],
	"camera_fov": ["Camera", "Field of view", 75.0, 60.0, 100.0, 1.0],
	"camera_distance": ["Camera", "Distance", 5.6, 4.0, 9.0, 0.1],
	"camera_height": ["Camera", "Height", 3.0, 2.7, 5.0, 0.1],
	"camera_swivel": ["Camera", "Swivel speed", 5.0, 2.0, 10.0, 0.5],
	"ball_cam_default": ["Camera", "Ball cam on at kickoff", false],
	"show_hints": ["Help", "Button hints", true],
	"show_ball_marker": ["Help", "Off-screen ball marker", true],
	"show_name_tags": ["Help", "Name tags", true],
	"fullscreen": ["Display", "Fullscreen (F11)", false],
	"vsync": ["Display", "V-sync", true],
	"show_fps": ["Display", "Show FPS", false],
}

## Actions players can rebind (the Controls screen).
const REBINDABLE: Array[StringName] = [
	&"push", &"brake", &"steer_left", &"steer_right", &"stick_up", &"stick_down",
	&"jump", &"boost", &"air_roll", &"flip", &"grab", &"grind", &"kick",
	&"ball_cam", &"scoreboard", &"pause", &"reset_skater",
]
const BINDINGS_SECTION := "bindings"

## Where settings are saved (tests point it elsewhere).
var config_path := PATH
var _values := {}
var _config := ConfigFile.new()
var _warm_task := -1
var _fps: Label
## The player last touched a gamepad (true) or the keyboard/mouse (false).
var using_pad := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key: String in DEFS:
		_values[key] = DEFS[key][2]
	_config.load(config_path)
	for key: String in DEFS:
		var section: String = DEFS[key][0].to_lower()
		if _config.has_section_key(section, key):
			_values[key] = _coerce(key, _config.get_value(section, key))
	using_pad = not Input.get_connected_joypads().is_empty()
	_apply_saved_bindings()
	_make_buses()
	_make_fps_counter()
	apply()
	if DisplayServer.get_name() != "headless":
		_warm_task = WorkerThreadPool.add_task(Sfx.warm_up, false, "Build sound effects")


func _exit_tree() -> void:
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)


func get_value(key: String) -> Variant:
	return _values.get(key, DEFS[key][2] if DEFS.has(key) else null)


func set_value(key: String, value: Variant) -> void:
	if not DEFS.has(key):
		return
	value = _coerce(key, value)
	if _values.get(key) == value:
		return
	_values[key] = value
	_config.set_value(DEFS[key][0].to_lower(), key, value)
	_config.save(config_path)
	apply()
	changed.emit()


## Puts every setting back to its default (bindings stay; see
## [method reset_bindings]).
func reset_all() -> void:
	for key: String in DEFS:
		_values[key] = DEFS[key][2]
	for section in _config.get_sections():
		if section != BINDINGS_SECTION:
			_config.erase_section(section)
	_config.save(config_path)
	apply()
	changed.emit()


## Applies audio and display settings (cameras read theirs in PlayerView).
func apply() -> void:
	_set_bus_volume(&"Master", get_value("master_volume"))
	_set_bus_volume(Sfx.BUS_SFX, get_value("sfx_volume"))
	_set_bus_volume(Sfx.BUS_CROWD, get_value("crowd_volume"))
	_set_bus_volume(Sfx.BUS_UI, get_value("ui_volume"))
	if _fps:
		_fps.visible = get_value("show_fps")
	if DisplayServer.get_name() == "headless":
		return
	var want_full: bool = get_value("fullscreen")
	var mode := DisplayServer.window_get_mode()
	var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if want_full != is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_full else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("vsync") else DisplayServer.VSYNC_DISABLED)


func _process(_delta: float) -> void:
	if _fps and _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()


## Whether [param inp]'s player is on a gamepad, for button names: its own
## device in split-screen, else whatever was touched last.
func pad_for(inp: PlayerInput) -> bool:
	if inp == null or inp.device == PlayerInput.DEVICE_ANY:
		return using_pad
	return inp.device != PlayerInput.DEVICE_KEYBOARD


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F11:
		set_value("fullscreen", not get_value("fullscreen"))
		get_viewport().set_input_as_handled()


## Camera settings onto [param cam]. Height can't go below the look point
## (the base tilt would point level or up), and the FOV keeps widening by
## the same amount with speed.
func apply_camera(cam: ChaseCamera) -> void:
	var fov: float = get_value("camera_fov")
	var widen := cam.max_fov - cam.base_fov
	cam.base_fov = fov
	cam.max_fov = fov + widen
	cam.distance = get_value("camera_distance")
	cam.height = maxf(get_value("camera_height"), cam.look_height + 0.1)
	cam.follow_sharpness = get_value("camera_swivel")


func _coerce(key: String, value: Variant) -> Variant:
	var d: Array = DEFS[key]
	if d[2] is bool:
		return bool(value)
	return clampf(float(value), d[3], d[4])


# --- Bindings ----------------------------------------------------------------

## Whether [param e] is a gamepad event (else keyboard or mouse).
static func is_pad_event(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion


## Makes [param event] the only keyboard/mouse binding (or, for a gamepad
## event, the only gamepad binding) of [param action], and saves it.
func rebind(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		return
	var pad := is_pad_event(event)
	_set_binding(action, event, pad)
	_config.set_value(BINDINGS_SECTION, "%s_%s" % [action, "pad" if pad else "keys"], event)
	_config.save(config_path)
	changed.emit()


## Every binding back to the game's defaults.
func reset_bindings() -> void:
	InputMap.load_from_project_settings()
	if _config.has_section(BINDINGS_SECTION):
		_config.erase_section(BINDINGS_SECTION)
	_config.save(config_path)
	changed.emit()


func _set_binding(action: StringName, event: InputEvent, pad: bool) -> void:
	for e in InputMap.action_get_events(action):
		if is_pad_event(e) == pad:
			InputMap.action_erase_event(action, e)
	InputMap.action_add_event(action, event)


func _apply_saved_bindings() -> void:
	if not _config.has_section(BINDINGS_SECTION):
		return
	for key in _config.get_section_keys(BINDINGS_SECTION):
		var cut := key.rfind("_")
		var action := StringName(key.left(cut))
		var e: Variant = _config.get_value(BINDINGS_SECTION, key)
		if e is InputEvent and InputMap.has_action(action) and REBINDABLE.has(action):
			_set_binding(action, e, is_pad_event(e))


func _make_fps_counter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fps = Label.new()
	_fps.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps.position = Vector2(-110, 8)
	_fps.add_theme_font_size_override(&"font_size", 16)
	_fps.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_fps.add_theme_constant_override(&"outline_size", 4)
	_fps.visible = false
	layer.add_child(_fps)


func _make_buses() -> void:
	for bus in [Sfx.BUS_SFX, Sfx.BUS_CROWD, Sfx.BUS_UI]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")


func _set_bus_volume(bus: StringName, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, linear <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.001)))
