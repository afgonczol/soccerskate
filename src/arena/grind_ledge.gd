@tool
class_name GrindLedge
extends Node3D
## A low concrete ledge with steel-capped edges (docs/DESIGN.md §8): both
## long top edges are grind rails, and the top is rideable flat ground (a
## manual pad). Runs along Z. Skater-only collision, so the ball rolls
## through it.

@export_range(0.5, 40.0, 0.1) var length: float = 12.0:
	set(v):
		length = v
		_queue_build()
@export_range(0.2, 4.0, 0.05) var width: float = 0.9:
	set(v):
		width = v
		_queue_build()
@export_range(0.1, 1.5, 0.01) var height: float = 0.45:
	set(v):
		height = v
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
	var hw := width * 0.5
	var hl := length * 0.5

	# Rideable top: a single quad, so only it is FLAT.
	var top := _body("Top", Surface.Kind.FLAT)
	var mesh := Geo.TriMesh.new()
	var n := Vector3.UP
	mesh.add_quad(Vector3(-hw, height, hl), Vector3(hw, height, hl), Vector3(hw, height, -hl), Vector3(-hw, height, -hl),
			n, n, n, n, Vector2(-hw, hl), Vector2(hw, hl), Vector2(hw, -hl), Vector2(-hw, -hl))
	mesh.build(top, _material(Color(0.66, 0.65, 0.62)), true)

	# Sides: a box just inside the top, tagged WALL.
	var sides := _body("Sides", Surface.Kind.WALL)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width - 0.02, height - 0.01, length - 0.02)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = (height - 0.01) * 0.5
	sides.add_child(col)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5 - 0.005, 0)),
			Vector3(width, height - 0.01, length), true)
	st.generate_tangents()
	st.set_material(_material(Color(0.55, 0.54, 0.52)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	sides.add_child(mi)

	# Steel angle along both top edges, and the grind lines on them.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.7, 0.72, 0.76)
	steel.metallic = 0.9
	steel.roughness = 0.3
	var edges := SurfaceTool.new()
	edges.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var x := side * (hw - 0.02)
		Geo.add_box(edges, Transform3D(Basis.IDENTITY, Vector3(side * (hw - 0.02), height - 0.015, 0)),
				Vector3(0.05, 0.035, length))
		var rail := GrindRail.new()
		rail.name = "EdgeL" if side < 0.0 else "EdgeR"
		rail.points = PackedVector3Array([Vector3(x, height + 0.005, hl), Vector3(x, height + 0.005, -hl)])
		rail.show_bar = false
		rail.set_meta(ArenaBuilder.GENERATED_META, true)
		add_child(rail)
	edges.set_material(steel)
	var emi := MeshInstance3D.new()
	emi.mesh = edges.commit()
	emi.set_meta(ArenaBuilder.GENERATED_META, true)
	add_child(emi)


func _material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ArenaBuilder.CONCRETE
	mat.set_shader_parameter(&"base_color", color)
	mat.set_shader_parameter(&"joint_spacing", Vector2(0.0, 3.0))
	return mat


func _body(body_name: String, kind: Surface.Kind) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = Surface.LAYER_SKATER_ONLY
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
