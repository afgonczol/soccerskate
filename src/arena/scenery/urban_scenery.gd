@tool
class_name UrbanScenery
extends Node3D
## Scenery layer of the Urban Lot (docs/DESIGN.md §8, §11). Purely visual: no
## colliders, nothing the simulation reads.
##
## The bowl is sunk into a city block, so street level is at the coping.
## Around the deck: a paved plaza with team-colored bleachers full of fans,
## big screens behind each goal and floodlight towers at the corners; then a
## ring road, a row of brick walk-ups (fire escapes, water towers,
## billboards) and taller glass and panel towers behind them.
##
## Everything is generated from [member city_seed] when the node enters the tree
## (in the editor too). Nothing generated is saved into the scene file.

const GENERATED_META := ArenaBuilder.GENERATED_META
const CONCRETE := ArenaBuilder.CONCRETE
const FACADE := preload("res://src/arena/materials/facade.gdshader")
const STREET := preload("res://src/arena/materials/street.gdshader")
const CROWD := preload("res://src/arena/materials/crowd.gdshader")
const LED := preload("res://src/arena/materials/led_screen.gdshader")

enum Style { BRICK, STUCCO, GLASS, PANEL }
## Bay width and floor height per style. Must match facade.gdshader.
const BAY: Array[float] = [2.8, 3.2, 1.6, 3.0]
const FLOOR: Array[float] = [3.4, 3.4, 3.8, 3.6]
const GROUND := 4.4
const PARAPET := 1.2

const BRICK_COLORS: Array[Color] = [
	Color(0.46, 0.2, 0.14), Color(0.53, 0.27, 0.18), Color(0.38, 0.17, 0.13),
	Color(0.58, 0.4, 0.29), Color(0.32, 0.22, 0.2),
]
const STUCCO_COLORS: Array[Color] = [
	Color(0.8, 0.73, 0.6), Color(0.84, 0.74, 0.48), Color(0.7, 0.7, 0.68),
	Color(0.5, 0.68, 0.66), Color(0.82, 0.56, 0.46), Color(0.62, 0.66, 0.78),
]
const GLASS_COLORS: Array[Color] = [
	Color(0.2, 0.36, 0.52), Color(0.16, 0.4, 0.42), Color(0.14, 0.16, 0.2), Color(0.4, 0.32, 0.22),
]
const PANEL_COLORS: Array[Color] = [
	Color(0.84, 0.84, 0.82), Color(0.58, 0.59, 0.61), Color(0.3, 0.31, 0.33), Color(0.74, 0.7, 0.62),
]
const BILLBOARDS: Array = [
	["GOAL KICKFLIP", Color(0.95, 0.2, 0.45)],
	["KICKFLIP COLA", Color(0.9, 0.12, 0.12)],
	["BOOST JUICE", Color(0.16, 0.5, 0.95)],
	["LOT 22 SKATE CO.", Color(0.12, 0.12, 0.14)],
	["SEND IT", Color(0.98, 0.72, 0.1)],
	["GRIP & RIP", Color(0.35, 0.8, 0.3)],
]

## The level's gameplay layout; the scenery lines up with its deck.
@export var arena: ArenaBuilder
@export var city_seed: int = 22:
	set(v):
		city_seed = v
		_queue_build()
@export_range(4.0, 40.0, 0.5) var plaza_width: float = 12.0:
	set(v):
		plaza_width = v
		_queue_build()
@export_range(4.0, 40.0, 0.5) var street_width: float = 14.0:
	set(v):
		street_width = v
		_queue_build()
@export_range(2.0, 20.0, 0.5) var sidewalk_width: float = 5.0:
	set(v):
		sidewalk_width = v
		_queue_build()
@export_range(0, 4000) var crowd_size: int = 1800:
	set(v):
		crowd_size = v
		_queue_build()

var _rng := RandomNumberGenerator.new()
var _build_queued := false
var _base_y := 0.0
var _deck := Vector2.ZERO
var _billboards_left: Array = []

# Mesh accumulators, one per material, for the build in progress.
var _facades: SurfaceTool
var _roofs: SurfaceTool
var _iron: SurfaceTool
var _props: SurfaceTool
var _wood: SurfaceTool
var _foliage: SurfaceTool
var _stands: SurfaceTool
var _seats: SurfaceTool
var _lamps: SurfaceTool


func _ready() -> void:
	build()


func build() -> void:
	_build_queued = false
	for child in get_children():
		if child.has_meta(GENERATED_META):
			remove_child(child)
			child.free()
	if arena == null:
		return
	_rng.seed = city_seed
	_base_y = arena.wall_height
	_deck = arena.deck_half_extents()
	_billboards_left = BILLBOARDS.duplicate()
	_facades = _begin()
	_roofs = _begin()
	_iron = _begin()
	_props = _begin()
	_wood = _begin()
	_foliage = _begin()
	_stands = _begin()
	_seats = _begin()
	_lamps = _begin()

	_build_ground()
	_build_bleachers()
	_build_screens()
	_build_floodlights()
	_build_city()
	_build_trees()

	_commit(_facades, _shader_mat(FACADE), "Facades")
	var roof_mat := _shader_mat(CONCRETE)
	roof_mat.set_shader_parameter(&"base_color", Color(0.34, 0.33, 0.32))
	roof_mat.set_shader_parameter(&"joint_spacing", Vector2.ZERO)
	_commit(_roofs, roof_mat, "Roofs")
	_commit(_iron, _std_mat(Color(0.12, 0.12, 0.13), 0.6, 0.55), "Iron")
	_commit(_props, _std_mat(Color(0.62, 0.63, 0.65), 0.5, 0.45), "Props")
	_commit(_wood, _std_mat(Color(0.42, 0.3, 0.2), 0.0, 0.9), "Wood")
	var leaf := _std_mat(Color.WHITE, 0.0, 0.9)
	leaf.vertex_color_use_as_albedo = true
	_commit(_foliage, leaf, "Trees")
	var stand_mat := _shader_mat(CONCRETE)
	stand_mat.set_shader_parameter(&"base_color", Color(0.55, 0.54, 0.52))
	stand_mat.set_shader_parameter(&"joint_spacing", Vector2(6.0, 0.0))
	_commit(_stands, stand_mat, "Stands")
	var seat_mat := _std_mat(Color.WHITE, 0.0, 0.4)
	seat_mat.vertex_color_use_as_albedo = true
	_commit(_seats, seat_mat, "Seats")
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color(1.6, 1.55, 1.4)
	_commit(_lamps, lamp_mat, "Lamps")


func _queue_build() -> void:
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	build.call_deferred()


# --- Street level -----------------------------------------------------------

func _build_ground() -> void:
	var st := _begin()
	var r := 900.0
	var y := _base_y
	var hx := _deck.x
	var hz := _deck.y
	var quads := [
		[Vector3(-r, y, hz), Vector3(r, y, hz), Vector3(r, y, r), Vector3(-r, y, r)],
		[Vector3(-r, y, -r), Vector3(r, y, -r), Vector3(r, y, -hz), Vector3(-r, y, -hz)],
		[Vector3(hx, y, -hz), Vector3(r, y, -hz), Vector3(r, y, hz), Vector3(hx, y, hz)],
		[Vector3(-r, y, -hz), Vector3(-hx, y, -hz), Vector3(-hx, y, hz), Vector3(-r, y, hz)],
	]
	for q: Array in quads:
		Geo.add_quad(st, q[0], q[1], q[2], q[3], Vector3.UP)
	var mat := _shader_mat(STREET)
	mat.set_shader_parameter(&"deck_half", _deck)
	mat.set_shader_parameter(&"plaza_width", plaza_width)
	mat.set_shader_parameter(&"street_width", street_width)
	_commit(st, mat, "Ground")


## Stepped concrete stands along both sidelines, team-colored seats (team A
## toward -Z, team B toward +Z) and a crowd.
func _build_bleachers() -> void:
	var rows := 12
	var depth := 0.85
	var rise := 0.45
	var half_len := minf(_deck.y - 8.0, 44.0)
	var x0 := _deck.x + 0.8
	var section := 12.0
	var aisle := 1.2
	var seats: Array[Transform3D] = []
	var seat_teams: Array[int] = []
	for side: float in [-1.0, 1.0]:
		for i in rows:
			var top := (i + 1) * rise
			var cx := side * (x0 + (i + 0.5) * depth)
			Geo.add_box(_stands, Transform3D(Basis.IDENTITY, Vector3(cx, _base_y + top * 0.5, 0)),
					Vector3(depth, top, half_len * 2.0), true)
			# Seat benches, in sections with aisles between.
			var z := -half_len + aisle
			while z < half_len - aisle:
				var z1 := minf(z + section, half_len - aisle)
				var mid := (z + z1) * 0.5
				var team := 0 if mid < 0.0 else 1
				var seat_x := side * (x0 + i * depth + 0.3)
				var c := Palette.team_color(team)
				_seats.set_color(c if i % 4 != 3 else c.lightened(0.35))
				Geo.add_box(_seats, Transform3D(Basis.IDENTITY, Vector3(seat_x, _base_y + top + 0.07, mid)),
						Vector3(0.42, 0.14, z1 - z))
				var s := z + 0.35
				while s < z1 - 0.3:
					var face := Basis(Vector3.UP, PI * 0.5 * side)
					seats.append(Transform3D(face, Vector3(side * (x0 + i * depth + 0.42), _base_y + top + 0.1, s)))
					seat_teams.append(team)
					s += 0.62
				z = z1 + aisle
		# Back wall with a team-split banner strip.
		var back_x := side * (x0 + rows * depth + 0.15)
		Geo.add_box(_stands, Transform3D(Basis.IDENTITY, Vector3(back_x, _base_y + rows * rise * 0.5 + 0.6, 0)),
				Vector3(0.3, rows * rise + 1.2, half_len * 2.0 + 0.6))
		for team in 2:
			_seats.set_color(Palette.team_color(team).darkened(0.15))
			var zc := half_len * 0.5 * (-1.0 if team == 0 else 1.0)
			Geo.add_box(_seats, Transform3D(Basis.IDENTITY,
					Vector3(back_x - side * 0.17, _base_y + rows * rise + 0.55, zc)),
					Vector3(0.05, 0.9, half_len - 0.4))
		# Side walls at both ends of the stand.
		for e: float in [-1.0, 1.0]:
			Geo.add_box(_stands, Transform3D(Basis.IDENTITY,
					Vector3(side * (x0 + rows * depth * 0.5), _base_y + rows * rise * 0.5 + 0.3, e * (half_len + 0.15))),
					Vector3(rows * depth, rows * rise + 0.6, 0.3), true)
	_build_crowd(seats, seat_teams)


func _build_crowd(seats: Array[Transform3D], teams: Array[int]) -> void:
	if crowd_size <= 0 or seats.is_empty():
		return
	var person := _person_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = person
	# Fill seats in a random order up to the crowd size.
	var order := range(seats.size())
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	var count := mini(crowd_size, seats.size())
	mm.instance_count = count
	var neutrals: Array[Color] = [Color(0.92, 0.92, 0.9), Color(0.15, 0.15, 0.17), Color(0.5, 0.52, 0.56),
			Color(0.85, 0.75, 0.2), Color(0.6, 0.15, 0.5)]
	for k in count:
		var idx: int = order[k]
		var xf := seats[idx]
		var sc := _rng.randf_range(0.88, 1.08)
		xf.basis = xf.basis.scaled(Vector3(sc, sc, sc))
		mm.set_instance_transform(k, xf)
		var shirt := Palette.team_color(teams[idx]) if _rng.randf() < 0.72 else neutrals[_rng.randi() % neutrals.size()]
		mm.set_instance_color(k, shirt * _rng.randf_range(0.8, 1.1))
		var excitement := _rng.randf() * _rng.randf()
		mm.set_instance_custom_data(k, Color(_rng.randf(), _rng.randf(), excitement, _rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Crowd"
	mmi.multimesh = mm
	mmi.material_override = _shader_mat(CROWD)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_generated(mmi)


## A seated fan: a blocky torso and head (cheap enough to draw thousands).
## Seat level is y = 0.
func _person_mesh() -> Mesh:
	var st := _begin()
	Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.42, 0)), Vector3(0.36, 0.78, 0.26), true)
	Geo.add_box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.99, 0)), Vector3(0.22, 0.25, 0.22), true)
	return st.commit()


## Big screens on trusses behind each goal, in that end's team color.
func _build_screens() -> void:
	for team in 2:
		var end := -1.0 if team == 0 else 1.0
		var z := end * (_deck.y + 5.0)
		var w := 22.0
		var h := 9.0
		var bottom := _base_y + 7.0
		for px: float in [-w * 0.5 + 1.5, w * 0.5 - 1.5]:
			Geo.add_box(_iron, Transform3D(Basis.IDENTITY, Vector3(px, (_base_y + bottom + h) * 0.5, z + end * 0.6)),
					Vector3(0.8, bottom + h - _base_y, 0.8), true)
		Geo.add_box(_iron, Transform3D(Basis.IDENTITY, Vector3(0, bottom + h * 0.5, z + end * 0.25)),
				Vector3(w + 0.8, h + 0.8, 0.5))
		var face := Basis.IDENTITY if team == 0 else Basis(Vector3.UP, PI)
		var quad := QuadMesh.new()
		quad.size = Vector2(w, h)
		var screen := MeshInstance3D.new()
		screen.mesh = quad
		var mat := _shader_mat(LED)
		mat.set_shader_parameter(&"color_a", Palette.team_color(team).darkened(0.35))
		mat.set_shader_parameter(&"color_b", Palette.team_color(team))
		screen.material_override = mat
		screen.transform = Transform3D(face, Vector3(0, bottom + h * 0.5, z - end * 0.02))
		screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_generated(screen)
		var label := _label("GOAL KICKFLIP", 3.2)
		label.transform = Transform3D(face, Vector3(0, bottom + h * 0.58, z - end * 0.08))
		_add_generated(label)
		var sub := _label("URBAN LOT", 1.2)
		sub.modulate = Color(1, 1, 1, 0.85)
		sub.transform = Transform3D(face, Vector3(0, bottom + h * 0.25, z - end * 0.08))
		_add_generated(sub)


func _build_floodlights() -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var base := Vector3(sx * (_deck.x + 6.0), _base_y, sz * (_deck.y + 6.0))
			var height := 34.0
			Geo.add_cylinder(_props, base, 0.55, height, 10, 0.3)
			var top := base + Vector3.UP * height
			var to_center := (Vector3(0, _base_y, 0) - top)
			to_center.y = 0.0
			var b := Basis.looking_at(to_center.normalized(), Vector3.UP)
			b = b * Basis(Vector3.RIGHT, deg_to_rad(-28.0))
			Geo.add_box(_props, Transform3D(b, top + Vector3.UP * 1.6), Vector3(6.4, 3.8, 0.5))
			# Lamp grid on the side facing the field (-Z of the head's basis).
			for ix in 4:
				for iy in 3:
					var local := Vector3(-2.4 + ix * 1.6, -1.2 + iy * 1.2, -0.3)
					Geo.add_box(_lamps, Transform3D(b, top + Vector3.UP * 1.6 + b * local), Vector3(1.2, 0.9, 0.1))


# --- City -----------------------------------------------------------------

func _build_city() -> void:
	var d0 := plaza_width + street_width + sidewalk_width
	# Row 1: walk-ups facing the park, right across the street.
	_build_row(d0, 14.0, 24.0, 0.0, 3.0, [Style.BRICK, Style.BRICK, Style.BRICK, Style.STUCCO, Style.STUCCO,
			Style.PANEL], Vector2i(3, 6), true)
	# Row 2: a few towers behind them.
	_build_row(d0 + 48.0, 18.0, 28.0, 14.0, 40.0, [Style.GLASS, Style.GLASS, Style.PANEL, Style.STUCCO],
			Vector2i(9, 22), false)
	# Row 3: distant skyline, hazy.
	_build_row(d0 + 130.0, 24.0, 36.0, 30.0, 70.0, [Style.GLASS, Style.PANEL, Style.GLASS],
			Vector2i(16, 40), false)


## One ring of buildings whose fronts sit [param offset] meters out from the
## deck rectangle. Floors per building come from [param floors].
func _build_row(offset: float, depth_min: float, depth_max: float, gap_min: float, gap_max: float,
		styles: Array, floors: Vector2i, front_row: bool) -> void:
	var hx := _deck.x + offset
	var hz := _deck.y + offset
	# The two long sides run past the corners so they close them off.
	var sides := [
		[Vector3(1, 0, 0), Vector3(0, 0, 1), hx, hz + depth_max],
		[Vector3(-1, 0, 0), Vector3(0, 0, -1), hx, hz + depth_max],
		[Vector3(0, 0, 1), Vector3(-1, 0, 0), hz, hx],
		[Vector3(0, 0, -1), Vector3(1, 0, 0), hz, hx],
	]
	for sd: Array in sides:
		var n: Vector3 = sd[0]
		var t: Vector3 = sd[1]
		var dist: float = sd[2]
		var half: float = sd[3]
		var pos := -half + _rng.randf_range(0.0, gap_max * 0.5)
		while pos < half - 6.0:
			var style: int = styles[_rng.randi() % styles.size()]
			var bay := BAY[style]
			var bays := _rng.randi_range(4, 9) if style != Style.GLASS else _rng.randi_range(9, 18)
			var width := bays * bay
			if pos + width > half:
				bays = int((half - pos) / bay)
				if bays < 3:
					break
				width = bays * bay
			var fl := _rng.randi_range(floors.x, floors.y)
			if front_row and _rng.randf() < 0.1:
				fl += _rng.randi_range(3, 8)
			var height := GROUND + fl * FLOOR[style] + PARAPET
			var depth := _rng.randf_range(depth_min, depth_max)
			var origin := n * dist + t * pos + Vector3.UP * _base_y
			_building(origin, t, n, width, depth, height, style, front_row)
			pos += width + _rng.randf_range(gap_min, gap_max)


## A building whose arena-facing front starts at [param origin] and runs
## [param width] along [param t]; it extends [param depth] along [param n].
func _building(origin: Vector3, t: Vector3, n: Vector3, width: float, depth: float, height: float,
		style: int, front_row: bool) -> void:
	var color: Color
	match style:
		Style.BRICK: color = BRICK_COLORS[_rng.randi() % BRICK_COLORS.size()]
		Style.STUCCO: color = STUCCO_COLORS[_rng.randi() % STUCCO_COLORS.size()]
		Style.GLASS: color = GLASS_COLORS[_rng.randi() % GLASS_COLORS.size()]
		_: color = PANEL_COLORS[_rng.randi() % PANEL_COLORS.size()]
	# Depth in whole bays too, so side windows line up with the corners.
	var bay := BAY[style]
	depth = maxf(roundf(depth / bay), 2.0) * bay
	color.a = style / 3.0
	_facades.set_color(color)
	_facades.set_uv2(Vector2(_rng.randf(), height))

	var up := Vector3.UP
	var c0 := origin
	var c1 := origin + t * width
	var c2 := c1 + n * depth
	var c3 := origin + n * depth
	var corners: Array[Vector3] = [c0, c1, c2, c3]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var outward := ((a + b) * 0.5 - (c0 + c2) * 0.5)
		outward.y = 0.0
		Geo.add_quad(_facades, a, b, b + up * height, a + up * height, outward.normalized())
	# Parapet: inner faces, then the roof inside it.
	var inset := 0.35
	var roof_y := height - PARAPET + 0.25
	var i0 := c0 + t * inset + n * inset
	var i1 := c1 - t * inset + n * inset
	var i2 := c2 - t * inset - n * inset
	var i3 := c3 + t * inset - n * inset
	var inner: Array[Vector3] = [i0, i1, i2, i3]
	for i in 4:
		var a := inner[i]
		var b := inner[(i + 1) % 4]
		var inward := ((c0 + c2) * 0.5 - (a + b) * 0.5)
		inward.y = 0.0
		Geo.add_quad(_facades, a + up * roof_y, b + up * roof_y, b + up * height, a + up * height,
				inward.normalized(), Vector2(0, roof_y))
	Geo.add_quad(_roofs, i0 + up * roof_y, i1 + up * roof_y, i2 + up * roof_y, i3 + up * roof_y, up)
	# Top of the parapet wall.
	for i in 4:
		var a := corners[i] + up * height
		var b := corners[(i + 1) % 4] + up * height
		var ia := inner[i] + up * height
		var ib := inner[(i + 1) % 4] + up * height
		Geo.add_quad(_roofs, a, b, ib, ia, up)

	var roof_center := (i0 + i2) * 0.5 + up * roof_y
	_roof_props(roof_center, t, n, width - 1.0, depth - 1.0, style)
	if front_row and style == Style.BRICK and height > GROUND + 3.0 * FLOOR[style] and _rng.randf() < 0.75:
		_fire_escape(origin, t, n, width, height, style)
	if front_row and height < 32.0 and not _billboards_left.is_empty() and _rng.randf() < 0.35:
		_billboard(origin + t * width * 0.5 + up * roof_y, t, n, minf(width - 2.0, 14.0))


func _roof_props(center: Vector3, t: Vector3, n: Vector3, w: float, d: float, style: int) -> void:
	var basis := Basis(t, Vector3.UP, -n)
	for i in _rng.randi_range(1, 4):
		var p := center + t * _rng.randf_range(-w, w) * 0.35 + n * _rng.randf_range(-d, d) * 0.35
		Geo.add_box(_props, Transform3D(basis, p + Vector3.UP * 0.55), Vector3(1.8, 1.1, 1.3), true)
	if _rng.randf() < 0.5:
		var p := center + t * _rng.randf_range(-w, w) * 0.3
		Geo.add_box(_roofs, Transform3D(basis, p + Vector3.UP * 1.4), Vector3(3.0, 2.8, 3.4), true)
	if (style == Style.BRICK or style == Style.STUCCO) and _rng.randf() < 0.45:
		_water_tower(center + t * _rng.randf_range(-w, w) * 0.3 + n * d * 0.2)
	if style == Style.GLASS and _rng.randf() < 0.5:
		Geo.add_cylinder(_iron, center, 0.12, _rng.randf_range(6.0, 16.0), 6, 0.05)


func _water_tower(base: Vector3) -> void:
	var leg_h := 3.2
	var r := 1.7
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var p := base + Vector3(cos(a), 0, sin(a)) * r * 0.75
		Geo.add_box(_iron, Transform3D(Basis.IDENTITY, p + Vector3.UP * leg_h * 0.5), Vector3(0.18, leg_h, 0.18), true)
	Geo.add_box(_iron, Transform3D(Basis.IDENTITY, base + Vector3.UP * (leg_h + 0.06)), Vector3(r * 2.1, 0.12, r * 2.1))
	Geo.add_cylinder(_wood, base + Vector3.UP * (leg_h + 0.12), r, 3.4, 12, -1.0, false)
	Geo.add_cylinder(_iron, base + Vector3.UP * (leg_h + 3.5), r + 0.12, 1.3, 12, 0.08)


## Iron fire escape on a brick front: a landing at each floor, railings,
## and stairs zig-zagging between landings.
func _fire_escape(origin: Vector3, t: Vector3, n: Vector3, width: float, height: float, style: int) -> void:
	var bay := BAY[style]
	var bays := int(roundf(width / bay))
	var col := _rng.randi_range(1, maxi(bays - 3, 1))
	var x0 := col * bay
	var w := bay * 2.0
	var out := -n
	var basis := Basis(t, Vector3.UP, out)
	var top_floor := int((height - GROUND - PARAPET) / FLOOR[style])
	for f in range(0, top_floor):
		var y := origin.y + GROUND + f * FLOOR[style] - 0.05
		var c := origin + t * (x0 + w * 0.5) + out * 0.65 + Vector3.UP * y
		Geo.add_box(_iron, Transform3D(basis, c), Vector3(w, 0.06, 1.3))
		Geo.add_box(_iron, Transform3D(basis, c + out * 0.62 + Vector3.UP * 0.95), Vector3(w, 0.05, 0.05))
		Geo.add_box(_iron, Transform3D(basis, c + out * 0.62 + Vector3.UP * 0.5), Vector3(w, 0.03, 0.03))
		for e: float in [-0.5, 0.0, 0.5]:
			Geo.add_box(_iron, Transform3D(basis, c + t * (w * e) + out * 0.62 + Vector3.UP * 0.48),
					Vector3(0.04, 0.96, 0.04))
		if f < top_floor - 1:
			# Stair up to the next landing, alternating direction.
			var dir := 1.0 if f % 2 == 0 else -1.0
			var run := w * 0.75
			var rise := FLOOR[style]
			var slope := atan2(rise, run)
			var sb := Basis(t, Vector3.UP, out) * Basis(Vector3(0, 0, 1), slope * dir)
			var mid := c + Vector3.UP * rise * 0.5 + out * 0.25
			Geo.add_box(_iron, Transform3D(sb.orthonormalized(), mid), Vector3(sqrt(run * run + rise * rise), 0.07, 0.6))


func _billboard(base: Vector3, t: Vector3, n: Vector3, width: float) -> void:
	var pick: Array = _billboards_left.pop_at(_rng.randi() % _billboards_left.size())
	var h := width * 0.38
	var lift := 2.2
	for e: float in [-0.35, 0.35]:
		Geo.add_box(_iron, Transform3D(Basis.IDENTITY, base + t * (width * e) + Vector3.UP * (lift + h) * 0.5),
				Vector3(0.25, lift + h, 0.25), true)
	var face := Basis(t, Vector3.UP, -n)
	var center := base + Vector3.UP * (lift + h * 0.5) - n * 0.3
	Geo.add_box(_iron, Transform3D(face, center + n * 0.15), Vector3(width + 0.4, h + 0.4, 0.2))
	var panel := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(width, h)
	panel.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_color = pick[1]
	mat.roughness = 0.6
	panel.material_override = mat
	panel.transform = Transform3D(face, center)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_generated(panel)
	var text: String = pick[0]
	var label := _label(text, minf(h * 0.42, width * 0.92 / (text.length() * 0.62)))
	label.shaded = true
	label.transform = Transform3D(face, center - n * 0.03)
	_add_generated(label)


func _build_trees() -> void:
	var d := plaza_width + street_width + 2.2
	var hx := _deck.x + d
	var hz := _deck.y + d
	var perimeter: Array = [
		[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)],
		[Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], [Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz)],
	]
	for edge: Array in perimeter:
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var length := a.distance_to(b)
		var s := 6.0
		while s < length - 4.0:
			var p := a.lerp(b, s / length) + Vector3.UP * _base_y
			_tree(p + Vector3(_rng.randf_range(-0.4, 0.4), 0, _rng.randf_range(-0.4, 0.4)))
			s += _rng.randf_range(9.0, 14.0)


func _tree(base: Vector3) -> void:
	var trunk_h := _rng.randf_range(2.6, 3.6)
	Geo.add_cylinder(_wood, base, 0.16, trunk_h, 6, 0.1)
	var green := Color(0.24, 0.42, 0.16).lerp(Color(0.38, 0.52, 0.18), _rng.randf())
	_foliage.set_color(green)
	var size := _rng.randf_range(1.6, 2.4)
	for i in 3:
		var off := Vector3(_rng.randf_range(-0.8, 0.8), trunk_h + size * 0.6 + _rng.randf_range(-0.3, 0.7),
				_rng.randf_range(-0.8, 0.8))
		_blob(_foliage, base + off, size * _rng.randf_range(0.7, 1.0))


## Lumpy low-poly sphere.
func _blob(st: SurfaceTool, center: Vector3, radius: float) -> void:
	var seg := 8
	var rings := 5
	var pts: Array[Vector3] = []
	for r in rings + 1:
		var phi := PI * r / rings
		for s in seg:
			var th := TAU * s / seg
			var dir := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			pts.append(dir * radius * (0.85 + 0.3 * _rng.randf()) * Vector3(1, 0.85, 1))
	for r in rings:
		for s in seg:
			var a := pts[r * seg + s]
			var b := pts[r * seg + (s + 1) % seg]
			var c := pts[(r + 1) * seg + (s + 1) % seg]
			var d := pts[(r + 1) * seg + s]
			Geo.add_tri_visual(st, center + a, center + b, center + c, a.normalized(), b.normalized(),
					c.normalized(), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			Geo.add_tri_visual(st, center + a, center + c, center + d, a.normalized(), c.normalized(),
					d.normalized(), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


# --- Helpers ----------------------------------------------------------------

func _label(text: String, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 128
	label.pixel_size = height / 128.0
	label.outline_size = 0
	label.modulate = Color(1, 1, 1)
	label.double_sided = false
	label.shaded = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return label


func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _commit(st: SurfaceTool, mat: Material, node_name: String) -> void:
	st.set_material(mat)
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_generated(mi)


func _add_generated(node: Node3D) -> void:
	node.set_meta(GENERATED_META, true)
	add_child(node)


func _shader_mat(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _std_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat
