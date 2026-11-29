extends Node3D
## Greybox look for a skater: a capsule body on a board, a nose marker and a
## boost flame. Reads simulation state only; never writes it.

@export var body_color: Color = Color(0.08, 0.78, 0.71)

var _flame: MeshInstance3D
var _skater: Skater


func _ready() -> void:
	_skater = get_parent() as Skater

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = body_color
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.15, 0.13, 0.12)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(1.0, 0.95, 0.3)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = body_color.lightened(0.4)
	flame_mat.emission_enabled = true
	flame_mat.emission = body_color.lightened(0.2)
	flame_mat.emission_energy_multiplier = 3.0
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var body := CapsuleMesh.new()
	body.radius = 0.3
	body.height = 1.5
	_add_mesh(body, body_mat, Vector3(0, 0.95, 0))

	var board := BoxMesh.new()
	board.size = Vector3(0.28, 0.06, 0.95)
	_add_mesh(board, board_mat, Vector3(0, 0.1, 0))

	var nose := BoxMesh.new()
	nose.size = Vector3(0.2, 0.07, 0.15)
	_add_mesh(nose, nose_mat, Vector3(0, 0.11, -0.45))

	var flame := CylinderMesh.new()
	flame.top_radius = 0.12
	flame.bottom_radius = 0.0
	flame.height = 0.8
	_flame = _add_mesh(flame, flame_mat, Vector3(0, 0.12, 0.85))
	_flame.rotation.x = deg_to_rad(-90.0)


func _process(_delta: float) -> void:
	if _skater == null:
		return
	var boosting := _skater.input.is_held(PlayerInput.BOOST) and _skater.boost > 0.0
	_flame.visible = boosting


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi
