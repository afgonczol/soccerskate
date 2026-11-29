class_name Surface
extends RefCounted
## Surface tags for arena colliders (docs/DESIGN.md §5, §8). Every collider in
## the gameplay layout is tagged, because how a skater left the ground (ramp
## or flat) sets how much its tricks are worth.

enum Kind {
	## Flat ground. Jumping off it is a flat launch.
	FLAT,
	## Ramps, bowl transitions, kickers, spines. Leaving one is a ramp launch.
	RAMP,
	## Fence above the bowl. Not rideable; things bounce off it.
	FENCE,
	## Sides and backs of trick features. Not rideable; you bump into them.
	WALL,
	## Invisible ceiling barrier.
	CEILING,
}

## Physics layers (see project.godot layer names).
const LAYER_WORLD := 1 << 0
const LAYER_SKATERS := 1 << 1
const LAYER_BALL := 1 << 2
## Rails and thin features: skaters collide, the ball passes through.
const LAYER_SKATER_ONLY := 1 << 3

const _META := &"surface_kind"


static func tag(collider: Object, kind: Kind) -> void:
	collider.set_meta(_META, kind)


## The tag on [param collider], or FLAT if it has none.
static func kind_of(collider: Object) -> Kind:
	if collider == null or not collider.has_meta(_META):
		return Kind.FLAT
	return collider.get_meta(_META)


static func is_rideable(kind: Kind) -> bool:
	return kind == Kind.FLAT or kind == Kind.RAMP
