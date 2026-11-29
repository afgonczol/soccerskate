class_name TrickFx
extends Node3D
## Trick effects for a skater (docs/DESIGN.md §11): sparks while grinding,
## and a team-colored burst when a combo lands that grows with the boost it
## paid. Under the skater's visual, in board space. Presentation only.

var team_color: Color = Palette.TEAM_A

var _skater: Skater
var _sparks: GPUParticles3D
var _burst: GPUParticles3D
var _prev_banks := 0


func _ready() -> void:
	var node := get_parent()
	while node != null and not node is Skater:
		node = node.get_parent()
	_skater = node as Skater
	if _skater:
		_prev_banks = _skater.banks

	_sparks = _particles(60, 0.35, 0.07)
	_sparks.position = Vector3(0, 0.02, 0)
	var sm := _sparks.process_material as ParticleProcessMaterial
	# Thrown back off the trucks (+Z is the tail), up and out.
	sm.direction = Vector3(0, 0.6, 1)
	sm.spread = 35.0
	sm.initial_velocity_min = 2.5
	sm.initial_velocity_max = 6.0
	sm.gravity = Vector3(0, -12, 0)
	sm.scale_min = 0.6
	sm.scale_max = 1.2
	sm.color_ramp = _ramp([Color(1, 1, 0.85, 1), Color(1, 0.75, 0.3, 0.9), Color(1, 0.4, 0.1, 0.0)])
	_sparks.emitting = false
	add_child(_sparks)

	_burst = _particles(70, 0.8, 0.35)
	_burst.one_shot = true
	_burst.explosiveness = 1.0
	_burst.emitting = false
	_burst.position = Vector3(0, 0.3, 0)
	var bm := _burst.process_material as ParticleProcessMaterial
	bm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	bm.emission_ring_axis = Vector3.UP
	bm.emission_ring_radius = 0.5
	bm.emission_ring_inner_radius = 0.3
	bm.emission_ring_height = 0.05
	bm.direction = Vector3(0, 1, 0)
	bm.spread = 50.0
	bm.initial_velocity_min = 3.0
	bm.initial_velocity_max = 7.0
	bm.damping_min = 4.0
	bm.damping_max = 6.0
	bm.gravity = Vector3(0, -2, 0)
	bm.scale_min = 0.7
	bm.scale_max = 1.4
	bm.color_ramp = _ramp([Color(1, 1, 1, 1), Color(team_color.lightened(0.3), 0.9), Color(team_color, 0.0)])
	add_child(_burst)


func _process(_delta: float) -> void:
	if _skater == null:
		return
	_sparks.emitting = _skater.is_grinding() and _skater.velocity.length() > 1.0
	if _skater.banks != _prev_banks:
		_prev_banks = _skater.banks
		# A quarter tank or more is a full burst.
		_burst.amount_ratio = clampf(_skater.last_bank_boost / 25.0, 0.15, 1.0)
		_burst.restart()


func _particles(amount: int, lifetime: float, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	var pm := ParticleProcessMaterial.new()
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _dot()
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex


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
