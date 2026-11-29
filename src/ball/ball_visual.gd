extends Node3D
## Looks of the ball: a soccer-style sphere, hidden once a goal blows it up.
## Reads the simulation only.

const BALL_SHADER := preload("res://src/ball/ball.gdshader")

var _ball: Ball
var _mesh: MeshInstance3D


func _ready() -> void:
	_ball = get_parent() as Ball
	var r := _ball.tuning.radius if _ball and _ball.tuning else 1.0
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var mat := ShaderMaterial.new()
	mat.shader = BALL_SHADER
	sphere.material = mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = sphere
	add_child(_mesh)


func _process(_delta: float) -> void:
	if _ball:
		_mesh.visible = not (_ball.exploded and _ball.explosion_confirmed)
