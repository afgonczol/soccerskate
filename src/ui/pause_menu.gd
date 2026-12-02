class_name PauseMenu
extends CanvasLayer
## The in-match menu (Esc / Start): resume, the match's own items (restart,
## rematch, leave...), settings and controls. Offline it pauses the game;
## online the match runs on, so it zeroes the local player's input while
## open instead.
##
## Also hides the mouse cursor while playing (after a moment without
## moving it) and shows it again for menus.

## Called with true when the menu opens and false when it closes.
signal toggled(open: bool)

@export var title: String = "Paused"
## Pause the whole game while open (offline only).
@export var pauses_game: bool = true
## Inputs to hold at zero while the menu is open (online, where the game
## doesn't pause).
var hold_inputs: Array[PlayerInput] = []

var _items: Array = []  # [label, Callable]
var _dim: ColorRect
var _panel: PanelContainer
var _box: VBoxContainer
var _open := false
var _held_sources := {}
var _mouse_idle := 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.theme = UiKit.theme()
	_panel.visible = false
	center.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override(&"separation", 10)
	_panel.add_child(_box)


## Adds a menu entry above Settings and Controls.
func add_item(label: String, action: Callable) -> void:
	_items.append([label, action])


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	_dim.visible = true
	_panel.visible = true
	_show_main()
	if pauses_game:
		get_tree().paused = true
	for inp in hold_inputs:
		if is_instance_valid(inp) and inp.source == PlayerInput.Source.LOCAL:
			_held_sources[inp] = inp.source
			inp.source = PlayerInput.Source.EXTERNAL
			inp.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	toggled.emit(true)


func close() -> void:
	if not _open:
		return
	_open = false
	_dim.visible = false
	_panel.visible = false
	if pauses_game:
		get_tree().paused = false
	for inp: PlayerInput in _held_sources:
		if is_instance_valid(inp):
			inp.source = _held_sources[inp]
	_held_sources.clear()
	_mouse_idle = 0.0
	toggled.emit(false)


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func _show_main() -> void:
	_clear()
	UiKit.label(_box, title, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER).custom_minimum_size.x = 340
	UiKit.button(_box, "Resume", close)
	for item: Array in _items:
		var action: Callable = item[1]
		UiKit.button(_box, item[0], func() -> void:
			close()
			action.call())
	UiKit.button(_box, "Settings", func() -> void: _show_page(SettingsPanel.new()))
	UiKit.button(_box, "Controls", func() -> void: _show_page(ControlsPanel.new()))
	UiKit.focus_first(_box)


func _show_page(page: Control) -> void:
	_clear()
	_box.add_child(page)
	page.connect(&"back", _show_main)


func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed(&"ui_cancel"):
		# Sub-pages handle their own Back first.
		close()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_idle = 0.0
		if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if _open:
		return
	_mouse_idle += delta
	if _mouse_idle > 1.5 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _exit_tree() -> void:
	if pauses_game and _open:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
