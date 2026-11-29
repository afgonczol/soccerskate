class_name Geo
extends RefCounted
## Mesh-building helpers shared by the procedural arena pieces.


## Adds a triangle to [param st] (and its corners to [param faces], for a
## trimesh collider), wound so its front face points along the given
## normals. Godot treats clockwise triangles as front-facing, which means the
## cross product (b - a) × (c - a) points away from the front. Back faces
## neither render nor collide, so getting this right matters.
static func add_tri(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).length_squared() < 1e-12:
		return
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var ntmp := nb
		nb = nc
		nc = ntmp
	for v: Array in [[a, na], [b, nb], [c, nc]]:
		st.set_normal(v[1])
		st.add_vertex(v[0])
		faces.append(v[0])
