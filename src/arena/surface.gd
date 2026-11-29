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
const _FACES_META := &"surface_faces"
const _NORMALS_META := &"surface_normals"


static func tag(collider: Object, kind: Kind) -> void:
	collider.set_meta(_META, kind)


## The tag on [param collider], or FLAT if it has none.
static func kind_of(collider: Object) -> Kind:
	if collider == null or not collider.has_meta(_META):
		return Kind.FLAT
	return collider.get_meta(_META)


static func is_rideable(kind: Kind) -> bool:
	return kind == Kind.FLAT or kind == Kind.RAMP


## Stores the triangles of [param body]'s trimesh collider (body-local, three
## corners per triangle) and their per-vertex normals, for [method normal_at].
static func set_smooth_normals(body: Object, faces: PackedVector3Array, normals: PackedVector3Array) -> void:
	assert(not body.has_meta(_FACES_META), "one smooth trimesh per body")
	body.set_meta(_FACES_META, faces)
	body.set_meta(_NORMALS_META, normals)


## Surface normal at a ray hit from [method PhysicsDirectSpaceState3D.intersect_ray].
## On curved trimesh surfaces this blends the triangle's vertex normals at the
## hit point, so it changes smoothly instead of stepping at every triangle
## edge. Needs physics/jolt_physics_3d/queries/enable_ray_cast_face_index.
static func normal_at(hit: Dictionary) -> Vector3:
	var flat: Vector3 = hit.normal
	var body := hit.collider as Node3D
	var fi: int = hit.get("face_index", -1)
	if body == null or fi < 0 or not body.has_meta(_NORMALS_META):
		return flat
	var faces: PackedVector3Array = body.get_meta(_FACES_META)
	var normals: PackedVector3Array = body.get_meta(_NORMALS_META)
	var i := fi * 3
	if i + 2 >= faces.size():
		return flat
	var p: Vector3 = body.global_transform.affine_inverse() * (hit.position as Vector3)
	var w := _barycentric(p, faces[i], faces[i + 1], faces[i + 2])
	var n := normals[i] * w.x + normals[i + 1] * w.y + normals[i + 2] * w.z
	n = (body.global_basis * n).normalized()
	# Guard against a stale or mismatched face index.
	return n if n.dot(flat) > 0.7 else flat


static func _barycentric(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denom := d00 * d11 - d01 * d01
	if absf(denom) < 1e-12:
		return Vector3(1, 0, 0)
	var v := (d11 * d20 - d01 * d21) / denom
	var w := (d00 * d21 - d01 * d20) / denom
	return Vector3(1.0 - v - w, v, w).clamp(Vector3.ZERO, Vector3.ONE)
