class_name KinematicMover
extends RefCounted
## Collide-and-slide for simulation bodies, built on move_and_collide.
##
## CharacterBody3D.move_and_slide() reads the engine's frame delta, which
## makes a tick depend on when it runs. This takes dt explicitly, so a tick is
## a pure function of state, input and dt, as rollback needs.

const MAX_SLIDES := 4


class Result:
	extends RefCounted
	## Velocity after removing the parts that pushed into surfaces.
	var velocity: Vector3
	## Normals of every surface touched this move, in order.
	var normals: Array[Vector3] = []
	## Colliders matching [member normals].
	var colliders: Array[Object] = []

	func touched() -> bool:
		return not normals.is_empty()

	## The touched normal most aligned with [param up], or ZERO if none is
	## within [param max_angle] of it.
	func best_floor(up: Vector3, max_angle: float) -> Vector3:
		var best := Vector3.ZERO
		var best_dot := cos(max_angle)
		for n in normals:
			var d := n.dot(up)
			if d >= best_dot:
				best_dot = d
				best = n
		return best


## Moves [param body] by [param velocity] × [param dt], sliding along
## anything it hits.
static func slide(body: PhysicsBody3D, velocity: Vector3, dt: float) -> Result:
	var result := Result.new()
	var motion := velocity * dt
	for i in MAX_SLIDES:
		if motion.length_squared() < 1e-10:
			break
		var hit := body.move_and_collide(motion)
		if hit == null:
			break
		var n := hit.get_normal()
		result.normals.append(n)
		result.colliders.append(hit.get_collider())
		motion = hit.get_remainder().slide(n)
		if velocity.dot(n) < 0.0:
			velocity = velocity.slide(n)
	result.velocity = velocity
	return result
