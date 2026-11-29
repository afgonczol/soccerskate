class_name Geo
extends RefCounted
## Mesh-building helpers shared by the procedural arena pieces.


## Builds a render mesh and a matching trimesh collider triangle by triangle,
## keeping per-vertex normals so ray hits can report a smooth surface normal
## (see [method Surface.normal_at]) instead of the flat triangle's.
class TriMesh:
	extends RefCounted
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var _st := SurfaceTool.new()

	func _init() -> void:
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func is_empty() -> bool:
		return faces.is_empty()

	## Adds a triangle wound so its front face points along the given normals.
	## Godot treats clockwise triangles as front-facing, which means the cross
	## product (b - a) × (c - a) points away from the front. Back faces
	## neither render nor collide, so getting this right matters.
	func add_tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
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
			_st.set_normal(v[1])
			_st.add_vertex(v[0])
			faces.append(v[0])
			normals.append(v[1])

	## Quad a-b-c-d (in order around its edge) as two triangles.
	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
		add_tri(a, b, c, na, nb, nc)
		add_tri(a, c, d, na, nc, nd)

	## Adds the mesh under [param parent]. With [param collide] (parent must
	## be a body), also adds the trimesh collider and its smooth normals. A
	## body gets at most one collider this way.
	func build(parent: Node3D, material: Material, collide: bool) -> void:
		_st.set_material(material)
		var mi := MeshInstance3D.new()
		mi.mesh = _st.commit()
		parent.add_child(mi)
		if collide:
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var col := CollisionShape3D.new()
			col.shape = shape
			parent.add_child(col)
			Surface.set_smooth_normals(parent, faces, normals)
