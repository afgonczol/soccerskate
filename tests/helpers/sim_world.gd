class_name SimWorld
extends Node3D
## Test harness: the greybox arena plus skaters, stepped tick by tick without
## netfox's clock, so simulation tests are exact and fast.

const DT := 1.0 / 60.0
const SKATER_SCENE := preload("res://src/skater/skater.tscn")

var arena: ArenaBuilder
var skaters: Array[Skater] = []


func _init() -> void:
	arena = ArenaBuilder.new()
	add_child(arena)


## Default spawn: near the +Z end facing -Z, so there's ~70 m of flat floor
## ahead.
const SPAWN := Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 30))

## Adds a skater at [param xform] with fresh default tuning (so tests never
## see edits made through the tuning panel).
func add_skater(xform: Transform3D = SPAWN) -> Skater:
	var s: Skater = SKATER_SCENE.instantiate()
	s.tuning = SkaterTuning.new()
	add_child(s)
	s.input.source = PlayerInput.Source.EXTERNAL
	s.reset_to(xform)
	skaters.append(s)
	return s


## Runs [param ticks] ticks for every skater with their current inputs.
func step(ticks: int = 1) -> void:
	for i in ticks:
		for s in skaters:
			s.simulate(DT)


## Steps until [param condition] returns true or [param max_ticks] pass.
## Returns the number of ticks run, or -1 on timeout.
func step_until(condition: Callable, max_ticks: int) -> int:
	for i in max_ticks:
		step()
		if condition.call():
			return i + 1
	return -1


## Lets [param s] settle onto the floor.
func settle(s: Skater) -> void:
	step_until(func() -> bool: return s.grounded, 120)


## Snapshot of a skater's simulation state, the same properties netfox
## records for rollback.
static func snapshot(s: Skater) -> Dictionary:
	var snap := {}
	for path in Skater.STATE_PROPERTIES:
		var prop := path.trim_prefix(":")
		snap[prop] = s.get(prop)
	return snap


static func restore(s: Skater, snap: Dictionary) -> void:
	for prop: String in snap:
		s.set(prop, snap[prop])
