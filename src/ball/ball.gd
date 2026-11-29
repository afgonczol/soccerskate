class_name Ball
extends CharacterBody3D
## The ball (docs/DESIGN.md §6): big, floaty and bouncy, with custom physics
## instead of a RigidBody so netfox can rewind and re-simulate it.
##
## It runs in [method _rollback_tick] after the skaters (it comes after them
## in the scene tree) and only moves itself: hits, kicks and goals are
## SoccerMatch's job, which ticks after it. Everything a tick touches is in
## [constant STATE_PROPERTIES].

signal ticked(tick: int, is_fresh: bool)

const STATE_PROPERTIES: Array[String] = [
	":global_transform",
	":velocity",
	":spin",
	":frozen",
	":exploded",
	":bounces",
	":last_toucher",
	":last_touch_tick",
	":last_touch_style",
]

@export var tuning: BallTuning

# --- Simulation state ---------------------------------------------------
## Angular velocity (rad/s, world space). Comes from surface friction and
## changes how the ball bounces.
var spin: Vector3 = Vector3.ZERO
## Held in place (kickoff countdown, after a goal).
var frozen: bool = false
## Blown up by a goal: hidden until the next kickoff.
var exploded: bool = false
## Hard bounces so far. Presentation watches this for effects.
var bounces: int = 0
## Index (in SoccerMatch.skaters) of the last skater to touch the ball, -1
## for none, the match tick it happened at, and whether it was a mid-combo
## Ball Touch (for style goals).
var last_toucher: int = -1
var last_touch_tick: int = 0
var last_touch_style: bool = false

## Presentation hint, not simulation state: false while a goal has blown
## the ball up in this peer's prediction but the host hasn't confirmed it
## (MatchEvents), so the ball stays visible in case it's corrected away.
var explosion_confirmed: bool = true

var _pending_reset: Variant = null

@onready var _rollback: RollbackSynchronizer = get_node_or_null(^"RollbackSynchronizer")
@onready var _interpolator: TickInterpolator = get_node_or_null(^"TickInterpolator")


func _ready() -> void:
	if tuning == null:
		tuning = BallTuning.new()
	var shape := get_node_or_null(^"Collision") as CollisionShape3D
	if shape and shape.shape is SphereShape3D:
		(shape.shape as SphereShape3D).radius = tuning.radius
	if _rollback:
		_rollback.state_properties = STATE_PROPERTIES.duplicate()
		_rollback.set_schema(NetSchema.for_state(self, STATE_PROPERTIES))
	if _interpolator:
		_interpolator.properties = [":global_transform"]


func _rollback_tick(delta: float, tick: int, is_fresh: bool) -> void:
	simulate(delta)
	ticked.emit(tick, is_fresh)


func radius() -> float:
	return tuning.radius


## Advances the ball one tick of [param dt] seconds.
func simulate(dt: float) -> void:
	if _pending_reset != null:
		reset_to(_pending_reset)
		_pending_reset = null
	if frozen:
		velocity = Vector3.ZERO
		spin = Vector3.ZERO
		return
	var t := tuning
	velocity.y -= t.gravity * dt
	velocity *= exp(-t.air_drag * dt)

	var contact := Vector3.ZERO
	var motion := velocity * dt
	for i in KinematicMover.MAX_SLIDES:
		if motion.length_squared() < 1e-10:
			break
		var hit := move_and_collide(motion)
		if hit == null:
			break
		var n := hit.get_normal()
		if velocity.dot(n) < 0.0:
			_bounce(n, Surface.kind_of(hit.get_collider()))
			contact = n
		motion = hit.get_remainder().slide(n)

	if contact != Vector3.ZERO and t.roll_decel > 0.0:
		var vn := velocity.dot(contact)
		var vt := (velocity - contact * vn).move_toward(Vector3.ZERO, t.roll_decel * dt)
		velocity = vt + contact * vn
	velocity = velocity.limit_length(t.max_speed)
	if spin.length_squared() > 1e-8:
		global_basis = (Basis(spin.normalized(), spin.length() * dt) * global_basis).orthonormalized()


## Rocket League's ball bounce: restitution along the normal, and friction
## on the contact point's slip (travel plus spin), which trades between the
## ball's speed and its spin. Slow impacts don't bounce, they roll.
func _bounce(n: Vector3, kind: int) -> void:
	var t := tuning
	var vn := velocity.dot(n)
	var v_perp := n * vn
	var slip := velocity - v_perp + t.radius * n.cross(spin)
	var e := 0.0
	if -vn > t.rest_speed:
		e = t.fence_bounce if kind == Surface.Kind.FENCE or kind == Surface.Kind.CEILING else t.bounce
		bounces += 1
	var dv_para := Vector3.ZERO
	var slip_speed := slip.length()
	if slip_speed > 1e-4:
		dv_para = -minf(1.0, t.friction_slip_limit * absf(vn) / slip_speed) * t.surface_friction * slip
	velocity += -(1.0 + e) * v_perp + dv_para
	# A solid sphere: the friction impulse turns it by 5 / (2r) per m/s.
	spin = (spin + 2.5 / t.radius * dv_para.cross(n)).limit_length(t.max_spin)


## Moves the ball by [param offset] without passing through walls (used to
## push it out of a skater).
func nudge(offset: Vector3) -> void:
	move_and_collide(offset)


## Asks for a [method reset_to] on the next tick (from outside the tick loop).
func request_reset(pos: Vector3) -> void:
	_pending_reset = pos


## Puts the ball at rest at [param pos].
func reset_to(pos: Vector3) -> void:
	global_transform = Transform3D(Basis.IDENTITY, pos)
	velocity = Vector3.ZERO
	spin = Vector3.ZERO
	frozen = false
	exploded = false
	last_toucher = -1
	last_touch_tick = 0
	last_touch_style = false
	if _interpolator and is_node_ready():
		_interpolator.teleport()
