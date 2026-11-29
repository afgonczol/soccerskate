class_name ComboRules
extends RefCounted
## Pure scoring rules for tricks, combos and boost (docs/DESIGN.md §5).
## No state: TrickSystem calls these with values from the skater.

## Boost fills 1:1 up to this, then overcharges on a log curve.
const BOOST_LINEAR_CAP := 100.0
## Softness of the overcharge curve: 100 + K × ln(1 + (earned − 100) / K).
const OVERCHARGE_K := 50.0

## Trick keys: a TrickBook index (0..999) for button tricks, or one of these
## bases plus 2 × turns (+1 if turning the negative way) for rotations.
const SPIN_BASE := 1000
const BODY_FLIP_BASE := 2000
const ROLL_BASE := 3000
## Kicking the ball mid-combo.
const BALL_TOUCH_KEY := 4000

## Multiplier for the nth repeat of a trick: ×1, ×0.75, ×0.5, ×0.25, then
## this floor.
const REPEAT_FLOOR := 0.1


## Boost after earning [param gain] on top of [param current]: linear to
## 100, then logarithmic. [param gain] is what you'd have gained with no
## curve.
static func add_boost(current: float, gain: float) -> float:
	return overcharge(earned_from(current) + gain)


## Boost shown for a total of [param earned] with no curve applied.
static func overcharge(earned: float) -> float:
	if earned <= BOOST_LINEAR_CAP:
		return earned
	return BOOST_LINEAR_CAP + OVERCHARGE_K * log(1.0 + (earned - BOOST_LINEAR_CAP) / OVERCHARGE_K)


## Inverse of [method overcharge].
static func earned_from(boost: float) -> float:
	if boost <= BOOST_LINEAR_CAP:
		return boost
	return BOOST_LINEAR_CAP + OVERCHARGE_K * (exp((boost - BOOST_LINEAR_CAP) / OVERCHARGE_K) - 1.0)


## Combo score: sum of trick points × number of tricks, plus
## [param bonus] extra tricks' worth of multiplier (Ball Touches).
static func combo_score(points: PackedFloat32Array, bonus := 0) -> float:
	var total := 0.0
	for p in points:
		total += p
	return total * (points.size() + bonus)


## Boost earned for landing a combo of [param score] points.
static func combo_boost(score: float, scale: float, exponent: float) -> float:
	if score <= 0.0:
		return 0.0
	return scale * pow(score / 1000.0, exponent)


## Points multiplier for a trick already done [param repeats] times.
static func repeat_multiplier(repeats: int) -> float:
	return maxf(1.0 - 0.25 * repeats, REPEAT_FLOOR)


## Whole half-turns in [param angle] (rad), counting one that's within
## [param tolerance] (rad) of done.
static func half_turns(angle: float, tolerance: float) -> int:
	return int(floor((absf(angle) + tolerance) / PI))


## Whole turns in [param angle] (rad), counting one that's within
## [param tolerance] (rad) of done.
static func full_turns(angle: float, tolerance: float) -> int:
	return int(floor((absf(angle) + tolerance) / TAU))


static func rotation_key(base: int, turns: int, angle: float) -> int:
	return base + turns * 2 + (1 if angle < 0.0 else 0)


static func is_rotation_key(key: int) -> bool:
	return key >= SPIN_BASE


## Display name for a trick key.
static func trick_name(key: int, book: TrickBook) -> String:
	if key == BALL_TOUCH_KEY:
		return "Ball Touch"
	if key < SPIN_BASE:
		var def := book.get_trick(key) if book else null
		return def.display_name if def else "?"
	var base := floori(key / 1000.0) * 1000
	var turns := (key - base) >> 1
	var negative := (key - base) % 2 == 1
	match base:
		SPIN_BASE:
			# Positive yaw turns a regular rider's chest toward the nose:
			# frontside.
			return "%s %d" % ["BS" if negative else "FS", turns * 180]
		BODY_FLIP_BASE:
			return _multiple(turns) + ("Frontflip" if negative else "Backflip")
		ROLL_BASE:
			return _multiple(turns) + "Rocket Roll"
	return "?"


static func _multiple(turns: int) -> String:
	match turns:
		1:
			return ""
		2:
			return "Double "
		3:
			return "Triple "
	return "%dx " % turns
