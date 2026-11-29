extends Node3D
## Looks of a skater: a stylized rider on a skateboard with rocket nozzles
## under the tail, posed procedurally from simulation state. Reads the
## simulation only; never writes it.
##
## Board space (this node's frame, same as the Skater's): origin at the
## wheels' contact point, +Y up off the deck, nose toward -Z. The rider
## stands regular (left foot forward), facing +X, the board's toe side.

const BoostFx := preload("res://src/presentation/boost_fx.gd")

## Render layer for skater meshes, so decals (graffiti) skip them.
const LAYER_SKATER := 1 << 1

## Set from the skater's team when it has one.
@export var team_color: Color = Palette.TEAM_A
@export var skin_color: Color = Color(0.86, 0.64, 0.48)
@export var pants_color: Color = Color(0.15, 0.17, 0.23)

# Board dimensions.
const DECK_LENGTH := 0.86
const DECK_WIDTH := 0.24
const DECK_THICK := 0.02
const DECK_BOTTOM := 0.088
const KICK_START := 0.27
const KICK_LIFT := 0.07
const WHEEL_RADIUS := 0.04
const AXLE_Z := 0.27
const DECK_TOP := DECK_BOTTOM + DECK_THICK

# Rider dimensions.
const THIGH := 0.44
const SHIN := 0.44
const UPPER_ARM := 0.28
const FOREARM := 0.27
const FRONT_FOOT := Vector3(0.02, DECK_TOP, -0.2)
const BACK_FOOT := Vector3(0.02, DECK_TOP, 0.23)
const ANKLE_UP := 0.075
const HIP_HALF := 0.1
const SPINE := 0.5
const SHOULDER_HALF := 0.19
const STAND_HEIGHT := 0.94
const CROUCH_HEIGHT := 0.66

var _skater: Skater
## Everything on the board (deck, trucks, wheels, nozzles, boost effects),
## so flip tricks and grind poses can turn it under the rider.
var _board: Node3D
var _wheels: Array[Node3D] = []
var _wheel_angle := 0.0

var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _knees: Array[MeshInstance3D] = []
var _shoes: Array[MeshInstance3D] = []
var _upper_arms: Array[MeshInstance3D] = []
var _forearms: Array[MeshInstance3D] = []
var _hands: Array[MeshInstance3D] = []
var _hips: MeshInstance3D
var _torso: MeshInstance3D
var _head: Node3D

# Pose state (presentation only).
var _crouch := 0.3
var _crouch_vel := 0.0
var _lean := 0.0
var _pitch_lean := 0.0
var _prev_nose := Vector3.ZERO
var _prev_landings := 0
var _prev_jumps := 0
var _arm_swing := 0.0
var _visual_yaw := 0.0
var _time := 0.0


func _ready() -> void:
	_skater = get_parent() as Skater
	if _skater:
		team_color = Palette.team_color(_skater.team)
	_board = Node3D.new()
	_board.name = "Board"
	add_child(_board)
	_build_board()
	_build_rider()
	var fx := BoostFx.new()
	fx.name = "BoostFx"
	fx.team_color = team_color
	_board.add_child(fx)
	var tfx := TrickFx.new()
	tfx.name = "TrickFx"
	tfx.team_color = team_color
	add_child(tfx)
	if _skater != null:
		_prev_landings = _skater.landings
		_prev_nose = _skater.nose()


func _process(delta: float) -> void:
	if _skater == null or delta <= 0.0:
		return
	_time += delta
	_update_wheels(delta)
	_update_pose(delta)


# --- Board ------------------------------------------------------------------

func _build_board() -> void:
	var grip := _mat(Color(0.07, 0.07, 0.08), 0.95)
	var paint := _mat(team_color.darkened(0.1), 0.45)
	var steel := _mat(Color(0.72, 0.73, 0.76), 0.3, 0.9)
	var urethane := _mat(Color(0.96, 0.93, 0.84), 0.5)
	var dark_metal := _mat(Color(0.16, 0.16, 0.18), 0.35, 0.8)

	var deck := MeshInstance3D.new()
	deck.mesh = _deck_mesh(grip, paint)
	_add(deck)

	for z: float in [-AXLE_Z, AXLE_Z]:
		_add_box(Vector3(0.07, 0.016, 0.09), Vector3(0, DECK_BOTTOM - 0.008, z), steel)
		_add_box(Vector3(0.035, 0.03, 0.035), Vector3(0, DECK_BOTTOM - 0.03, z), steel)
		_add_box(Vector3(0.2, 0.024, 0.03), Vector3(0, WHEEL_RADIUS + 0.008, z), steel)
		for x: float in [-0.115, 0.115]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, WHEEL_RADIUS, z)
			_board.add_child(pivot)
			var cyl := CylinderMesh.new()
			cyl.top_radius = WHEEL_RADIUS
			cyl.bottom_radius = WHEEL_RADIUS
			cyl.height = 0.036
			cyl.radial_segments = 14
			cyl.rings = 1
			var wheel := MeshInstance3D.new()
			wheel.mesh = cyl
			wheel.material_override = urethane
			wheel.rotation.z = PI * 0.5
			wheel.layers = LAYER_SKATER
			pivot.add_child(wheel)
			var core := MeshInstance3D.new()
			var core_mesh := CylinderMesh.new()
			core_mesh.top_radius = WHEEL_RADIUS * 0.5
			core_mesh.bottom_radius = WHEEL_RADIUS * 0.5
			core_mesh.height = 0.038
			core_mesh.radial_segments = 8
			core.mesh = core_mesh
			core.material_override = _mat(team_color, 0.4)
			core.rotation.z = PI * 0.5
			core.layers = LAYER_SKATER
			pivot.add_child(core)
			_wheels.append(pivot)

	# Rocket nozzles under the tail, angled back and a little down.
	for x: float in [-0.055, 0.055]:
		var nozzle := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.026
		cyl.bottom_radius = 0.036
		cyl.height = 0.11
		cyl.radial_segments = 10
		nozzle.mesh = cyl
		nozzle.material_override = dark_metal
		nozzle.position = Vector3(x, DECK_BOTTOM - 0.022, 0.38)
		nozzle.rotation.x = PI * 0.5 - 0.12
		nozzle.layers = LAYER_SKATER
		_board.add_child(nozzle)
		var ring := MeshInstance3D.new()
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.022
		ring_mesh.outer_radius = 0.034
		ring_mesh.rings = 10
		ring_mesh.ring_segments = 6
		ring.mesh = ring_mesh
		var glow := StandardMaterial3D.new()
		glow.albedo_color = team_color
		glow.emission_enabled = true
		glow.emission = team_color
		glow.emission_energy_multiplier = 2.0
		ring.material_override = glow
		ring.position = Vector3(0, 0.056, 0)
		ring.layers = LAYER_SKATER
		nozzle.add_child(ring)


## Deck with rounded ends and kicktails: grip tape on top, team paint
## underneath and on the edges.
func _deck_mesh(grip: Material, paint: Material) -> ArrayMesh:
	var rows := 28
	var cols := 8
	var half := DECK_LENGTH * 0.5
	var end_r := DECK_WIDTH * 0.5
	var outline: Array[PackedVector3Array] = []  # per row: points across, bottom surface
	for r in rows + 1:
		var z := lerpf(-half, half, float(r) / rows)
		var az := absf(z)
		var w := end_r
		if az > half - end_r:
			w = maxf(end_r * sqrt(maxf(1.0 - pow((az - (half - end_r)) / end_r, 2.0), 0.0)), 0.01)
		var lift := 0.0
		if az > KICK_START:
			lift = KICK_LIFT * pow((az - KICK_START) / (half - KICK_START), 1.6)
		var row := PackedVector3Array()
		for c in cols + 1:
			var x := lerpf(-w, w, float(c) / cols)
			# Slight concave across the deck.
			var concave := 0.006 * pow(x / end_r, 2.0)
			row.append(Vector3(x, DECK_BOTTOM + lift + concave, z))
		outline.append(row)

	var up := Vector3(0, DECK_THICK, 0)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom := SurfaceTool.new()
	bottom.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		for c in cols:
			var a := outline[r][c]
			var b := outline[r][c + 1]
			var cc := outline[r + 1][c + 1]
			var d := outline[r + 1][c]
			_tri(top, a + up, b + up, cc + up)
			_tri(top, a + up, cc + up, d + up)
			_tri(bottom, a, cc, b)
			_tri(bottom, a, d, cc)
		# Edges along both sides.
		for c: int in [0, cols]:
			var a := outline[r][c]
			var d := outline[r + 1][c]
			if c == 0:
				_tri(bottom, a, a + up, d + up)
				_tri(bottom, a, d + up, d)
			else:
				_tri(bottom, a, d + up, a + up)
				_tri(bottom, a, d, d + up)
	var mesh := ArrayMesh.new()
	for pair: Array in [[top, grip], [bottom, paint]]:
		var st: SurfaceTool = pair[0]
		st.index()
		st.generate_normals()
		st.set_material(pair[1])
		st.commit(mesh)
	return mesh


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _update_wheels(delta: float) -> void:
	_wheel_angle -= _skater.forward_speed() / WHEEL_RADIUS * delta if _skater.grounded else 0.0
	for w in _wheels:
		w.rotation.x = _wheel_angle


# --- Rider ------------------------------------------------------------------

func _build_rider() -> void:
	var hoodie := _mat(team_color, 0.8, 0.0, true)
	var hoodie_dark := _mat(team_color.darkened(0.25), 0.8, 0.0, true)
	var pants := _mat(pants_color, 0.85, 0.0, true)
	var skin := _mat(skin_color, 0.6, 0.0, true)
	var shoe := _mat(Color(0.95, 0.95, 0.93), 0.6, 0.0, true)
	var sole := _mat(team_color.darkened(0.4), 0.7)
	var helmet := _mat(Color(0.96, 0.96, 0.95), 0.25, 0.0, true)
	var visor := _mat(Color(0.05, 0.06, 0.08), 0.1, 0.6)

	for i in 2:
		_thighs.append(_limb(THIGH, 0.085, pants))
		_shins.append(_limb(SHIN, 0.072, pants))
		_knees.append(_sphere(0.078, pants))
		var s := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.062
		cap.height = 0.3
		cap.radial_segments = 10
		cap.rings = 3
		s.mesh = cap
		s.material_override = shoe
		s.layers = LAYER_SKATER
		add_child(s)
		var sole_mi := MeshInstance3D.new()
		var sole_box := BoxMesh.new()
		# The shoe's capsule runs along its local Y; local +X points down.
		sole_box.size = Vector3(0.022, 0.3, 0.118)
		sole_mi.mesh = sole_box
		sole_mi.material_override = sole
		sole_mi.position = Vector3(0.048, 0, 0)
		sole_mi.layers = LAYER_SKATER
		s.add_child(sole_mi)
		_shoes.append(s)
		_upper_arms.append(_limb(UPPER_ARM, 0.062, hoodie))
		_forearms.append(_limb(FOREARM, 0.055, hoodie_dark))
		_hands.append(_sphere(0.062, skin))

	_hips = MeshInstance3D.new()
	var hips_mesh := CapsuleMesh.new()
	hips_mesh.radius = 0.13
	hips_mesh.height = 0.38
	hips_mesh.radial_segments = 10
	_hips.mesh = hips_mesh
	_hips.material_override = pants
	_hips.layers = LAYER_SKATER
	add_child(_hips)

	_torso = MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.18
	torso_mesh.height = 0.62
	torso_mesh.radial_segments = 12
	torso_mesh.rings = 4
	_torso.mesh = torso_mesh
	_torso.material_override = hoodie
	_torso.layers = LAYER_SKATER
	add_child(_torso)
	# Hood bunched at the back of the neck, and a chest stripe.
	var hood := _sphere(0.12, hoodie_dark)
	remove_child(hood)
	hood.position = Vector3(-0.08, 0.27, 0)
	hood.scale = Vector3(0.9, 0.7, 1.3)
	_torso.add_child(hood)

	_head = Node3D.new()
	add_child(_head)
	var face := MeshInstance3D.new()
	var face_mesh := SphereMesh.new()
	face_mesh.radius = 0.14
	face_mesh.height = 0.29
	face.mesh = face_mesh
	face.material_override = skin
	face.layers = LAYER_SKATER
	_head.add_child(face)
	var shell := MeshInstance3D.new()
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.165
	shell_mesh.height = 0.165
	shell_mesh.is_hemisphere = true
	shell.mesh = shell_mesh
	shell.material_override = helmet
	shell.position = Vector3(0, 0.0, 0)
	shell.layers = LAYER_SKATER
	_head.add_child(shell)
	var band := MeshInstance3D.new()
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.167
	band_mesh.bottom_radius = 0.167
	band_mesh.height = 0.035
	band.mesh = band_mesh
	band.material_override = _mat(team_color, 0.4, 0.0, true)
	band.position = Vector3(0, 0.03, 0)
	band.layers = LAYER_SKATER
	_head.add_child(band)
	var goggles := MeshInstance3D.new()
	var goggles_mesh := BoxMesh.new()
	goggles_mesh.size = Vector3(0.05, 0.055, 0.17)
	goggles.mesh = goggles_mesh
	goggles.material_override = visor
	goggles.position = Vector3(0.118, 0.0, 0)
	goggles.layers = LAYER_SKATER
	_head.add_child(goggles)


func _update_pose(delta: float) -> void:
	var s := _skater
	var grounded := s.grounded
	var grinding := s.is_grinding()
	var speed := s.velocity.length()
	var boosting := s.is_boosting()
	var inp := s.input
	var book := s.trick_book
	var flip_def := book.get_trick(s.flip_trick) if book else null
	var grab_def := book.get_trick(s.grab_trick) if book else null
	var hold_def := book.get_trick(s.hold_trick) if book else null

	# Carving lean from how fast the board is turning.
	var nose := s.nose()
	var yaw_rate := 0.0
	if _prev_nose != Vector3.ZERO:
		var up := s.up()
		yaw_rate = _prev_nose.cross(nose).dot(up) / delta
	_prev_nose = nose
	var sliding := grounded and not s.is_manualing() and inp.brake > 0.3 and absf(inp.steer.x) > 0.3 and speed > 2.0
	var lean_target := 0.0
	if grounded:
		# Lean into the turn: toward the toe side (+X) when turning right.
		lean_target = clampf(-yaw_rate * s.forward_speed() / 14.0, -0.5, 0.5)
		if sliding:
			lean_target = -0.35 * signf(s.forward_speed())
	if grinding:
		# Wobble with the balance meter.
		lean_target = clampf(s.balance, -1.0, 1.0) * 0.45
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-8.0 * delta))
	var whacking := s.is_whacking()
	var pitch_target := 0.18 + (0.22 if boosting else 0.0) + (0.1 if inp.push > 0.3 and grounded else 0.0)
	if whacking:
		pitch_target = 0.45
	elif grab_def:
		pitch_target = 0.75
	elif s.is_manualing():
		pitch_target = 0.1 - clampf(s.balance, -1.0, 1.0) * 0.3
	_pitch_lean = lerpf(_pitch_lean, pitch_target, 1.0 - exp(-(10.0 if grab_def else 6.0) * delta))

	# Crouch: a spring toward a target, kicked by landings and jumps.
	var crouch_target := 0.28
	if boosting:
		crouch_target = 0.55
	if sliding:
		crouch_target = 0.6
	if not grounded:
		crouch_target = 0.7 if s.air_time > 0.15 else 0.1
	if grinding:
		crouch_target = 0.5
	if flip_def:
		crouch_target = 0.85
	if grab_def:
		crouch_target = 1.0
	if whacking:
		crouch_target = 0.6
	if s.landings != _prev_landings:
		_crouch_vel += 5.5 if s.last_landing_clean else 8.0
		_prev_landings = s.landings
	if s.jumps_used > _prev_jumps:
		_crouch_vel -= 6.0
	_prev_jumps = s.jumps_used
	_crouch_vel += (crouch_target - _crouch) * 140.0 * delta
	_crouch_vel *= exp(-14.0 * delta)
	_crouch = clampf(_crouch + _crouch_vel * delta, -0.15, 1.0)
	var c := _crouch
	# Pushing bobs a little.
	if grounded and inp.push > 0.3 and not boosting and not s.is_manualing():
		c += sin(_time * 7.0) * 0.04

	# Board under the rider: flips spin it, grabs pull it up to the hand,
	# grinds and manuals tip it onto one truck. Slides turn the whole skater
	# across the rail.
	var board_target := Transform3D.IDENTITY
	var feet_lift := 0.0
	var yaw_target := 0.0
	var flipping := flip_def != null
	# Board whack: gripped by the tail and swung from over the shoulder down
	# through the hit, in the swing direction.
	var grip := Vector3.ZERO
	if whacking:
		var p := 1.0 - clampf(s.whack_left / maxf(s.tuning.whack_time, 0.01), 0.0, 1.0)
		var d := s.global_basis.inverse() * s.whack_dir
		d.y = 0.0
		d = d.normalized() if d.length() > 0.1 else Vector3.FORWARD
		var side := d.cross(Vector3.UP)
		var theta := lerpf(deg_to_rad(125.0), deg_to_rad(-35.0), smoothstep(0.0, 0.6, p))
		var u := d * cos(theta) + Vector3.UP * sin(theta)
		grip = Vector3(0.1, 1.05, 0.0) + d * 0.25
		var b := Basis.looking_at(u, u.cross(side))
		board_target = Transform3D(b, grip - b * Vector3(0, DECK_BOTTOM, KICK_START + 0.12))
		feet_lift = 0.25
	elif flipping:
		var p := 1.0 - clampf(s.flip_left / maxf(flip_def.duration, 0.01), 0.0, 1.0)
		var e := smoothstep(0.0, 1.0, p)
		var turns := flip_def.board_turns * TAU * e
		var r := Basis(Vector3.UP, turns.y) * Basis(Vector3.RIGHT, turns.x) * Basis(Vector3.BACK, turns.z)
		var center := Vector3(0, DECK_BOTTOM + DECK_THICK * 0.5, 0)
		board_target = Transform3D(r, center - r * center + Vector3.UP * 0.18 * sin(PI * p))
		feet_lift = 0.34 * sin(PI * p)
	elif grab_def:
		board_target = Transform3D(Basis.IDENTITY, Vector3.UP * 0.3)
	elif hold_def:
		var a := deg_to_rad(hold_def.board_pitch_deg)
		# Nose up pivots on the back truck, nose down on the front.
		var pivot := Vector3(0, 0, AXLE_Z if a > 0.0 else -AXLE_Z)
		var r := Basis(Vector3.RIGHT, a)
		board_target = Transform3D(r, pivot - r * pivot)
		if grinding:
			yaw_target = deg_to_rad(hold_def.board_yaw_deg)
	if flipping or whacking:
		_board.transform = board_target
	else:
		_board.transform = _board.transform.interpolate_with(board_target, 1.0 - exp(-16.0 * delta))
	_visual_yaw = lerp_angle(_visual_yaw, yaw_target, 1.0 - exp(-14.0 * delta))
	transform = Transform3D(Basis(Vector3.UP, _visual_yaw), Vector3.ZERO)
	if s.is_knocked_down():
		# Knocked off the board: a tumble about the body's middle (visual
		# only, DESIGN §7).
		var p := 1.0 - s.knocked_left / maxf(s.tuning.knockdown_time, 0.01)
		var center := Vector3(0, 0.8, 0)
		var r := Basis(Vector3(0, 0, 1), -p * TAU) * Basis(Vector3.RIGHT, sin(p * PI) * 0.6)
		transform = Transform3D(r, center - r * center + Vector3.UP * 0.5 * sin(p * PI))
	var board := _board.transform

	# Hips, leaning into the turn and back on a powerslide.
	var hip_y := lerpf(STAND_HEIGHT, CROUCH_HEIGHT, c)
	if grab_def:
		hip_y -= 0.08
	var hip := Vector3(0.02 + _lean * 0.25, hip_y, 0.01)
	var lean_basis := Basis(Vector3(0, 0, 1), -_lean)
	var hip_front := hip + Vector3(0, 0, -HIP_HALF)
	var hip_back := hip + Vector3(0, 0, HIP_HALF)
	_hips.transform = Transform3D(lean_basis * Basis(Vector3(1, 0, 0), PI * 0.5), hip + Vector3(0, 0.03, 0))

	# Torso: lean forward (toward +X), into the turn, and a bit toward the
	# nose when boosting.
	var spine := (lean_basis * Basis(Vector3(0, 0, 1), -_pitch_lean)) * Vector3.UP
	if boosting:
		spine = (spine + Vector3(0, 0, -0.25)).normalized()
	var chest_base := hip + Vector3(0, 0.08, 0)
	var chest_top := chest_base + spine * SPINE
	_place(_torso, chest_base, chest_top, Vector3(0, 0, -1))
	var twist := Basis(Vector3.UP, 0.25)
	_torso.transform.basis = _torso.transform.basis * twist
	var shoulders: Array[Vector3] = [
		chest_top + Vector3(0, -0.06, -SHOULDER_HALF), chest_top + Vector3(0, -0.06, SHOULDER_HALF),
	]

	# A grab the arm can't reach pulls the board (and feet) the rest of the
	# way up to the hand.
	var grab_hand := -1
	var grab_target := Vector3.ZERO
	if whacking:
		grab_hand = 1
		grab_target = grip
	elif grab_def:
		grab_hand = 0 if grab_def.grab_point.z < -0.05 else 1
		grab_target = board * grab_def.grab_point
		var reach := UPPER_ARM + FOREARM - 0.04
		var to_board := grab_target - shoulders[grab_hand]
		if to_board.length() > reach:
			var shift := -to_board.normalized() * minf(to_board.length() - reach, 0.35)
			board = Transform3D(board.basis, board.origin + shift)
			_board.transform = board
			grab_target += shift

	# Legs. Feet ride the board, except during a flip when they kick off it.
	var feet: Array[Vector3] = [FRONT_FOOT, BACK_FOOT]
	var hip_joints: Array[Vector3] = [hip_front, hip_back]
	for i in 2:
		var free_feet := flipping or whacking
		var foot := (feet[i] if free_feet else board * feet[i]) + Vector3.UP * feet_lift
		var ankle := foot + Vector3(0.0, ANKLE_UP, 0.0)
		var splay := -1.0 if i == 0 else 1.0
		var knee := _ik(hip_joints[i], ankle, THIGH, SHIN, Vector3(1.0, 0.3 if grab_def else 0.0, splay * 0.45))
		_place(_thighs[i], hip_joints[i], knee)
		_place(_shins[i], knee, ankle)
		_knees[i].position = knee
		# Shoes lie across the board, toes toward +X.
		var shoe_basis := Basis(Vector3(0, 0, 1), -PI * 0.5) * Basis(Vector3(1, 0, 0), splay * 0.12)
		if not free_feet:
			shoe_basis = board.basis * shoe_basis
		_shoes[i].transform = Transform3D(shoe_basis, foot + Vector3(0.03, 0.055, 0))

	# Head turned to look down the board's nose.
	var neck := chest_top + spine * 0.17
	var look_yaw := 1.15
	var head_basis := Basis(Vector3.UP, look_yaw) * Basis(Vector3(0, 0, 1), -_lean * 0.5)
	_head.transform = Transform3D(head_basis, neck + Vector3(0, 0.02, 0))

	# Arms out for balance, up in the air, swept back when boosting.
	_arm_swing = lerpf(_arm_swing, _lean, 1.0 - exp(-5.0 * delta))
	var air := 0.0 if grounded else clampf(s.air_time * 4.0, 0.0, 1.0)
	if grinding or s.is_manualing():
		air = 0.6
	for i in 2:
		var side := -1.0 if i == 0 else 1.0  # front arm toward the nose
		var hand := shoulders[i] + Vector3(0.12 - _arm_swing * 0.3, -0.36 + c * 0.1, side * 0.36)
		hand += Vector3(0.0, 0.03 * sin(_time * 2.0 + i), 0.0)
		var raised := shoulders[i] + Vector3(0.1, 0.12, side * 0.5)
		hand = hand.lerp(raised, air * 0.8)
		if boosting:
			hand = shoulders[i] + (Vector3(0.18, -0.15, -0.45) if i == 0 else Vector3(-0.05, -0.3, 0.42))
		if i == grab_hand:
			hand = grab_target + Vector3(0, 0.04, 0)
		var elbow := _ik(shoulders[i], hand, UPPER_ARM, FOREARM, Vector3(-0.3, -1.0, side * 0.4))
		_place(_upper_arms[i], shoulders[i], elbow)
		_place(_forearms[i], elbow, hand)
		# Past the sleeve's end cap, so the two don't z-fight.
		_hands[i].position = hand + (hand - elbow).normalized() * 0.05


## Knee/elbow position for a two-bone limb from [param root] reaching for
## [param target], bending toward [param pole].
func _ik(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to := target - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dir := to.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	return root + dir * a + bend * h


## Stretches a capsule (built along Y) from [param a] to [param b]. Its
## local X ends up as [param side] × the limb direction.
func _place(mi: MeshInstance3D, a: Vector3, b: Vector3, side := Vector3(1, 0, 0)) -> void:
	var y := (b - a).normalized()
	var x := side.cross(y)
	if x.length_squared() < 1e-4:
		x = Vector3(0, 0, 1).cross(y)
	x = x.normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)


func _limb(length: float, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = length + radius * 2.0
	cap.radial_segments = 10
	cap.rings = 3
	mi.mesh = cap
	mi.material_override = mat
	mi.layers = LAYER_SKATER
	add_child(mi)
	return mi


func _sphere(radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 12
	sph.rings = 6
	mi.mesh = sph
	mi.material_override = mat
	mi.layers = LAYER_SKATER
	add_child(mi)
	return mi


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	_add(mi)
	return mi


func _add(mi: MeshInstance3D) -> void:
	mi.layers = LAYER_SKATER
	_board.add_child(mi)


## Character material: a rim light helps the rider pop against concrete.
func _mat(color: Color, roughness: float, metallic := 0.0, rim := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if rim:
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
	return m
