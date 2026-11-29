@tool
class_name GrindRail
extends Node3D
## A grind line (docs/DESIGN.md §5, §8): a polyline a skater can lock onto
## with the grind button. Used for free-standing rails, ledge edges and the
## bowl coping. Positions along it are arc length in meters from the first
## point, which is what the simulation stores while grinding.
##
## Rails have no collider: the ball and skaters pass through them unless a
## skater locks on (thin features are skater-only, §8). Every rail joins the
## [constant GROUP] group; a skater refers to the rail it's on by its index
## in that group, which is the same on every peer because it follows scene
## tree order.

const GROUP := &"grind_rails"

## The line, in this node's space. The board's contact point rides on it.
@export var points: PackedVector3Array = PackedVector3Array([Vector3(0, 0.6, 4), Vector3(0, 0.6, -4)]):
	set(v):
		points = v
		_dirty = true
		_queue_build()
## Joins the last point back to the first (the coping).
@export var closed: bool = false:
	set(v):
		closed = v
		_dirty = true
		_queue_build()
@export_group("Visual")
## Draw a round steel bar along the line, with its top on the line.
@export var show_bar: bool = true:
	set(v):
		show_bar = v
		_queue_build()
@export_range(0.01, 0.2, 0.005) var bar_radius: float = 0.035:
	set(v):
		bar_radius = v
		_queue_build()
## Posts down to y = 0 every this many meters (0 = none).
@export_range(0.0, 20.0, 0.1) var post_spacing: float = 0.0:
	set(v):
		post_spacing = v
		_queue_build()

## Optional unit vectors per point (this node's space) pointing to the side
## a skater should come off toward, like back over the bowl from the coping.
var exit_sides: PackedVector3Array = PackedVector3Array()

var _dirty := true
var _cum := PackedFloat32Array()
var _world := PackedVector3Array()
var _world_sides := PackedVector3Array()
var _cached_xform := Transform3D()
var _build_queued := false


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_build_visual()


## Every rail in [param node]'s scene tree, in the order skaters index them.
static func all(node: Node) -> Array[Node]:
	return node.get_tree().get_nodes_in_group(GROUP)


func length() -> float:
	_update()
	return _cum[_cum.size() - 1] if _cum.size() > 0 else 0.0


## Wraps (closed) or clamps (open) an arc-length position onto the rail.
func wrap_offset(u: float) -> float:
	var total := length()
	if total <= 0.0:
		return 0.0
	return fposmod(u, total) if closed else clampf(u, 0.0, total)


## True if [param u] is off either end of an open rail.
func is_past_end(u: float) -> bool:
	return not closed and (u < 0.0 or u > length())


## World position at arc length [param u].
func point_at(u: float) -> Vector3:
	var seg := _segment(u)
	if seg.x < 0:
		return _world[0] if _world.size() > 0 else global_position
	var i := int(seg.x)
	return _world[i].lerp(_world[_next(i)], seg.y)


## World unit direction of travel along increasing arc length at [param u].
func tangent_at(u: float) -> Vector3:
	var seg := _segment(u)
	if seg.x < 0:
		return Vector3.FORWARD
	var i := int(seg.x)
	return (_world[_next(i)] - _world[i]).normalized()


## World unit vector toward the side to come off on, or ZERO.
func exit_side_at(u: float) -> Vector3:
	if _world_sides.is_empty():
		return Vector3.ZERO
	var seg := _segment(u)
	if seg.x < 0:
		return Vector3.ZERO
	var i := int(seg.x)
	return _world_sides[i].lerp(_world_sides[_next(i)], seg.y).normalized()


## Arc length of the point on the rail closest to [param p] (world).
func closest_offset(p: Vector3) -> float:
	_update()
	var best := 0.0
	var best_d := INF
	for i in _segment_count():
		var a := _world[i]
		var b := _world[_next(i)]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0) if len_sq > 1e-12 else 0.0
		var d := p.distance_squared_to(a + ab * t)
		if d < best_d:
			best_d = d
			best = _cum[i] + (_cum[i + 1] - _cum[i]) * t
	return best


# --- Internals ----------------------------------------------------------

func _segment_count() -> int:
	return maxi(points.size() if closed else points.size() - 1, 0)


func _next(i: int) -> int:
	return (i + 1) % points.size()


## (segment index, fraction along it) for arc length [param u], or x = -1
## for a rail with no segments.
func _segment(u: float) -> Vector2:
	_update()
	var n := _segment_count()
	if n == 0:
		return Vector2(-1, 0)
	u = wrap_offset(u)
	# Binary search over cumulative lengths.
	var lo := 0
	var hi := n - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _cum[mid] <= u:
			lo = mid
		else:
			hi = mid - 1
	var seg_len := _cum[lo + 1] - _cum[lo]
	return Vector2(lo, (u - _cum[lo]) / seg_len if seg_len > 1e-9 else 0.0)


func _update() -> void:
	var xform := global_transform if is_inside_tree() else transform
	if not _dirty and xform == _cached_xform:
		return
	_dirty = false
	_cached_xform = xform
	_world = PackedVector3Array()
	for p in points:
		_world.append(xform * p)
	_world_sides = PackedVector3Array()
	if exit_sides.size() == points.size():
		for v in exit_sides:
			_world_sides.append((xform.basis * v).normalized())
	_cum = PackedFloat32Array([0.0])
	for i in _segment_count():
		_cum.append(_cum[i] + _world[i].distance_to(_world[_next(i)]))


func _queue_build() -> void:
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	_build_visual.call_deferred()


func _build_visual() -> void:
	_build_queued = false
	for child in get_children():
		if child.has_meta(ArenaBuilder.GENERATED_META):
			remove_child(child)
			child.free()
	if not show_bar and post_spacing <= 0.0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if show_bar:
		for i in _segment_count():
			var a := points[i] - Vector3.UP * bar_radius
			var b := points[_next(i)] - Vector3.UP * bar_radius
			var d := b - a
			if d.length() < 1e-4:
				continue
			# Geo.add_cylinder stands on its basis' +Y.
			var y := d.normalized()
			var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
			Geo.add_cylinder(st, a, bar_radius, d.length(), 10, -1.0, false, Basis(x, y, x.cross(y)))
	if post_spacing > 0.0:
		var carry := 0.0
		for i in _segment_count():
			var a := points[i]
			var b := points[_next(i)]
			var seg := a.distance_to(b)
			var d := carry
			while d <= seg:
				var p := a.lerp(b, d / seg if seg > 0.0 else 0.0)
				if p.y > bar_radius:
					Geo.add_cylinder(st, Vector3(p.x, 0.0, p.z), bar_radius * 0.9, p.y - bar_radius, 8)
				d += post_spacing
			carry = d - seg
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.74, 0.78)
	mat.metallic = 0.9
	mat.roughness = 0.3
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.set_meta(ArenaBuilder.GENERATED_META, true)
	add_child(mi)
