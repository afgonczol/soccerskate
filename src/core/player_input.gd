class_name PlayerInput
extends Node
## One input type for every source: a local device, the network, a bot brain
## or a replay (docs/DESIGN.md §12). The simulation only ever reads these
## properties, so it never knows where they came from.
##
## The four input properties are synced by the skater's RollbackSynchronizer.
## Buttons are held states; the simulation detects presses itself by comparing
## against the previous tick's buttons, which keeps edges correct under
## rollback and input prediction.

## Which local device a LOCAL input reads. Joypads are 0 and up.
const DEVICE_ANY := -1
const DEVICE_KEYBOARD := -2

enum Source {
	## Read the InputMap (keyboard, mouse and any joypad) every tick loop.
	LOCAL,
	## Leave the properties alone; bots, tests and replays set them.
	EXTERNAL,
}

const JUMP := 1 << 0
const FLIP := 1 << 1
const GRAB := 1 << 2
const GRIND := 1 << 3
const KICK := 1 << 4
const BOOST := 1 << 5
const AIR_ROLL := 1 << 6

const _BUTTON_ACTIONS := {
	JUMP: &"jump",
	FLIP: &"flip",
	GRAB: &"grab",
	GRIND: &"grind",
	KICK: &"kick",
	BOOST: &"boost",
	AIR_ROLL: &"air_roll",
}

@export var source: Source = Source.LOCAL
## LOCAL only: DEVICE_ANY reads every device (single player),
## DEVICE_KEYBOARD only the keyboard and mouse, 0+ only that joypad
## (split-screen). The bindings are the same input map either way.
@export var device: int = DEVICE_ANY

## Left stick. x: right is +1. y: up/forward is +1.
var steer: Vector2 = Vector2.ZERO
## Accelerate, 0..1.
var push: float = 0.0
## Brake / powerslide, 0..1.
var brake: float = 0.0
## Bitmask of held buttons (JUMP, FLIP, ...).
var buttons: int = 0

# Presentation-only input from the same device (not synced, never read by
# the simulation): camera look and the ball-cam toggle.
## Right stick. x: right is +1. y: down is +1.
var look: Vector2 = Vector2.ZERO
## Ball cam on/off, flipped by the ball_cam action.
var ball_cam: bool = false
var _ball_cam_was_down := false


func _ready() -> void:
	NetworkTime.before_tick_loop.connect(_gather)


func is_held(button: int) -> bool:
	return buttons & button != 0


func set_values(p_steer: Vector2, p_push: float, p_brake: float, p_buttons: int) -> void:
	steer = p_steer
	push = p_push
	brake = p_brake
	buttons = p_buttons


func clear() -> void:
	set_values(Vector2.ZERO, 0.0, 0.0, 0)


func _gather() -> void:
	if source != Source.LOCAL or not is_multiplayer_authority():
		return
	steer = Vector2(strength(&"steer_right") - strength(&"steer_left"), strength(&"stick_up") - strength(&"stick_down"))
	steer = steer.limit_length(1.0)
	push = strength(&"push")
	brake = strength(&"brake")
	var held := 0
	for button: int in _BUTTON_ACTIONS:
		if strength(_BUTTON_ACTIONS[button]) > 0.5:
			held |= button
	buttons = held
	look = Vector2(strength(&"cam_right") - strength(&"cam_left"), strength(&"cam_down") - strength(&"cam_up"))
	var cam_down := strength(&"ball_cam") > 0.5
	if cam_down and not _ball_cam_was_down:
		ball_cam = not ball_cam
	_ball_cam_was_down = cam_down


## How far [param action] is pressed on this input's device, 0..1.
func strength(action: StringName) -> float:
	if device == DEVICE_ANY:
		return Input.get_action_strength(action)
	var deadzone := InputMap.action_get_deadzone(action)
	var best := 0.0
	for e in InputMap.action_get_events(action):
		best = maxf(best, _event_strength(e, deadzone))
	return best


func _event_strength(e: InputEvent, deadzone: float) -> float:
	if device == DEVICE_KEYBOARD:
		if e is InputEventKey:
			return 1.0 if Input.is_physical_key_pressed((e as InputEventKey).physical_keycode) else 0.0
		if e is InputEventMouseButton:
			return 1.0 if Input.is_mouse_button_pressed((e as InputEventMouseButton).button_index) else 0.0
		return 0.0
	if e is InputEventJoypadButton:
		return 1.0 if Input.is_joy_button_pressed(device, (e as InputEventJoypadButton).button_index) else 0.0
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		var v := Input.get_joy_axis(device, m.axis) * signf(m.axis_value)
		return clampf((v - deadzone) / maxf(1.0 - deadzone, 0.01), 0.0, 1.0)
	return 0.0
