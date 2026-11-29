extends GutTest
## Checks the generated greybox layout with ray casts, which also proves the
## trimesh faces point into the arena (back faces don't collide).

var world: SimWorld


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, Surface.LAYER_WORLD)
	return world.get_world_3d().direct_space_state.intersect_ray(q)


func test_floor_at_zero_and_flat() -> void:
	var hit := _ray(Vector3(3, 5, -7), Vector3(3, -5, -7))
	assert_false(hit.is_empty(), "no floor under the field")
	assert_almost_eq(hit.position.y, 0.0, 0.01)
	assert_eq(Surface.kind_of(hit.collider), Surface.Kind.FLAT)


func test_side_wall_vert_is_at_field_edge() -> void:
	var a := world.arena
	var hit := _ray(Vector3(0, a.wall_height - 0.5, 0), Vector3(100, a.wall_height - 0.5, 0))
	assert_false(hit.is_empty(), "ray from inside didn't hit the side wall")
	assert_almost_eq(hit.position.x, a.field_width * 0.5, 0.05)
	assert_eq(Surface.kind_of(hit.collider), Surface.Kind.RAMP)
	assert_almost_eq(hit.normal.x, -1.0, 0.02, "wall should face inward")


func test_transition_curves_up_from_floor() -> void:
	var a := world.arena
	# Halfway up the transition, the surface is inward of the wall face and
	# tilted 45°-ish toward the field. (Wide of the goal mouth.)
	var h := a.transition_radius * (1.0 - cos(PI / 4.0))
	var x := a.goal_width * 0.5 + 10.0
	var hit := _ray(Vector3(x, h, a.field_length * 0.25), Vector3(x, h, 400))
	assert_false(hit.is_empty())
	var expected_z := a.field_length * 0.5 - (a.transition_radius - a.transition_radius * sin(PI / 4.0))
	assert_almost_eq(hit.position.z, expected_z, 0.1)
	assert_almost_eq(hit.normal.y, cos(PI / 4.0), 0.05)
	assert_lt(hit.normal.z, -0.5, "transition should face back into the field")


func test_rounded_corner() -> void:
	var a := world.arena
	var dir := Vector3(1, 0, 1).normalized()
	var hit := _ray(Vector3(0, a.wall_height - 0.5, 0), dir * 200 + Vector3(0, a.wall_height - 0.5, 0))
	assert_false(hit.is_empty())
	var rc := a.corner_radius
	var center := Vector2(a.field_width * 0.5 - rc, a.field_length * 0.5 - rc)
	var dist := Vector2(hit.position.x, hit.position.z).distance_to(center)
	assert_almost_eq(dist, rc, 0.15, "corner hit should lie on the corner arc")


func test_fence_above_coping_and_ceiling() -> void:
	var a := world.arena
	var hit := _ray(Vector3(0, a.wall_height + 3, 0), Vector3(0, a.wall_height + 3, 200))
	assert_false(hit.is_empty(), "no fence above the coping")
	assert_eq(Surface.kind_of(hit.collider), Surface.Kind.FENCE)
	var up := _ray(Vector3(0, 1, 0), Vector3(0, 100, 0))
	assert_false(up.is_empty(), "no ceiling")
	assert_almost_eq(up.position.y, a.ceiling_height, 0.01)
	assert_eq(Surface.kind_of(up.collider), Surface.Kind.CEILING)


func test_rebuild_does_not_duplicate() -> void:
	var before := world.arena.get_child_count()
	world.arena.build()
	assert_eq(world.arena.get_child_count(), before)


func test_transition_normals_are_smooth() -> void:
	# Sample the end wall's transition at many heights. The flat triangle
	# normals step by several degrees; the smoothed ones should track the
	# true curve closely.
	var a := world.arena
	var r := a.transition_radius
	var x := a.goal_width * 0.5 + 10.0
	var worst := 0.0
	for i in range(1, 40):
		var theta := PI * 0.5 * i / 40.0
		var h := r - r * cos(theta)
		var hit := _ray(Vector3(x, h, 0), Vector3(x, h, 400))
		assert_false(hit.is_empty())
		# True normal at the hit point: its angle around the arc's center,
		# which sits r in from the wall face and r up.
		var d: float = a.field_length * 0.5 - hit.position.z
		var hit_theta := atan2(r - d, r - hit.position.y)
		var expected := Vector3(0, cos(hit_theta), -sin(hit_theta))
		worst = maxf(worst, rad_to_deg(Surface.normal_at(hit).angle_to(expected)))
	assert_lt(worst, 1.0, "smoothed normal should be within 1° of the true curve")


func test_goal_mouth_is_open_and_boxed_in() -> void:
	var a := world.arena
	var back := a.field_length * 0.5 + a.goal_depth
	for end: float in [-1.0, 1.0]:
		var hit := _ray(Vector3(0, 1.0, 0), Vector3(0, 1.0, 200.0 * end))
		assert_false(hit.is_empty())
		assert_almost_eq(absf(hit.position.z), back, 0.05, "ray through the mouth hits the goal's back wall")
		assert_eq(Surface.kind_of(hit.collider), Surface.Kind.WALL)
		# Beside the goal the bowl is still there.
		hit = _ray(Vector3(a.goal_width * 0.5 + 1.0, 1.0, 0), Vector3(a.goal_width * 0.5 + 1.0, 1.0, 200.0 * end))
		assert_eq(Surface.kind_of(hit.collider), Surface.Kind.RAMP)
		# Above the mouth the vert and coping remain.
		hit = _ray(Vector3(0, a.wall_height - 0.5, 0), Vector3(0, a.wall_height - 0.5, 200.0 * end))
		assert_almost_eq(absf(hit.position.z), a.field_length * 0.5, 0.05)
		# The goal floor is rideable.
		hit = _ray(Vector3(0, 2, (back - 1.0) * end), Vector3(0, -2, (back - 1.0) * end))
		assert_eq(Surface.kind_of(hit.collider), Surface.Kind.FLAT)
		assert_almost_eq(hit.position.y, 0.0, 0.01)


func test_goal_cut_is_capped_at_the_posts() -> void:
	# Low along the end wall from the side: the ray meets the cap where the
	# transition was cut, not the inside of the goal.
	var a := world.arena
	var z := a.field_length * 0.5 - 0.3
	var hit := _ray(Vector3(a.goal_width * 0.5 + 3.0, 0.1, z), Vector3(0, 0.1, z))
	assert_false(hit.is_empty())
	assert_almost_eq(hit.position.x, a.goal_width * 0.5, 0.05)


func test_goal_crossed() -> void:
	var a := world.arena
	var line := a.field_length * 0.5
	assert_eq(a.goal_crossed(Vector3(0, 1, line + 0.5), 1.0), 0, "only partly over the line")
	assert_eq(a.goal_crossed(Vector3(0, 1, line + 1.05), 1.0), 1)
	assert_eq(a.goal_crossed(Vector3(2, 1, -line - 1.05), 1.0), -1)
	assert_eq(a.goal_crossed(Vector3(a.goal_width, 1, line + 2.0), 1.0), 0, "wide of the posts")
