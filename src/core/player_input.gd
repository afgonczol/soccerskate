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

## Left stick. x: right is +1. y: up/forward is +1.
var steer: Vector2 = Vector2.ZERO
## Accelerate, 0..1.
var push: float = 0.0
## Brake / powerslide, 0..1.
var brake: float = 0.0
## Bitmask of held buttons (JUMP, FLIP, ...).
var buttons: int = 0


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
	steer = Input.get_vector(&"steer_left", &"steer_right", &"stick_down", &"stick_up")
	push = Input.get_action_strength(&"push")
	brake = Input.get_action_strength(&"brake")
	var held := 0
	for button: int in _BUTTON_ACTIONS:
		if Input.is_action_pressed(_BUTTON_ACTIONS[button]):
			held |= button
	buttons = held
