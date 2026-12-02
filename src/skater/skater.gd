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
	":sim_ticks",
	":seg_rot",
	":flip_trick",
	":flip_left",
	":grab_trick",
	":grab_time",
	":grab_release_left",
	":hold_trick",
	":hold_time",
	":balance",
	":balance_vel",
	":combo_keys",
	":combo_points",
	":recent_keys",
	":recent_ticks",
	":banks",
	":last_bank_boost",
	":last_bank_score",
	":bails",
	":grind_rail",
	":grind_s",
	":grind_dir",
	":grind_cooldown",
	":kick_window",
	":kick_cooldown",
	":knocked_left",
	":immune_left",
	":knockdowns",
	":frozen",
	":touching_ball",
	":whack_left",
	":whack_dir",
	":whack_hit",
	":fakie",
	":pitch_lead",
]
const INPUT_PROPERTIES: Array[String] = [
	"Input:steer",
	"Input:push",
	"Input:brake",
	"Input:buttons",
]

@export var tuning: SkaterTuning
## Button tricks this skater can do. Every peer must use the same book.
@export var trick_book: TrickBook
## 0 = team A (defends -Z), 1 = team B (defends +Z).
@export var team: int = 0
## Shown on name tags and the scoreboard. Presentation only: not synced,
## never read by the simulation.
var display_name: String = ""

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

# --- Tricks & combo (TrickSystem, DESIGN §5) ---------------------------
# Arrays here are replaced, never changed in place: netfox's history keeps
# references to them.
## Ticks simulated, a clock for the repeat penalty.
var sim_ticks: int = 0
## Rotation so far in this air segment, about the board's own axes (rad):
## x pitch (body flips), y yaw (spins), z roll.
var seg_rot: Vector3 = Vector3.ZERO
## TrickBook index of the flip playing, or -1.
var flip_trick: int = -1
## Seconds until the flip finishes.
var flip_left: float = 0.0
## TrickBook index of the grab being held, or -1.
var grab_trick: int = -1
var grab_time: float = 0.0
## Seconds since letting go of a grab during which landing still bails.
var grab_release_left: float = 0.0
## TrickBook index of the grind or manual in progress, or -1.
var hold_trick: int = -1
var hold_time: float = 0.0
## Balance meter for grinds and manuals, -1..1. Past either end is a bail.
var balance: float = 0.0
var balance_vel: float = 0.0
## The combo so far: trick keys (see ComboRules) and the points each scored,
## already weighted by launch type and repeats.
var combo_keys: PackedInt32Array = PackedInt32Array()
var combo_points: PackedFloat32Array = PackedFloat32Array()
## Tricks from recently banked combos, for the repeat penalty, and the
## [member sim_ticks] they banked at.
var recent_keys: PackedInt32Array = PackedInt32Array()
var recent_ticks: PackedInt32Array = PackedInt32Array()
## Combos landed so far, and what the last one paid. Presentation watches
## these.
var banks: int = 0
var last_bank_boost: float = 0.0
var last_bank_score: float = 0.0
## Combos lost to bails so far.
var bails: int = 0

# --- Grinding (SkaterMotor) ---------------------------------------------
## Index of the rail being ground in GrindRail.all(), or -1.
var grind_rail: int = -1
## Arc length along the rail (m).
var grind_s: float = 0.0
## +1 travelling toward increasing arc length, -1 the other way.
var grind_dir: float = 1.0
## Seconds before a rail can be locked onto again.
var grind_cooldown: float = 0.0

# --- Soccer & contact (SoccerMatch, Contacts, DESIGN §6–7) ------------------
## Seconds left in which a kick press can still connect with the ball.
var kick_window: float = 0.0
## Seconds before kick can be pressed again.
var kick_cooldown: float = 0.0
## Seconds left knocked off the board (no control, doesn't touch the ball).
var knocked_left: float = 0.0
## Seconds left of knockdown immunity after getting back up.
var immune_left: float = 0.0
## Times knocked down so far. Presentation watches this.
var knockdowns: int = 0
## Held at the kickoff spot during the countdown.
var frozen: bool = false
## Touching the ball last tick (the extra hit punch only comes on first
## contact).
var touching_ball: bool = false
## Board whack (second jump with the stick tilted): seconds left of the
## swing, the direction it swings, and whether it has hit the ball yet.
var whack_left: float = 0.0
var whack_dir: Vector3 = Vector3.ZERO
var whack_hit: bool = false
## Riding fakie: the tail leads instead of the nose. Set on the ground from
## the direction of travel; in the air see [method lead_sign].
var fakie: bool = false
## Which end air pitch is relative to (+1 nose, -1 tail). Follows the
## leading end, but latched while the stick pitches so spinning past 90°
## mid-flip doesn't reverse the flip.
var pitch_lead: float = 1.0

# Debug reset requested from outside the tick loop; applied on the next tick
# so the rollback history sees it. Not part of the synced state.
var _pending_reset: Variant = null

@onready var input: PlayerInput = $Input
@onready var _rollback: RollbackSynchronizer = $RollbackSynchronizer
@onready var _interpolator: TickInterpolator = $TickInterpolator


func _ready() -> void:
	if tuning == null:
		tuning = SkaterTuning.new()
	if trick_book == null:
		trick_book = load("res://data/tricks/trick_book.tres")
	boost = tuning.kickoff_boost
	# Both nodes process their settings deferred, after this runs.
	_rollback.state_properties = STATE_PROPERTIES.duplicate()
	_rollback.input_properties = INPUT_PROPERTIES.duplicate()
	_rollback.set_schema(NetSchema.for_state(self, STATE_PROPERTIES))
	_interpolator.properties = [":global_transform"]


func _rollback_tick(delta: float, tick: int, is_fresh: bool) -> void:
	simulate(delta)
	ticked.emit(tick, is_fresh)


## Advances this skater by one tick of [param dt] seconds.
func simulate(dt: float) -> void:
	if _pending_reset != null:
		reset_to(_pending_reset)
		_pending_reset = null
	if frozen:
		velocity = Vector3.ZERO
		prev_buttons = input.buttons
		return
	kick_cooldown = maxf(kick_cooldown - dt, 0.0)
	kick_window = maxf(kick_window - dt, 0.0)
	immune_left = maxf(immune_left - dt, 0.0)
	whack_left = maxf(whack_left - dt, 0.0)
	if knocked_left > 0.0:
		SkaterMotor.knocked_step(self, tuning, dt)
		knocked_left = maxf(knocked_left - dt, 0.0)
		if knocked_left == 0.0:
			immune_left = tuning.knockdown_immunity
	else:
		SkaterMotor.step(self, input, tuning, dt)
		TrickSystem.step(self, input, tuning, dt)
		if just_pressed(PlayerInput.KICK) and kick_cooldown <= 0.0:
			kick_window = tuning.kick_window
			kick_cooldown = tuning.kick_cooldown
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


## +1 when the nose leads, -1 when the tail does (fakie). In the air every
## half spin since takeoff swaps the ends, so after a 180 the tail leads.
func lead_sign() -> float:
	return -1.0 if fakie != _air_spin_flipped() else 1.0


## The leading end of the board: "forward" for boost, pushing, kicks and
## whacks, whichever way the board is facing.
func lead() -> Vector3:
	return nose() * lead_sign()


## Makes the nose ([code]true[/code]) or the tail the leading end.
func set_lead(nose_leads: bool) -> void:
	fakie = (not nose_leads) != _air_spin_flipped()


func _air_spin_flipped() -> bool:
	return not grounded and not is_grinding() and posmod(roundi(seg_rot.y / PI), 2) == 1


func is_boosting() -> bool:
	return input.is_held(PlayerInput.BOOST) and boost > 0.0


func is_whacking() -> bool:
	return whack_left > 0.0


func is_knocked_down() -> bool:
	return knocked_left > 0.0


## Mid-combo for a Ball Touch: in the air, grinding or manualing.
func is_tricking() -> bool:
	return not grounded or is_grinding() or is_manualing()


## Center of the skater's body, for contacts.
func body_center() -> Vector3:
	return global_position + up() * 0.9


func is_grinding() -> bool:
	return grind_rail >= 0


func is_manualing() -> bool:
	return hold_trick >= 0 and grind_rail < 0


## A grind or manual whose balance has tipped past either end.
func balance_failed() -> bool:
	return hold_trick >= 0 and absf(balance) >= 1.0


func in_combo() -> bool:
	return not combo_keys.is_empty() or hold_trick >= 0 or grab_trick >= 0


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
	TrickSystem.clear(self)
	grind_rail = -1
	grind_s = 0.0
	grind_dir = 1.0
	grind_cooldown = 0.0
	kick_window = 0.0
	kick_cooldown = 0.0
	knocked_left = 0.0
	immune_left = 0.0
	frozen = false
	touching_ball = false
	whack_left = 0.0
	whack_dir = Vector3.ZERO
	whack_hit = false
	fakie = false
	pitch_lead = 1.0
	if is_node_ready():
		_interpolator.teleport()
