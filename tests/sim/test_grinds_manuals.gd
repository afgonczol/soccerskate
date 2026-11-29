extends GutTest
## Grinds on rails, ledges and the coping, and manuals linking combos
## (DESIGN §5).

const GRIND := PlayerInput.GRIND
const FLIP := PlayerInput.FLIP
const JUMP := PlayerInput.JUMP

var world: SimWorld
var s: Skater


func before_each() -> void:
	world = SimWorld.new()
	add_child_autofree(world)
	await wait_physics_frames(1)
	s = world.add_skater()
	world.settle(s)
	s.boost = 0.0


## A free rail 0.6 m up along Z, from z = 20 to z = 4.
func _add_rail() -> GrindRail:
	var rail := GrindRail.new()
	rail.points = PackedVector3Array([Vector3(0, 0.6, 20), Vector3(0, 0.6, 4)])
	world.add_child(rail)
	return rail


## Stick input that keeps the balance meter centered: press against the
## lean, ahead of how fast it's moving.
func _balance_stick() -> float:
	return clampf(-(s.balance * 3.0 + s.balance_vel * 0.8), -1.0, 1.0)


func _grind_index() -> int:
	return GrindRail.all(s).find(_last_rail)


var _last_rail: GrindRail


func test_rail_locks_on_grinds_to_the_end_and_banks() -> void:
	_last_rail = _add_rail()
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.4, 0.02, 24)))
	world.settle(s)
	s.velocity = s.nose() * 9.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	var locked := world.step_until(func() -> bool: return s.is_grinding(), 60)
	assert_gt(locked, 0, "holding grind next to the rail should lock on")
	assert_eq(s.grind_rail, _grind_index())
	assert_almost_eq(s.global_position.x, 0.0, 0.01, "on the rail")
	assert_almost_eq(s.global_position.y, 0.6, 0.01)
	assert_eq(s.trick_book.get_trick(s.hold_trick).display_name, "50-50")
	var ticks := 0
	while s.is_grinding() and ticks < 300:
		s.input.set_values(Vector2(_balance_stick(), 0), 0.0, 0.0, GRIND)
		world.step()
		ticks += 1
	assert_false(s.is_grinding())
	assert_lt(s.global_position.z, 4.5, "rode off the far end")
	assert_eq(s.bails, 0, "kept balance")
	assert_eq(s.launch_kind, Surface.Kind.RAMP, "coming off a rail is a ramp launch")
	assert_eq(s.combo_keys.size(), 1)
	s.input.clear()
	world.step_until(func() -> bool: return s.grounded, 120)
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)
	assert_gt(s.last_bank_score, 200.0, "points for ~1.7 s of grinding")


func test_losing_balance_on_a_rail_bails() -> void:
	_last_rail = _add_rail()
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.4, 0.02, 24)))
	world.settle(s)
	s.velocity = s.nose() * 9.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	world.step_until(func() -> bool: return s.is_grinding(), 60)
	# Push the wrong way.
	var ticks := world.step_until(func() -> bool:
		s.input.set_values(Vector2(signf(s.balance), 0), 0.0, 0.0, GRIND)
		return not s.is_grinding(), 240)
	assert_gt(ticks, 0)
	assert_eq(s.bails, 1)
	assert_true(s.combo_keys.is_empty())
	assert_gt(s.global_position.z, 4.5, "fell off before the end")


func test_jumping_off_a_rail_keeps_the_combo_going() -> void:
	_last_rail = _add_rail()
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.4, 0.02, 24)))
	world.settle(s)
	s.velocity = s.nose() * 9.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	world.step_until(func() -> bool: return s.is_grinding(), 60)
	for i in 30:
		s.input.set_values(Vector2(_balance_stick(), 0), 0.0, 0.0, GRIND)
		world.step()
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	assert_false(s.is_grinding())
	assert_gt(s.velocity.y, 3.0, "popped off")
	assert_eq(s.launch_kind, Surface.Kind.RAMP)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, FLIP)
	world.step()
	s.input.clear()
	assert_eq(s.combo_keys.size(), 2, "grind + kickflip")
	assert_almost_eq(s.combo_points[1], 100.0, 0.01, "the flip after a rail is full value")
	world.step_until(func() -> bool: return s.grounded, 120)
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)


func test_coping_grind_and_pop_back_into_the_bowl() -> void:
	# Just above the +X side coping, moving along it.
	var x := world.arena.field_width * 0.5
	var h := world.arena.wall_height
	s.reset_to(Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), Vector3(x - 0.3, h + 0.5, 0)))
	s.velocity = Vector3(0, -1, -10)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	world.step()
	assert_true(s.is_grinding(), "should lock onto the coping")
	assert_eq((GrindRail.all(s)[s.grind_rail] as Node).name, &"CopingRail")
	for i in 40:
		s.input.set_values(Vector2(_balance_stick(), 0), 0.0, 0.0, GRIND)
		world.step()
	assert_true(s.is_grinding())
	assert_almost_eq(s.global_position.y, h + 0.032, 0.02)
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
	world.step()
	s.input.clear()
	var landed := world.step_until(func() -> bool: return s.grounded, 240)
	assert_gt(landed, 0)
	assert_lt(s.global_position.x, x, "landed back in the bowl")
	assert_true(s.last_landing_clean)
	assert_eq(s.banks, 1)


func test_ledge_edge_is_grindable_and_top_is_rideable() -> void:
	var ledge := GrindLedge.new()
	ledge.position = Vector3(0, 0, 10)
	world.add_child(ledge)
	await wait_physics_frames(1)
	# Rolling alongside the ledge's +X edge.
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.75, 0.02, 20)))
	world.settle(s)
	s.velocity = s.nose() * 8.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	var locked := world.step_until(func() -> bool: return s.is_grinding(), 90)
	assert_gt(locked, 0, "hops onto the ledge edge")
	assert_almost_eq(s.global_position.y, ledge.height, 0.02)
	# Landing on top of the ledge is a normal flat landing.
	s.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 10)))
	s.input.clear()
	world.step_until(func() -> bool: return s.grounded, 120)
	assert_true(s.grounded)
	assert_almost_eq(s.global_position.y, ledge.height, 0.05)
	assert_eq(s.surface_kind, Surface.Kind.FLAT)


func test_rails_do_not_block_skaters() -> void:
	_add_rail()
	s.reset_to(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(-3, 0.02, 12)))
	world.settle(s)
	s.velocity = s.nose() * 8.0
	world.step(60)
	assert_gt(s.global_position.x, 3.0, "rolled straight through the rail")


func test_manual_links_two_airs_into_one_combo() -> void:
	# Ollie + kickflip, land holding grind into a manual, ollie + flip
	# again, land: one combo of kickflip, manual, heelflip.
	s.velocity = s.nose() * 8.0
	for leg in 2:
		s.input.set_values(Vector2.ZERO, 0.0, 0.0, JUMP)
		world.step()
		s.input.set_values(Vector2(1.0 if leg == 1 else 0.0, 0), 0.0, 0.0, FLIP)
		world.step()
		s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND if leg == 0 else 0)
		world.step_until(func() -> bool: return s.grounded, 120)
		assert_true(s.last_landing_clean)
		if leg == 0:
			assert_true(s.is_manualing(), "landing holding grind starts a manual")
			assert_eq(s.banks, 0, "the combo carries on")
			for i in 60:
				s.input.set_values(Vector2(0, _balance_stick()), 0.0, 0.0, GRIND)
				world.step()
			assert_true(s.is_manualing())
			assert_eq(s.bails, 0)
	assert_eq(s.banks, 1)
	assert_eq(s.recent_keys.size(), 3, "kickflip + manual + heelflip")
	assert_eq(ComboRules.trick_name(s.recent_keys[1], s.trick_book), "Manual")


func test_manual_without_balance_bails() -> void:
	s.velocity = s.nose() * 8.0
	s.input.set_values(Vector2.ZERO, 0.0, 0.0, GRIND)
	world.step()
	assert_true(s.is_manualing(), "grind on flat ground is a manual")
	var ticks := world.step_until(func() -> bool: return not s.is_manualing(), 300)
	assert_gt(ticks, 0)
	assert_eq(s.bails, 1)
	assert_true(s.grounded, "still rolling")


func test_releasing_a_manual_banks_it() -> void:
	s.velocity = s.nose() * 8.0
	for i in 60:
		s.input.set_values(Vector2(0, _balance_stick()), 0.0, 0.0, GRIND)
		world.step()
	s.input.clear()
	world.step()
	assert_false(s.is_manualing())
	assert_eq(s.banks, 1)
	assert_gt(s.boost, 0.0)


func test_no_pushing_on_a_manual() -> void:
	s.velocity = s.nose() * 4.0
	s.input.set_values(Vector2.ZERO, 1.0, 0.0, GRIND)
	world.step(20)
	assert_lt(s.forward_speed(), 4.0, "push does nothing while manualing")
