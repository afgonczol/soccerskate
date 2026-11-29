class_name TrickDef
extends Resource
## One button trick (docs/DESIGN.md §5): a flip, grab, grind or manual,
## chosen by its button plus a stick direction. Tricks live as .tres files
## under data/tricks/ and are listed in the TrickBook, so adding or tuning
## one needs no code. Spins and body flips are counted from real rotation
## instead; their points are in SkaterTuning.

enum Kind {
	## Fixed-length board flip. Landing before it finishes is a bail.
	FLIP,
	## Held grab that keeps scoring while held. Landing while holding it is
	## a bail.
	GRAB,
	## Grind on a rail, ledge or the coping, with a balance meter.
	GRIND,
	## Manual on the ground, with a balance meter. Links combos.
	MANUAL,
}

## Stick direction at the moment the button is pressed.
enum Dir { NEUTRAL, UP, DOWN, LEFT, RIGHT }

@export var display_name: String = ""
@export var kind: Kind = Kind.FLIP
@export var direction: Dir = Dir.NEUTRAL

@export_group("Scoring")
## Points for doing the trick at all.
@export var points: float = 100.0
## Grabs, grinds, manuals: extra points per second held.
@export var points_per_second: float = 0.0
## Holding longer than this (s) stops adding points.
@export var max_hold: float = 3.0

@export_group("Flip")
## How long the flip plays (s).
@export var duration: float = 0.45

@export_group("Visual")
## Flips: how far the board turns over the flip, in full turns about its
## own axes: x pitch (impossible), y yaw (shove-it), z roll (kickflip).
@export var board_turns: Vector3 = Vector3.ZERO
## Grabs: the point on the board the hand holds, in board space
## (x toe side, -z nose).
@export var grab_point: Vector3 = Vector3.ZERO
## Grinds and manuals: board yaw across the rail (deg). 90 is a boardslide.
@export var board_yaw_deg: float = 0.0
## Grinds and manuals: board pitch (deg). Positive lifts the nose.
@export var board_pitch_deg: float = 0.0
