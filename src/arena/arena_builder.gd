@tool
class_name ArenaBuilder
extends Node3D
## Builds the greybox gameplay layout every level shares (docs/DESIGN.md §8):
## the floor, the concrete bowl walls with coping, the fence above them and
## the ceiling barrier. Level-specific trick features and scenery are added
## as separate nodes on top.
##
## Geometry is generated when the node enters the tree (in the editor too, so
## changes to the exports show up live). Nothing generated is saved into the
## scene file.
##
## The bowl is a 2D wall profile swept along a rounded rectangle. The
## rectangle is the vertical face of the wall; the transition curves inward
## from it onto the floor.

const GENERATED_META := &"arena_generated"

@export_group("Field")
## Width (X) at the vertical wall face, in meters.
@export_range(10.0, 200.0, 0.5) var field_width: float = 60.0:
	set(v):
		field_width = v
		_queue_build()
## Length (Z, goal to goal) at the vertical wall face, in meters.
@export_range(10.0, 200.0, 0.5) var field_length: float = 84.0:
	set(v):
		field_length = v
		_queue_build()
## Radius of the rounded bowl corners, at the wall face.
@export_range(1.0, 40.0, 0.5) var corner_radius: float = 14.0:
	set(v):
		corner_radius = v
		_queue_build()

@export_group("Bowl wall")
## Height of the coping above the floor.
@export_range(1.0, 15.0, 0.1) var wall_height: float = 6.0:
	set(v):
		wall_height = v
		_queue_build()
## Radius of the curved transition from floor to vert. The rest of the wall
## height is vertical.
@export_range(0.5, 15.0, 0.1) var transition_radius: float = 4.0:
	set(v):
		transition_radius = v
		_queue_build()
## Height of the invisible ceiling.
@export_range(5.0, 60.0, 0.5) var ceiling_height: float = 20.0:
	set(v):
		ceiling_height = v
		_queue_build()

@export_group("Mesh detail")
@export_range(2, 64) var transition_steps: int = 16:
	set(v):
		transition_steps = v
		_queue_build()
@export_range(2, 64) var corner_steps: int = 16:
	set(v):
		corner_steps = v
		_queue_build()

var _build_queued := false


func _ready() -> void:
	build()


## Floor-level distance from the field center to where the flat floor meets
## the transition, along X and Z.
func flat_half_extents() -> Vector2:
	return Vector2(field_width * 0.5 - transition_radius, field_length * 0.5 - transition_radius)


func build() -> void:
	_build_queued = false
	for child in get_children():
		if child.has_meta(GENERATED_META):
			remove_child(child)
			child.free()
	var path := _wall_path()
	_build_floor()
	_build_bowl(path)
	_build_coping(path)
	_build_fence(path)
	_build_ceiling()


func _queue_build() -> void:
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	build.call_deferred()


# --- Pieces ---------------------------------------------------------------

func _build_floor() -> void:
	var body := _static_body("Floor", Surface.Kind.FLAT)
	var shape := BoxShape3D.new()
	shape.size = Vector3(field_width, 2.0, field_length)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -1.0
	body.add_child(col)

	var mesh := PlaneMesh.new()
	mesh.size = Vector2(field_width, field_length)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/arena/field.gdshader")
	mat.set_shader_parameter(&"half_length", field_length * 0.5 - transition_radius)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)


func _build_bowl(path: Array[PackedVector3Array]) -> void:
	var r := transition_radius
	var profile: Array[Vector4] = []
	for i in transition_steps + 1:
		var t := float(i) / transition_steps * PI * 0.5
		profile.append(Vector4(r - r * sin(t), r - r * cos(t), sin(t), cos(t)))
	if wall_height > r:
		profile.append(Vector4(0.0, wall_height, 1.0, 0.0))

	var body := _static_body("Bowl", Surface.Kind.RAMP)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/arena/greybox.gdshader")
	_add_swept(body, path, profile, mat, true)


func _build_coping(path: Array[PackedVector3Array]) -> void:
	# Visual only for now; grinding on it comes in Phase 2.
	var radius := 0.08
	var center := Vector2(radius * 0.6, wall_height - radius * 0.6)
	var profile: Array[Vector4] = []
	var steps := 8
	for i in steps + 1:
		var a := float(i) / steps * TAU
		var n := Vector2(cos(a), sin(a))
		var p := center + n * radius
		profile.append(Vector4(p.x, p.y, n.x, n.y))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.77, 0.8)
	mat.metallic = 0.8
	mat.roughness = 0.35
	var holder := Node3D.new()
	holder.name = "Coping"
	holder.set_meta(GENERATED_META, true)
	add_child(holder)
	_add_swept(holder, path, profile, mat, false)


func _build_fence(path: Array[PackedVector3Array]) -> void:
	var profile: Array[Vector4] = [
		Vector4(0.0, wall_height, 1.0, 0.0),
		Vector4(0.0, ceiling_height, 1.0, 0.0),
	]
	var body := _static_body("Fence", Surface.Kind.FENCE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.85, 0.9, 0.12)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_swept(body, path, profile, mat, true)


func _build_ceiling() -> void:
	var body := _static_body("Ceiling", Surface.Kind.CEILING)
	var shape := BoxShape3D.new()
	shape.size = Vector3(field_width + 10.0, 2.0, field_length + 10.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = ceiling_height + 1.0
	body.add_child(col)


# --- Geometry helpers -----------------------------------------------------

## Points along the wall face (a closed rounded rectangle at floor level) and
## their outward normals.
func _wall_path() -> Array[PackedVector3Array]:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var rc := minf(corner_radius, minf(field_width, field_length) * 0.5)
	var hx := field_width * 0.5 - rc
	var hz := field_length * 0.5 - rc
	var centers: Array[Vector3] = [
		Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz),
	]
	for c in 4:
		for i in corner_steps + 1:
			var a := (c + float(i) / corner_steps) * PI * 0.5
			var n := Vector3(cos(a), 0.0, sin(a))
			points.append(centers[c] + n * rc)
			normals.append(n)
	return [points, normals]


## Sweeps [param profile] along [param path] and adds the mesh (and, if
## [param collide], a matching trimesh collider) to [param parent].
## Profile entries are (inward offset, height, normal inward, normal up).
func _add_swept(parent: Node3D, path: Array[PackedVector3Array], profile: Array[Vector4],
		mat: Material, collide: bool) -> void:
	var points := path[0]
	var normals := path[1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var count := points.size()
	for i in count:
		var j := (i + 1) % count
		for k in profile.size() - 1:
			var a := _profile_point(points[i], normals[i], profile[k])
			var b := _profile_point(points[j], normals[j], profile[k])
			var c := _profile_point(points[j], normals[j], profile[k + 1])
			var d := _profile_point(points[i], normals[i], profile[k + 1])
			var na := _profile_normal(normals[i], profile[k])
			var nb := _profile_normal(normals[j], profile[k])
			var nc := _profile_normal(normals[j], profile[k + 1])
			var nd := _profile_normal(normals[i], profile[k + 1])
			_add_tri(st, faces, a, b, c, na, nb, nc)
			_add_tri(st, faces, a, c, d, na, nc, nd)
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	parent.add_child(mi)
	if collide:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var col := CollisionShape3D.new()
		col.shape = shape
		parent.add_child(col)


func _profile_point(wall_point: Vector3, outward: Vector3, p: Vector4) -> Vector3:
	return wall_point - outward * p.x + Vector3.UP * p.y


func _profile_normal(outward: Vector3, p: Vector4) -> Vector3:
	return (-outward * p.z + Vector3.UP * p.w).normalized()


## Adds a triangle wound so its front face points along the given normals.
## Godot treats clockwise triangles as front-facing, which means the cross
## product (b - a) × (c - a) points away from the front.
func _add_tri(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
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


func _static_body(body_name: String, kind: Surface.Kind) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = Surface.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta(GENERATED_META, true)
	Surface.tag(body, kind)
	add_child(body)
	return body
