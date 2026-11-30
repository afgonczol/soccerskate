class_name GoalFx
extends Node3D
## Goal explosion (docs/DESIGN.md §11): a burst of the scoring team's color
## where the ball went in. Presentation only.

@export var soccer: SoccerMatch
@export var ball: Ball
## Online: confirmed goals only (see MatchEvents). Unset offline.
@export var events: MatchEvents

var _burst: GPUParticles3D
var _sparkle: GPUParticles3D
var _prev_goals := 0


func _ready() -> void:
	# Sized for the 2× scale world (DESIGN §6).
	_burst = _particles(220, 1.4, 1.8, 20.0, 52.0)
	_sparkle = _particles(160, 2.2, 0.5, 8.0, 28.0)
	if soccer:
		_prev_goals = _goals()


func _process(_delta: float) -> void:
	if soccer == null or ball == null or _goals() == _prev_goals:
		return
	var scored := _goals() > _prev_goals
	_prev_goals = _goals()
	if not scored:
		return  # A rematch reset the count.
	global_position = ball.global_position
	var col := Palette.team_color(events.last_goal_team if events else soccer.last_goal_team)
	for p: GPUParticles3D in [_burst, _sparkle]:
		var pm := p.process_material as ParticleProcessMaterial
		pm.color_ramp = _ramp([Color(1, 1, 1, 1), Color(col.lightened(0.4), 1.0), Color(col, 0.8), Color(col.darkened(0.3), 0.0)])
		p.restart()


func _goals() -> int:
	return events.goals if events else soccer.goals


func _particles(amount: int, lifetime: float, size: float, v_min: float, v_max: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-80, -20, -80), Vector3(160, 100, 160))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.8
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = v_min
	pm.initial_velocity_max = v_max
	pm.damping_min = 6.0
	pm.damping_max = 10.0
	pm.gravity = Vector3(0, -6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	mat.albedo_texture = tex
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _ramp(colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colors.size():
		offsets.append(float(i) / (colors.size() - 1))
		cols.append(colors[i])
	g.offsets = offsets
	g.colors = cols
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex
