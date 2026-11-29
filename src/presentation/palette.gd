class_name Palette
extends RefCounted
## Shared colors for presentation. Team colors are placeholders until the art
## pass (docs/DESIGN.md §18); shaders read the same values from the
## team_a_color / team_b_color global shader uniforms in project.godot, so
## change both together.

const TEAM_A := Color(0.08, 0.78, 0.71)
const TEAM_B := Color(1.0, 0.42, 0.24)


## Team 0 is A (defends -Z), team 1 is B (defends +Z).
static func team_color(team: int) -> Color:
	return TEAM_A if team == 0 else TEAM_B
