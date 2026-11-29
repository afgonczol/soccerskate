class_name Skater
extends CharacterBody3D
## A skater in the simulation. The node's origin is the board's contact
## point, its basis is the board: +Y is the board's up (the surface normal
## while riding) and the nose points along -Z.
##
## All behaviour runs in [method _rollback_tick], which netfox calls once per
## 60 Hz tick (and again for past ticks when it rewinds). Everything the tick
## reads or writes lives in the state properties listed in
## [constant STATE_PROPERTIES], so any tick can be re-run.

## Emitted after every simulated tick, including re-simulations during
## rollback ([param is_fresh] is false for those). For netcode diagnostics.
signal ticked(tick: int, is_fresh: bool)

## Properties the RollbackSynchronizer records and restores, relative to this
## node. Keep in sync with the variables below.
const STATE_PROPERTIES: Array[String] = [
	":global_transform",
	":velocity",
	":ang_vel",
	":boost",
	":grounded",
	":surface_kind",
	":launch_kind",
	":air_time",
	":jumps_used",
	":jump_hold_left",
	":landings",
	":last_landing_clean",
	":prev_buttons",
]
const INPUT_PROPERTIES: Array[String] = [
	"Input:steer",
	"Input:push",
	"Input:brake",
	"Input:buttons",
]

@export var tuning: SkaterTuning

# --- Simulation state ---------------------------------------------------
## Angular velocity in the air, in the board's local frame (rad/s):
## x pitch, y yaw, z roll.
var ang_vel: Vector3 = Vector3.ZERO
var boost: float = 0.0
var grounded: bool = false
## Surface.Kind of the ground under the board (valid while grounded).
var surface_kind: int = Surface.Kind.FLAT
## Surface.Kind the skater last left the ground from: RAMP or FLAT. Sets the
## value of tricks in this air (DESIGN §5).
var launch_kind: int = Surface.Kind.FLAT
## Seconds since leaving the ground (0 while grounded).
var air_time: float = 0.0
## Jumps used since leaving the ground (0, 1 or 2).
var jumps_used: int = 0
## Seconds left in which holding jump still adds height.
var jump_hold_left: float = 0.0
## Number of landings so far. Presentation watches this to react to them.
var landings: int = 0
## Whether the most recent landing was clean (false = bailed).
var last_landing_clean: bool = true
## Input buttons on the previous tick, for press detection.
var prev_buttons: int = 0

# Debug reset requested from outside the tick loop; applied on the next tick
# so the rollback history sees it. Not part of the synced state.
var _pending_reset: Variant = null

@onready var input: PlayerInput = $Input
@onready var _rollback: RollbackSynchronizer = $RollbackSynchronizer
@onready var _interpolator: TickInterpolator = $TickInterpolator


func _ready() -> void:
	if tuning == null:
		tuning = SkaterTuning.new()
	boost = tuning.kickoff_boost
	# Both nodes process their settings deferred, after this runs.
	_rollback.state_properties = STATE_PROPERTIES.duplicate()
	_rollback.input_properties = INPUT_PROPERTIES.duplicate()
	_interpolator.properties = [":global_transform"]


func _rollback_tick(delta: float, tick: int, is_fresh: bool) -> void:
	simulate(delta)
	ticked.emit(tick, is_fresh)


## Advances this skater by one tick of [param dt] seconds.
func simulate(dt: float) -> void:
	if _pending_reset != null:
		reset_to(_pending_reset)
		_pending_reset = null
	SkaterMotor.step(self, input, tuning, dt)
	prev_buttons = input.buttons


## True on the tick [param button] went from released to held.
func just_pressed(button: int) -> bool:
	return input.buttons & button != 0 and prev_buttons & button == 0


## Board nose direction.
func nose() -> Vector3:
	return -global_basis.z


## Board up direction (the surface normal while grounded).
func up() -> Vector3:
	return global_basis.y


## Signed speed along the nose (negative when rolling fakie).
func forward_speed() -> float:
	return velocity.dot(nose())


func is_boosting() -> bool:
	return input.is_held(PlayerInput.BOOST) and boost > 0.0


## Asks for a [method reset_to] on the next tick. Use this from outside the
## tick loop (debug keys, menus), since state changed between ticks is
## overwritten when netfox restores it.
func request_reset(xform: Transform3D) -> void:
	_pending_reset = xform


## Puts the skater at [param xform], at rest, ready for kickoff.
func reset_to(xform: Transform3D) -> void:
	global_transform = xform
	velocity = Vector3.ZERO
	ang_vel = Vector3.ZERO
	boost = tuning.kickoff_boost
	grounded = false
	surface_kind = Surface.Kind.FLAT
	launch_kind = Surface.Kind.FLAT
	air_time = 0.0
	jumps_used = 0
	jump_hold_left = 0.0
	prev_buttons = 0
	if is_node_ready():
		_interpolator.teleport()
