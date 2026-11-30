extends GutTest
## Rollback state goes over the wire with compact serializers (NetSchema).
## They must be lossless: a peer has to restore exactly what the host
## simulated, or re-simulations drift.

var world: SimWorld


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)


func _assert_round_trip(node: Object, props: Array[String]) -> void:
	var schema := NetSchema.for_state(node, props)
	for path in props:
		var value: Variant = node.get(path.trim_prefix(":"))
		if not schema.has(path):
			continue
		var buf := StreamPeerBuffer.new()
		(schema[path] as NetworkSchemaSerializer).encode(value, buf)
		buf.seek(0)
		var back: Variant = (schema[path] as NetworkSchemaSerializer).decode(buf)
		assert_eq(back, value, "%s changed on the wire" % path)


func test_skater_state_survives_the_wire() -> void:
	var s := world.add_skater()
	s.input.set_values(Vector2(0.7, 0.3), 1.0, 0.0, PlayerInput.JUMP | PlayerInput.BOOST)
	s.boost = 77.123456789
	world.step(45)  # moving, jumping, boosting: messy floats everywhere
	s.global_basis = Basis(Vector3(0.3, 0.9, 0.1).normalized(), 1.234) * s.global_basis
	_assert_round_trip(s, Skater.STATE_PROPERTIES)
	var schema := NetSchema.for_state(s, Skater.STATE_PROPERTIES)
	assert_true(schema.has(":global_transform"))
	assert_true(schema.has(":grounded"))


func test_ball_and_match_state_survive_the_wire() -> void:
	world.add_skater()
	var ball := world.add_ball(Vector3(3, 5, 7))
	ball.velocity = Vector3(1.1, -2.2, 3.3)
	world.step(30)
	_assert_round_trip(ball, Ball.STATE_PROPERTIES)
	var m := world.add_match()
	m.restart()
	world.step(10)
	_assert_round_trip(m, SoccerMatch.STATE_PROPERTIES)
