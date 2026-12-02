class_name MatchStats
extends RefCounted
## Per-player match stats (docs/DESIGN.md §9): goals, assists, shots,
## saves, and the trick side of the game (combos landed, best combo, boost
## earned from tricks). Stateless rules; the numbers live in
## SoccerMatch.stats as rollback state, one row of [constant COUNT] per
## skater, so every peer ends up with the host's.
##
## A shot is a touch that puts the ball on target for the other team's
## goal when it wasn't already; a save is a touch that takes it off target
## for your own. "On target" follows the ball's flight (with gravity, no
## bounces) for a few seconds.

enum {
	GOALS,
	ASSISTS,
	SHOTS,
	SAVES,
	COMBOS,
	BEST_COMBO,
	BOOST_EARNED,
	## The skater's bank counter last seen, to spot new combos.
	BANKS_SEEN,
	COUNT,
}

## Seconds of flight that count as on target for a shot, and for the
## threat a save stops (closer, so a long ball cleared at midfield isn't a
## save).
const SHOT_LOOKAHEAD := 3.5
const SAVE_LOOKAHEAD := 2.0
## A save also needs the ball this close to the goal line (m), so meeting
## a hard kickoff hit at midfield isn't one.
const SAVE_RANGE := 50.0
## A teammate's touch this recent before the scorer's is an assist (s).
const ASSIST_WINDOW := 6.0
## Points for the MVP pick, Rocket League-style.
const SCORE_WEIGHTS := {GOALS: 100.0, ASSISTS: 50.0, SAVES: 50.0, SHOTS: 20.0}


static func make(skater_count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(skater_count * COUNT)
	return out


static func value(stats: PackedFloat32Array, skater: int, stat: int) -> float:
	var i := skater * COUNT + stat
	return stats[i] if i >= 0 and i < stats.size() else 0.0


## +1 if a ball at [param pos] moving at [param vel] is headed into the
## goal at +Z (team B's), -1 for the one at -Z, 0 for neither.
static func on_target(pos: Vector3, vel: Vector3, radius: float, gravity: float, arena: ArenaBuilder,
		lookahead := SHOT_LOOKAHEAD, max_distance := INF) -> int:
	if arena == null or absf(vel.z) < 1.0:
		return 0
	var side := signf(vel.z)
	var line := arena.field_length * 0.5 * side
	if absf(line - pos.z) > max_distance:
		return 0
	var t := (line - pos.z) / vel.z
	if t < 0.0 or t > lookahead:
		return 0
	var x := pos.x + vel.x * t
	var y := maxf(pos.y + vel.y * t - 0.5 * gravity * t * t, radius)
	if absf(x) > arena.goal_width * 0.5 + radius * 0.5 or y > arena.goal_height + radius * 0.5:
		return 0
	return int(side)


## Points for the MVP pick.
static func score(stats: PackedFloat32Array, skater: int) -> float:
	var total := 0.0
	for stat: int in SCORE_WEIGHTS:
		total += value(stats, skater, stat) * SCORE_WEIGHTS[stat]
	return total
