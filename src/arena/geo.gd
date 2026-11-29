class_name Geo
extends RefCounted
## Mesh-building helpers shared by the procedural arena pieces and scenery.
## Materials use UVs in meters along the surface, so patterns keep their
## size on curves.


## Builds a render mesh and a matching trimesh collider triangle by triangle,
## keeping per-vertex normals so ray hits can report a smooth surface normal
## (see [method Surface.normal_at]) instead of the flat triangle's.
class TriMesh:
	extends RefCounted
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	## Turn off for meshes that shouldn't cast sun shadows (fences, decks).
	var cast_shadows := true
	var _st := SurfaceTool.new()
	var _has_uvs := false

	func _init() -> void:
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func is_empty() -> bool:
		return faces.is_empty()

	## Adds a triangle wound so its front face points along the given normals.
	## Godot treats clockwise triangles as front-facing, which means the cross
	## product (b - a) × (c - a) points away from the front. Back faces
	## neither render nor collide, so getting this right matters.
	func add_tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
		if (b - a).cross(c - a).length_squared() < 1e-12:
			return
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
			var tmp := b
			b = c
			c = tmp
			var ntmp := nb
			nb = nc
			nc = ntmp
			var utmp := ub
			ub = uc
			uc = utmp
		if ua != Vector2.ZERO or ub != Vector2.ZERO or uc != Vector2.ZERO:
			_has_uvs = true
		for v: Array in [[a, na, ua], [b, nb, ub], [c, nc, uc]]:
			_st.set_normal(v[1])
			_st.set_uv(v[2])
			_st.add_vertex(v[0])
			faces.append(v[0])
			normals.append(v[1])

	## Quad a-b-c-d (in order around its edge) as two triangles.
	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
			na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO) -> void:
		add_tri(a, b, c, na, nb, nc, ua, ub, uc)
		add_tri(a, c, d, na, nc, nd, ua, uc, ud)

	## Adds the mesh under [param parent]. With [param collide] (parent must
	## be a body), also adds the trimesh collider and its smooth normals. A
	## body gets at most one collider this way.
	func build(parent: Node3D, material: Material, collide: bool) -> void:
		if _has_uvs:
			_st.generate_tangents()
		_st.set_material(material)
		var mi := MeshInstance3D.new()
		mi.mesh = _st.commit()
		if not cast_shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		if collide:
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var col := CollisionShape3D.new()
			col.shape = shape
			parent.add_child(col)
			Surface.set_smooth_normals(parent, faces, normals)


# --- Render-only helpers (scenery, props) ----------------------------------
# These add to a plain SurfaceTool (begun with PRIMITIVE_TRIANGLES) and never
# make colliders.

## A triangle wound to face along its normals (see [method TriMesh.add_tri]).
static func add_tri_visual(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (b - a).cross(c - a).length_squared() < 1e-12:
		return
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var ntmp := nb
		nb = nc
		nc = ntmp
		var utmp := ub
		ub = uc
		uc = utmp
	for v: Array in [[a, na, ua], [b, nb, ub], [c, nc, uc]]:
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.add_vertex(v[0])


## A quad a-b-c-d (in order around its edge) facing along [param n], with
## UVs in meters: u along a→b, v along a→d.
static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		uv_origin := Vector2.ZERO) -> void:
	var w := a.distance_to(b)
	var h := a.distance_to(d)
	var o := uv_origin
	add_tri_visual(st, a, b, c, n, n, n, o, o + Vector2(w, 0), o + Vector2(w, h))
	add_tri_visual(st, a, c, d, n, n, n, o, o + Vector2(w, h), o + Vector2(0, h))


## A box of [param size] centered on the origin of [param xform] (which
## should only rotate and translate). [param skip_bottom] leaves out the face
## that would sit on the ground.
static func add_box(st: SurfaceTool, xform: Transform3D, size: Vector3, skip_bottom := false) -> void:
	var h := size * 0.5
	var corners: Array[Vector3] = []
	for i in 8:
		var p := Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
		corners.append(xform * p)
	# Each face: four corner indices in order around its edge, and its normal.
	var faces_def := [
		[[1, 3, 7, 5], Vector3.RIGHT], [[4, 6, 2, 0], Vector3.LEFT],
		[[2, 6, 7, 3], Vector3.UP], [[0, 1, 5, 4], Vector3.DOWN],
		[[5, 7, 6, 4], Vector3.BACK], [[0, 2, 3, 1], Vector3.FORWARD],
	]
	for f: Array in faces_def:
		if skip_bottom and f[1] == Vector3.DOWN:
			continue
		var idx: Array = f[0]
		var n: Vector3 = (xform.basis * (f[1] as Vector3)).normalized()
		add_quad(st, corners[idx[0]], corners[idx[1]], corners[idx[2]], corners[idx[3]], n)


## A cylinder (or a cone, with a different [param top_radius]) standing on
## [param base] along +Y of [param basis].
static func add_cylinder(st: SurfaceTool, base: Vector3, radius: float, height: float, sides: int,
		top_radius := -1.0, cap := true, basis := Basis.IDENTITY) -> void:
	if top_radius < 0.0:
		top_radius = radius
	var up := basis.y.normalized()
	var top := base + up * height
	var slope := (radius - top_radius) / height
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := basis * Vector3(cos(a0), 0, sin(a0))
		var d1 := basis * Vector3(cos(a1), 0, sin(a1))
		var n0 := (d0 + up * slope).normalized()
		var n1 := (d1 + up * slope).normalized()
		var u0 := radius * a0
		var u1 := radius * a1
		add_tri_visual(st, base + d0 * radius, base + d1 * radius, top + d1 * top_radius,
				n0, n1, n1, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, height))
		add_tri_visual(st, base + d0 * radius, top + d1 * top_radius, top + d0 * top_radius,
				n0, n1, n0, Vector2(u0, 0), Vector2(u1, height), Vector2(u0, height))
		if cap and top_radius > 0.0:
			add_tri_visual(st, top, top + d0 * top_radius, top + d1 * top_radius, up, up, up,
					Vector2.ZERO, Vector2(d0.x, d0.z) * top_radius, Vector2(d1.x, d1.z) * top_radius)
