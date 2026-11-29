@tool
class_name RampPiece
extends Node3D
## A modular greybox trick feature: a 2D profile extruded across a width.
## The riding surface is tagged RAMP; sides and backs are WALL (not
## rideable). Riding toward -Z goes up the ramp.

enum Shape {
	## Curved launch ramp ending in a lip; vertical back.
	KICKER,
	## Low, rounded bump you can roll over in either direction. Launches
	## at speed.
	HUMP,
}

@export var shape: Shape = Shape.KICKER:
	set(v):
		shape = v
		_queue_build()
## Across the ramp (X), meters.
@export_range(0.5, 40.0, 0.1) var width: float = 4.0:
	set(v):
		width = v
		_queue_build()
## Height of the lip (kicker) or crest (hump), meters.
@export_range(0.1, 10.0, 0.05) var height: float = 1.0:
	set(v):
		height = v
		_queue_build()
## Kicker: lip angle in degrees. Hump: ignored.
@export_range(5.0, 80.0, 1.0) var lip_angle: float = 30.0:
	set(v):
		lip_angle = v
		_queue_build()
## Hump: length along Z. Kicker: derived from height and lip angle.
@export_range(0.5, 40.0, 0.1) var length: float = 8.0:
	set(v):
		length = v
		_queue_build()
@export_range(2, 64) var steps: int = 24:
	set(v):
		steps = v
		_queue_build()

var _build_queued := false


func _ready() -> void:
	build()


func build() -> void:
	_build_queued = false
	for child in get_children():
		if child.has_meta(ArenaBuilder.GENERATED_META):
			remove_child(child)
			child.free()
	var profile := _profile()
	_build_surface(profile)
	_build_walls(profile)


## Riding surface as (z, height, normal_z, normal_y) points, from the start
## at z = 0 toward -Z.
func _profile() -> Array[Vector4]:
	var pts: Array[Vector4] = []
	match shape:
		Shape.KICKER:
			var a_max := deg_to_rad(lip_angle)
			var r := height / (1.0 - cos(a_max))
			for i in steps + 1:
				var a := a_max * i / steps
				pts.append(Vector4(-r * sin(a), r * (1.0 - cos(a)), sin(a), cos(a)))
		Shape.HUMP:
			for i in steps + 1:
				var u := float(i) / steps
				var h := height * 0.5 * (1.0 - cos(TAU * u))
				var dh_dz := -height * 0.5 * TAU * sin(TAU * u) / length  # d/dz, z = -u*length
				var n := Vector2(-dh_dz, 1.0).normalized()  # (normal_z, normal_y)
				pts.append(Vector4(-u * length, h, n.x, n.y))
	return pts


func _build_surface(profile: Array[Vector4]) -> void:
	var body := _body("Surface", Surface.Kind.RAMP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var hw := width * 0.5
	for i in profile.size() - 1:
		var p0 := profile[i]
		var p1 := profile[i + 1]
		var n0 := Vector3(0, p0.w, p0.z)
		var n1 := Vector3(0, p1.w, p1.z)
		var a := Vector3(-hw, p0.y, p0.x)
		var b := Vector3(hw, p0.y, p0.x)
		var c := Vector3(hw, p1.y, p1.x)
		var d := Vector3(-hw, p1.y, p1.x)
		Geo.add_tri(st, faces, a, b, c, n0, n0, n1)
		Geo.add_tri(st, faces, a, c, d, n0, n1, n1)
	_finish(body, st, faces, preload("res://src/arena/greybox.gdshader"))


func _build_walls(profile: Array[Vector4]) -> void:
	var body := _body("Walls", Surface.Kind.WALL)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var hw := width * 0.5
	for side in [-1.0, 1.0]:
		var x: float = hw * side
		var n := Vector3(side, 0, 0)
		for i in profile.size() - 1:
			var p0 := profile[i]
			var p1 := profile[i + 1]
			var a := Vector3(x, 0, p0.x)
			var b := Vector3(x, p0.y, p0.x)
			var c := Vector3(x, p1.y, p1.x)
			var d := Vector3(x, 0, p1.x)
			Geo.add_tri(st, faces, a, b, c, n, n, n)
			Geo.add_tri(st, faces, a, c, d, n, n, n)
	var last := profile[profile.size() - 1]
	if last.y > 0.01:
		# Vertical back behind the kicker's lip.
		var n := Vector3(0, 0, -1)
		var a := Vector3(-hw, 0, last.x)
		var b := Vector3(hw, 0, last.x)
		var c := Vector3(hw, last.y, last.x)
		var d := Vector3(-hw, last.y, last.x)
		Geo.add_tri(st, faces, a, b, c, n, n, n)
		Geo.add_tri(st, faces, a, c, d, n, n, n)
	if faces.is_empty():
		body.free()
		return
	_finish(body, st, faces, preload("res://src/arena/greybox.gdshader"))


func _finish(body: StaticBody3D, st: SurfaceTool, faces: PackedVector3Array, shader: Shader) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"base_color", Color(0.72, 0.7, 0.66))
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	body.add_child(mi)
	var shape_res := ConcavePolygonShape3D.new()
	shape_res.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape_res
	body.add_child(col)


func _body(body_name: String, kind: Surface.Kind) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = Surface.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta(ArenaBuilder.GENERATED_META, true)
	Surface.tag(body, kind)
	add_child(body)
	return body


func _queue_build() -> void:
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	build.call_deferred()
