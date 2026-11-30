@tool
class_name ArenaBuilder
extends Node3D
## Builds the gameplay layout every level shares (docs/DESIGN.md §8):
## the floor, the concrete bowl walls with coping, the goals set into the end
## walls, the fence above them and the ceiling barrier. Level-specific trick features and scenery are added
## as separate nodes on top.
##
## Geometry is generated when the node enters the tree (in the editor too, so
## changes to the exports show up live). Nothing generated is saved into the
## scene file.
##
## The bowl is a 2D wall profile swept along a rounded rectangle. The
## rectangle is the vertical face of the wall; the transition curves inward
## from it onto the floor.
##
## Sizes are Rocket League's × 2 (DESIGN §6, §8): field, goals and ceiling.
## The bowl wall is taller than that so the vert and coping clear the goal.

const GENERATED_META := &"arena_generated"
const CONCRETE := preload("res://src/arena/materials/concrete.gdshader")
## Chain-link runs this high above the coping; netting continues above it.
const FENCE_MESH_HEIGHT := 4.0

@export_group("Field")
## Width (X) at the vertical wall face, in meters. Rocket League: 81.92 × 2.
@export_range(10.0, 400.0, 0.5) var field_width: float = 164.0:
	set(v):
		field_width = v
		_queue_build()
## Length (Z, goal to goal) at the vertical wall face, in meters. Rocket
## League: 102.4 × 2.
@export_range(10.0, 400.0, 0.5) var field_length: float = 205.0:
	set(v):
		field_length = v
		_queue_build()
## Radius of the rounded bowl corners, at the wall face.
@export_range(1.0, 80.0, 0.5) var corner_radius: float = 34.0:
	set(v):
		corner_radius = v
		_queue_build()

@export_group("Bowl wall")
## Height of the coping above the floor.
@export_range(1.0, 30.0, 0.1) var wall_height: float = 16.0:
	set(v):
		wall_height = v
		_queue_build()
## Radius of the curved transition from floor to vert. The rest of the wall
## height is vertical.
@export_range(0.5, 30.0, 0.1) var transition_radius: float = 8.0:
	set(v):
		transition_radius = v
		_queue_build()
## Height of the invisible ceiling. Rocket League: 20.44 × 2.
@export_range(5.0, 100.0, 0.5) var ceiling_height: float = 41.0:
	set(v):
		ceiling_height = v
		_queue_build()
## Width of the concrete deck around the top of the bowl (visual only; the
## fence keeps everything off it). Its outer edge is a plain rectangle that
## scenery lines up with.
@export_range(0.0, 20.0, 0.5) var deck_width: float = 3.0:
	set(v):
		deck_width = v
		_queue_build()

@export_group("Goals")
## Goal mouth width (X), cut into both end walls at floor level. Rocket
## League: 17.86 × 2.
@export_range(2.0, 80.0, 0.1) var goal_width: float = 35.7:
	set(v):
		goal_width = v
		_queue_build()
## Goal mouth height. At least the transition radius (the cut goes through
## the whole curve); the vert above it stays, with the coping on top.
## Rocket League: 6.43 × 2.
@export_range(1.0, 30.0, 0.01) var goal_height: float = 12.86:
	set(v):
		goal_height = v
		_queue_build()
## How far the goal box goes back behind the wall face. Rocket League:
## 8.8 × 2.
@export_range(1.0, 30.0, 0.1) var goal_depth: float = 17.6:
	set(v):
		goal_depth = v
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


## Half extents of the rectangle the deck's outer edge follows, at
## [member wall_height].
func deck_half_extents() -> Vector2:
	return Vector2(field_width * 0.5 + deck_width, field_length * 0.5 + deck_width)


## Signed horizontal distance from [param p] to the wall line (the bowl's
## lip, with the fence above it): negative inside the arena, positive
## outside. Goal boxes count as outside.
func outside_wall(p: Vector3) -> float:
	var rc := minf(corner_radius, minf(field_width, field_length) * 0.5)
	var q := Vector2(absf(p.x) - (field_width * 0.5 - rc), absf(p.z) - (field_length * 0.5 - rc))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - rc


## Which goal a ball of [param radius] at [param p] has fully crossed into:
## +1 for the +Z goal (team B's, so team A scores), -1 for the -Z goal, 0
## for neither.
func goal_crossed(p: Vector3, radius: float) -> int:
	if absf(p.x) > goal_width * 0.5 or p.y > _goal_top():
		return 0
	if p.z - radius > field_length * 0.5:
		return 1
	if p.z + radius < -field_length * 0.5:
		return -1
	return 0


func _goal_top() -> float:
	return clampf(goal_height, transition_radius, wall_height)


func build() -> void:
	_build_queued = false
	for child in get_children():
		if child.has_meta(GENERATED_META):
			remove_child(child)
			child.free()
	var path := _wall_path()
	_build_floor()
	_build_bowl(path)
	_build_goals()
	_build_coping(path)
	_build_deck(path)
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
	mat.shader = preload("res://src/arena/materials/field.gdshader")
	mat.set_shader_parameter(&"flat_half", flat_half_extents())
	mat.set_shader_parameter(&"flat_corner", maxf(corner_radius - transition_radius, 0.5))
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
	var gh := _goal_top()
	if gh > r + 0.01 and gh < wall_height - 0.01:
		profile.append(Vector4(0.0, gh, 1.0, 0.0))
	if wall_height > r:
		profile.append(Vector4(0.0, wall_height, 1.0, 0.0))

	var body := _static_body("Bowl", Surface.Kind.RAMP)
	var mat := ShaderMaterial.new()
	mat.shader = CONCRETE
	mat.set_shader_parameter(&"joint_spacing", Vector2(4.0, 0.0))
	mat.set_shader_parameter(&"coping_v", _profile_length(profile))
	mat.set_shader_parameter(&"tile_band", 0.45)
	mat.set_shader_parameter(&"grime", 0.8)
	mat.set_shader_parameter(&"wheel_marks", 1.0)
	_add_swept(body, path, profile, mat, true, true, true)


## The goal boxes behind the two end-wall mouths: rideable floor, walls and
## a roof, caps where the cut goes through the transition, and glowing
## team-colored trim around the mouth.
func _build_goals() -> void:
	var hw := goal_width * 0.5
	var gh := _goal_top()
	var r := transition_radius
	var face := field_length * 0.5
	var depth := goal_depth
	for end: float in [-1.0, 1.0]:
		var side_name := "GoalB" if end > 0.0 else "GoalA"
		var floor_body := _static_body(side_name + "Floor", Surface.Kind.FLAT)
		var floor_mesh := Geo.TriMesh.new()
		var up := Vector3.UP
		floor_mesh.add_quad(Vector3(-hw, 0, face * end), Vector3(hw, 0, face * end),
				Vector3(hw, 0, (face + depth) * end), Vector3(-hw, 0, (face + depth) * end), up, up, up, up,
				Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, depth), Vector2(-hw, depth))
		var floor_mat := ShaderMaterial.new()
		floor_mat.shader = CONCRETE
		floor_mat.set_shader_parameter(&"base_color", Color(0.5, 0.5, 0.49))
		floor_mat.set_shader_parameter(&"joint_spacing", Vector2(2.0, 2.0))
		floor_mesh.build(floor_body, floor_mat, true)

		var walls := _static_body(side_name + "Box", Surface.Kind.WALL)
		var box := Geo.TriMesh.new()
		var back := (face + depth) * end
		var inward := Vector3(0, 0, -end)
		# Back wall, side walls, roof; all facing into the goal.
		box.add_quad(Vector3(-hw, 0, back), Vector3(hw, 0, back), Vector3(hw, gh, back), Vector3(-hw, gh, back),
				inward, inward, inward, inward,
				Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, gh), Vector2(-hw, gh))
		for sx: float in [-1.0, 1.0]:
			var n := Vector3(-sx, 0, 0)
			var x := hw * sx
			box.add_quad(Vector3(x, 0, face * end), Vector3(x, 0, back), Vector3(x, gh, back), Vector3(x, gh, face * end),
					n, n, n, n, Vector2(0, 0), Vector2(depth, 0), Vector2(depth, gh), Vector2(0, gh))
			# Cap the cut through the transition: the curve's cross-section,
			# both sides, so nothing gets behind the bowl surface.
			var steps := transition_steps
			for i in steps:
				var t0 := float(i) / steps * PI * 0.5
				var t1 := float(i + 1) / steps * PI * 0.5
				var corner := Vector3(x, 0, face * end)
				var a := Vector3(x, r - r * cos(t0), (face - (r - r * sin(t0))) * end)
				var b := Vector3(x, r - r * cos(t1), (face - (r - r * sin(t1))) * end)
				for nn: Vector3 in [n, -n]:
					box.add_tri(corner, a, b, nn, nn, nn)
		var down := Vector3.DOWN
		box.add_quad(Vector3(-hw, gh, face * end), Vector3(hw, gh, face * end), Vector3(hw, gh, back),
				Vector3(-hw, gh, back), down, down, down, down,
				Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, depth), Vector2(-hw, depth))
		var box_mat := ShaderMaterial.new()
		box_mat.shader = CONCRETE
		box_mat.set_shader_parameter(&"base_color", Color(0.38, 0.38, 0.4))
		box_mat.set_shader_parameter(&"joint_spacing", Vector2.ZERO)
		box.build(walls, box_mat, true)

		# Glowing trim around the mouth and along the goal line, in the
		# defending team's color (team A defends -Z).
		var team := Palette.TEAM_B if end > 0.0 else Palette.TEAM_A
		var glow := StandardMaterial3D.new()
		glow.albedo_color = team
		glow.emission_enabled = true
		glow.emission = team
		glow.emission_energy_multiplier = 2.5
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var z := (face - 0.03) * end
		var t := 0.3
		for sx: float in [-1.0, 1.0]:
			Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(hw * sx, gh * 0.5, z)), Vector3(t, gh, t))
		Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(0, gh, z)), Vector3(goal_width + t, t, t))
		Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.005, face * end)), Vector3(goal_width, 0.01, 0.4))
		st.set_material(glow)
		var trim := MeshInstance3D.new()
		trim.mesh = st.commit()
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_holder(side_name + "Trim").add_child(trim)


func _build_coping(path: Array[PackedVector3Array]) -> void:
	var radius := 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.8, 0.84)
	mat.metallic = 0.9
	mat.roughness = 0.28
	var holder := _visual_holder("Coping")
	var center := Vector2(radius * 0.6, wall_height - radius * 0.6)
	_add_swept(holder, path, _tube_profile(center, radius, 12), mat, false)

	# The grind line along the top of the pipe. Jumping off it pushes you
	# back over the bowl.
	var rail := GrindRail.new()
	rail.name = "CopingRail"
	rail.closed = true
	rail.show_bar = false
	var line := PackedVector3Array()
	var sides := PackedVector3Array()
	for i in path[0].size():
		line.append(_profile_point(path[0][i], path[1][i], Vector4(center.x, center.y + radius, 0, 0)))
		sides.append(-path[1][i])
	rail.exit_sides = sides
	rail.points = line
	holder.add_child(rail)


func _build_fence(path: Array[PackedVector3Array]) -> void:
	var profile: Array[Vector4] = [
		Vector4(0.0, wall_height, 1.0, 0.0),
		Vector4(0.0, ceiling_height, 1.0, 0.0),
	]
	var body := _static_body("Fence", Surface.Kind.FENCE)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/arena/materials/chain_link.gdshader")
	mat.set_shader_parameter(&"mesh_height", FENCE_MESH_HEIGHT)
	_add_swept(body, path, profile, mat, true, false)

	# Posts and rails, visual only. The fence stands just behind the coping.
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.52, 0.54, 0.57)
	metal.metallic = 0.8
	metal.roughness = 0.4
	# Fades right in front of a camera backed up against the fence, with the
	# chain-link (ball cam from the coping).
	metal.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	metal.distance_fade_min_distance = 2.0
	metal.distance_fade_max_distance = 6.0
	var holder := _visual_holder("FenceFrame")
	var rail_r := 0.04
	for y: float in [wall_height + FENCE_MESH_HEIGHT, ceiling_height - rail_r]:
		_add_swept(holder, path, _tube_profile(Vector2(-rail_r, y), rail_r, 8), metal, false, false)
	# Short fence posts every 3 m, with a tall netting mast every sixth one.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := path[0]
	var normals := path[1]
	var spacing := 3.0
	var carry := 0.0
	var index := 0
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var seg := a.distance_to(b)
		var d := spacing - carry
		while d <= seg:
			var t := d / seg
			var p := a.lerp(b, t) + normals[i].lerp(normals[(i + 1) % points.size()], t).normalized() * 0.06
			var mast := index % 6 == 0
			var top := ceiling_height if mast else wall_height + FENCE_MESH_HEIGHT
			Geo.add_cylinder(st, p + Vector3.UP * wall_height, 0.08 if mast else 0.045, top - wall_height,
					8, 0.05 if mast else 0.045)
			index += 1
			d += spacing
		carry = seg - (d - spacing)
	st.set_material(metal)
	var posts := MeshInstance3D.new()
	posts.mesh = st.commit()
	posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(posts)


func _build_deck(path: Array[PackedVector3Array]) -> void:
	if deck_width <= 0.0:
		return
	# A ring from the top of the wall out to a plain rectangle: each point on
	# the wall's rounded outline is pushed out along its normal until it meets
	# the rectangle.
	var rc := minf(corner_radius, minf(field_width, field_length) * 0.5)
	var reach := rc + deck_width
	var points := path[0]
	var normals := path[1]
	var outer := PackedVector3Array()
	for i in points.size():
		var n := normals[i]
		var center := points[i] - n * rc
		var s := minf(reach / maxf(absf(n.x), 1e-4), reach / maxf(absf(n.z), 1e-4))
		outer.append(center + n * s)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := 0.0
	var y := Vector3.UP * wall_height
	for i in points.size():
		var j := (i + 1) % points.size()
		var seg := points[i].distance_to(points[j])
		var a := points[i] + y
		var b := points[j] + y
		var c := outer[j] + y
		var d := outer[i] + y
		var wa := 0.0
		var wd := points[i].distance_to(outer[i])
		var wc := points[j].distance_to(outer[j])
		Geo.add_tri_visual(st, a, b, c, Vector3.UP, Vector3.UP, Vector3.UP,
				Vector2(u, wa), Vector2(u + seg, wa), Vector2(u + seg, wc))
		Geo.add_tri_visual(st, a, c, d, Vector3.UP, Vector3.UP, Vector3.UP,
				Vector2(u, wa), Vector2(u + seg, wc), Vector2(u, wd))
		u += seg
	st.generate_tangents()
	var mat := ShaderMaterial.new()
	mat.shader = CONCRETE
	mat.set_shader_parameter(&"joint_spacing", Vector2(2.0, 0.0))
	mat.set_shader_parameter(&"base_color", Color(0.56, 0.55, 0.52))
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_holder("Deck").add_child(mi)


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
	var gw := minf(goal_width * 0.5, hx - 0.1)
	for c in 4:
		for i in corner_steps + 1:
			var a := (c + float(i) / corner_steps) * PI * 0.5
			var n := Vector3(cos(a), 0.0, sin(a))
			points.append(centers[c] + n * rc)
			normals.append(n)
		# Points at the goal posts on the end walls, which follow corners 0
		# (+Z end, running toward -X) and 2 (-Z end, running toward +X).
		if c == 0 or c == 2:
			var end := 1.0 if c == 0 else -1.0
			for x: float in [gw * end, -gw * end]:
				points.append(Vector3(x, 0, field_length * 0.5 * end))
				normals.append(Vector3(0, 0, end))
	return [points, normals]


## Sweeps [param profile] along [param path] and adds the mesh (and, if
## [param collide], a matching trimesh collider) to [param parent].
## Profile entries are (inward offset, height, normal inward, normal up).
## With [param cut_goals], leaves out the goal mouths in the end walls.
func _add_swept(parent: Node3D, path: Array[PackedVector3Array], profile: Array[Vector4],
		mat: Material, collide: bool, shadows := true, cut_goals := false) -> void:
	var points := path[0]
	var normals := path[1]
	var mesh := Geo.TriMesh.new()
	mesh.cast_shadows = shadows
	var count := points.size()
	# UVs in meters: u along the wall face, v along the profile.
	var vs: Array[float] = [0.0]
	for k in range(1, profile.size()):
		vs.append(vs[k - 1] + Vector2(profile[k].x, profile[k].y).distance_to(Vector2(profile[k - 1].x, profile[k - 1].y)))
	var u := 0.0
	for i in count:
		var j := (i + 1) % count
		var u2 := u + points[i].distance_to(points[j])
		var in_goal := cut_goals and _in_goal_span(points[i], normals[i]) and _in_goal_span(points[j], normals[j])
		for k in profile.size() - 1:
			if in_goal and profile[k + 1].y <= _goal_top() + 1e-4:
				continue
			var a := _profile_point(points[i], normals[i], profile[k])
			var b := _profile_point(points[j], normals[j], profile[k])
			var c := _profile_point(points[j], normals[j], profile[k + 1])
			var d := _profile_point(points[i], normals[i], profile[k + 1])
			var na := _profile_normal(normals[i], profile[k])
			var nb := _profile_normal(normals[j], profile[k])
			var nc := _profile_normal(normals[j], profile[k + 1])
			var nd := _profile_normal(normals[i], profile[k + 1])
			mesh.add_quad(a, b, c, d, na, nb, nc, nd,
					Vector2(u, vs[k]), Vector2(u2, vs[k]), Vector2(u2, vs[k + 1]), Vector2(u, vs[k + 1]))
		u = u2
	mesh.build(parent, mat, collide)


func _in_goal_span(p: Vector3, n: Vector3) -> bool:
	return absf(n.z) > 0.999 and absf(p.x) <= goal_width * 0.5 + 1e-3


## Closed circle profile (for pipes swept along the wall) around
## [param center] = (inward offset, height).
func _tube_profile(center: Vector2, radius: float, steps: int) -> Array[Vector4]:
	var profile: Array[Vector4] = []
	for i in steps + 1:
		var a := float(i) / steps * TAU
		var n := Vector2(cos(a), sin(a))
		var p := center + n * radius
		profile.append(Vector4(p.x, p.y, n.x, n.y))
	return profile


func _profile_length(profile: Array[Vector4]) -> float:
	var total := 0.0
	for k in range(1, profile.size()):
		total += Vector2(profile[k].x, profile[k].y).distance_to(Vector2(profile[k - 1].x, profile[k - 1].y))
	return total


func _profile_point(wall_point: Vector3, outward: Vector3, p: Vector4) -> Vector3:
	return wall_point - outward * p.x + Vector3.UP * p.y


func _profile_normal(outward: Vector3, p: Vector4) -> Vector3:
	return (-outward * p.z + Vector3.UP * p.w).normalized()


func _visual_holder(holder_name: String) -> Node3D:
	var holder := Node3D.new()
	holder.name = holder_name
	holder.set_meta(GENERATED_META, true)
	add_child(holder)
	return holder


func _static_body(body_name: String, kind: Surface.Kind) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = Surface.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta(GENERATED_META, true)
	Surface.tag(body, kind)
	add_child(body)
	return body
