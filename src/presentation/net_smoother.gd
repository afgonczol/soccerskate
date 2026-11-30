class_name NetSmoother
extends Node
## Hides rollback corrections on a networked body (docs/DESIGN.md §13).
## When a re-simulation moves where [member body] is right now (a remote
## player's input arrived and changed their path, or the host's state
## disagreed with our prediction), the body is drawn where it was and eases
## onto the corrected position instead of snapping.
##
## Presentation only. It adds a decaying offset to the body's drawn position
## each frame, after netfox's TickInterpolator has placed it and before the
## camera and visuals read it. netfox puts the real state back before every
## tick, so the simulation never sees the offset.

## The body to smooth. Needs a [code]ticked(tick, is_fresh)[/code] signal
## (Skater and Ball have one).
@export var body: Node3D
## Time for half of a correction to disappear (s).
@export var half_life: float = 0.08
## Bigger jumps are teleports (kickoff resets), shown immediately. Ordinary
## corrections at full speed stay well under this (DESIGN §13).
@export var max_correction: float = 8.0

## Current offset from the simulated position (m). Read by the net overlay.
var offset: Vector3 = Vector3.ZERO
## Largest correction seen recently (m), decaying. For the net overlay.
var recent_correction: float = 0.0

## tick -> position after simulating up to that tick (last simulation wins).
var _positions := {}
var _latest := -1
var _before_tick := -1
var _before_pos := Vector3.ZERO
var _applied := Vector3.ZERO
var _last_set := Vector3.INF


func _ready() -> void:
	# Before cameras and visuals, after netfox's interpolation (autoloads
	# process first).
	process_priority = -10
	if body and body.has_signal(&"ticked"):
		body.connect(&"ticked", _on_ticked)
	NetworkRollback.before_loop.connect(_on_before_loop)
	NetworkTime.after_tick_loop.connect(_on_after_tick_loop)


func _on_ticked(tick: int, _is_fresh: bool) -> void:
	_positions[tick + 1] = body.global_position
	_positions.erase(tick + 1 - 128)
	_latest = maxi(_latest, tick + 1)


func _on_before_loop() -> void:
	_before_tick = _latest
	_before_pos = _positions.get(_latest, body.global_position)


## netfox's rollback has run: if it changed the newest tick we had drawn,
## keep drawing from where it was.
func _on_after_tick_loop() -> void:
	if _before_tick < 0 or not _positions.has(_before_tick):
		return
	var correction: Vector3 = _positions[_before_tick] - _before_pos
	var size := correction.length()
	if size < 1e-4:
		return
	if size > max_correction:
		offset = Vector3.ZERO
		return
	offset -= correction
	recent_correction = maxf(recent_correction, size)


func _process(delta: float) -> void:
	if body == null:
		return
	offset *= pow(0.5, delta / maxf(half_life, 0.001))
	if offset.length_squared() < 1e-8:
		offset = Vector3.ZERO
	recent_correction *= pow(0.5, delta / 0.5)
	# If nothing else moved the body since our last frame, take our old
	# offset back out before adding the new one.
	var base := body.global_position
	if base.is_equal_approx(_last_set):
		base -= _applied
	body.global_position = base + offset
	_applied = offset
	_last_set = body.global_position
