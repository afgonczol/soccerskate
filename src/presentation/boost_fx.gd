extends Node3D
## Board effects for a skater (docs/DESIGN.md §11): rocket flames, exhaust
## and a team-colored trail while boosting, a glow on the ground under it,
## dust on landing and while powersliding. Lives under the skater's visual,
## on the board (so it turns with flip tricks), in board space. Presentation only.

const FLAME := preload("res://src/presentation/boost_flame.gdshader")
const NOZZLES: Array[Vector3] = [Vector3(-0.055, 0.058, 0.44), Vector3(0.055, 0.058, 0.44)]
const NOZZLE_TILT := 0.12
const TRAIL_LIFE := 0.45
const TRAIL_WIDTH := 0.22

var team_color: Color = Palette.TEAM_A

var _skater: Skater
var _flames: Array[MeshInstance3D] = []
var _flame_mats: Array[ShaderMaterial] = []
var _boost_amount := 0.0
var _exhaust: GPUParticles3D
var _light: OmniLight3D
var _landing_dust: GPUParticles3D
var _slide_dust: GPUParticles3D
var _trail_mesh: ImmediateMesh
var _trail_mat: StandardMaterial3D
var _trail: Array = []  # [world position, age]
var _prev_landings := 0


func _ready() -> void:
	var node := get_parent()
	while node != null and not node is Skater:
		node = node.get_parent()
	_skater = node as Skater
	if _skater != null:
		_prev_landings = _skater.landings
	var soft := _soft_texture()
	for p in NOZZLES:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.05
		cone.height = 0.6
		cone.radial_segments = 12
		cone.rings = 4
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		var mat := ShaderMaterial.new()
		mat.shader = FLAME
		mat.set_shader_parameter(&"color", team_color)
		mat.set_shader_parameter(&"length_m", cone.height)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Cone tip points back along +Z, tilted down like the nozzle.
		var b := Basis(Vector3.RIGHT, PI * 0.5 - NOZZLE_TILT)
		mi.transform = Transform3D(b, p + b.y * cone.height * 0.5)
		mi.visible = false
		add_child(mi)
		_flames.append(mi)
		_flame_mats.append(mat)

	_exhaust = _particles(40, 0.35, soft, true)
	_exhaust.position = (NOZZLES[0] + NOZZLES[1]) * 0.5 + Vector3(0, 0, 0.1)
	var pm := _exhaust.process_material as ParticleProcessMaterial
	pm.direction = Vector3(0, -NOZZLE_TILT, 1)
	pm.spread = 9.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 6.0
	pm.damping_min = 4.0
	pm.damping_max = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	pm.scale_curve = _curve([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 0.2)])
	pm.color_ramp = _ramp([Color(1, 0.97, 0.9, 0.7), Color(team_color.lightened(0.3), 0.5),
			Color(team_color, 0.25), Color(team_color.darkened(0.5), 0.0)])
	_exhaust.emitting = false
	add_child(_exhaust)

	_light = OmniLight3D.new()
	_light.light_color = team_color.lightened(0.3)
	_light.omni_range = 3.5
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.visible = false
	_light.position = Vector3(0, 0.25, 0.75)
	add_child(_light)

	_landing_dust = _particles(28, 0.7, soft, false)
	_landing_dust.one_shot = true
	_landing_dust.explosiveness = 0.95
	_landing_dust.emitting = false
	var dm := _landing_dust.process_material as ParticleProcessMaterial
	dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	dm.emission_ring_axis = Vector3.UP
	dm.emission_ring_radius = 0.35
	dm.emission_ring_inner_radius = 0.2
	dm.emission_ring_height = 0.02
	dm.direction = Vector3(0, 0.3, 0)
	dm.spread = 85.0
	dm.flatness = 0.7
	dm.initial_velocity_min = 1.5
	dm.initial_velocity_max = 3.5
	dm.damping_min = 3.0
	dm.damping_max = 5.0
	dm.gravity = Vector3(0, 0.4, 0)
	dm.scale_min = 1.0
	dm.scale_max = 1.8
	dm.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.0)])
	dm.color_ramp = _ramp([Color(0.75, 0.72, 0.66, 0.55), Color(0.75, 0.72, 0.66, 0.0)])
	add_child(_landing_dust)

	_slide_dust = _particles(40, 0.5, soft, false)
	_slide_dust.emitting = false
	_slide_dust.position = Vector3(0, 0.05, 0)
	var sm := _slide_dust.process_material as ParticleProcessMaterial
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(0.12, 0.01, 0.3)
	sm.direction = Vector3(0, 0.6, 0)
	sm.spread = 60.0
	sm.initial_velocity_min = 0.5
	sm.initial_velocity_max = 1.5
	sm.gravity = Vector3(0, 0.3, 0)
	sm.scale_min = 0.6
	sm.scale_max = 1.0
	sm.scale_curve = _curve([Vector2(0, 0.5), Vector2(1, 1.0)])
	sm.color_ramp = _ramp([Color(0.8, 0.78, 0.72, 0.4), Color(0.8, 0.78, 0.72, 0.0)])
	add_child(_slide_dust)

	_trail_mesh = ImmediateMesh.new()
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_mat.vertex_color_use_as_albedo = true
	_trail_mat.no_depth_test = false
	var trail := MeshInstance3D.new()
	trail.mesh = _trail_mesh
	trail.top_level = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.extra_cull_margin = 16384.0
	add_child(trail)


func _process(delta: float) -> void:
	if _skater == null:
		return
	var boosting := _skater.is_boosting()
	_boost_amount = move_toward(_boost_amount, 1.0 if boosting else 0.0, delta * (12.0 if boosting else 6.0))
	for i in _flames.size():
		var f := _flames[i]
		f.visible = _boost_amount > 0.01
		var flick := 0.85 + 0.3 * randf()
		f.scale = Vector3(1.0, _boost_amount * flick, 1.0) * lerpf(0.6, 1.0, _boost_amount)
		_flame_mats[i].set_shader_parameter(&"intensity", _boost_amount)
	_exhaust.emitting = boosting
	# A light costs every pixel it reaches even at zero energy; only keep it
	# on while it's actually glowing.
	_light.visible = _boost_amount > 0.01
	_light.light_energy = _boost_amount * (2.2 + 0.4 * randf())

	if _skater.landings != _prev_landings:
		_prev_landings = _skater.landings
		_landing_dust.restart()
	var inp := _skater.input
	_slide_dust.emitting = _skater.grounded and inp.brake > 0.3 and absf(inp.steer.x) > 0.3 \
			and _skater.velocity.length() > 4.0

	_update_trail(delta, boosting)


func _update_trail(delta: float, boosting: bool) -> void:
	for p: Array in _trail:
		p[1] += delta
	while not _trail.is_empty() and _trail[0][1] > TRAIL_LIFE:
		_trail.pop_front()
	if boosting:
		var tail := global_transform * ((NOZZLES[0] + NOZZLES[1]) * 0.5 + Vector3(0, -0.04, 0.12))
		_trail.append([tail, 0.0])
	_trail_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if _trail.size() < 2 or cam == null:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_mat)
	var n := _trail.size()
	for i in n:
		var pos: Vector3 = _trail[i][0]
		var age: float = _trail[i][1]
		var next: Vector3 = _trail[mini(i + 1, n - 1)][0]
		var prev: Vector3 = _trail[maxi(i - 1, 0)][0]
		var tangent := (next - prev)
		if tangent.length_squared() < 1e-8:
			tangent = Vector3.FORWARD
		var to_cam := cam.global_position - pos
		var side := tangent.cross(to_cam).normalized()
		var life := 1.0 - age / TRAIL_LIFE
		var w := TRAIL_WIDTH * (0.3 + 0.7 * life)
		var col := team_color.lerp(Color.WHITE, 0.35 * life)
		col.a = life * life * 0.9
		_trail_mesh.surface_set_color(col)
		_trail_mesh.surface_add_vertex(pos + side * w)
		_trail_mesh.surface_set_color(col)
		_trail_mesh.surface_add_vertex(pos - side * w)
	_trail_mesh.surface_end()


func _particles(amount: int, lifetime: float, tex: Texture2D, additive: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _soft_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var tex := CurveTexture.new()
	tex.curve = c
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
