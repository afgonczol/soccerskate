class_name TrickSystem
extends RefCounted
## Tricks, combos and boost awards (docs/DESIGN.md §5). Stateless like
## SkaterMotor: everything lives on the Skater, so ticks can be re-run.
##
## [method step] runs every tick after the motor and handles the trick
## buttons and the balance meter. The motor calls the on_* hooks when the
## skater leaves the ground, lands, or gets on or off a rail.
##
## A combo is a list of trick keys and the points each scored. Points are
## weighted when the trick is done: by the launch type of its air segment
## (flat launches are worth [member SkaterTuning.flat_trick_value]) and by
## the repeat penalty. Landing clean banks the combo as boost; a bail loses
## it.


static func step(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	s.sim_ticks += 1
	if s.is_grinding():
		_hold_step(s, inp, t, dt, inp.steer.x)
		if s.balance_failed():
			SkaterMotor.leave_rail(s, t, false, true)
	elif s.grounded:
		if s.is_manualing():
			if not inp.is_held(PlayerInput.GRIND):
				_finish_hold(s, t)
				_bank(s, t)
			else:
				_hold_step(s, inp, t, dt, inp.steer.y)
				if s.balance_failed():
					_bail(s)
		elif s.just_pressed(PlayerInput.GRIND):
			_start_hold(s, inp, t, TrickDef.Kind.MANUAL)
	else:
		_air_step(s, inp, t, dt)


## Forgets everything trick-related (kickoff, reset).
static func clear(s: Skater) -> void:
	_clear_air(s)
	s.hold_trick = -1
	s.hold_time = 0.0
	s.balance = 0.0
	s.balance_vel = 0.0
	s.combo_keys = PackedInt32Array()
	s.combo_points = PackedFloat32Array()
	s.recent_keys = PackedInt32Array()
	s.recent_ticks = PackedInt32Array()


# --- Hooks from SkaterMotor ---------------------------------------------

## False while a flip or grab is still playing: landing now is a bail.
static func can_land_clean(s: Skater) -> bool:
	return s.flip_trick < 0 and s.grab_trick < 0 and s.grab_release_left <= 0.0


## You can't lock onto a rail mid-flip.
static func can_start_grind(s: Skater) -> bool:
	return s.flip_trick < 0


static func on_leave_ground(s: Skater, t: SkaterTuning) -> void:
	# Manualing off a ledge or ollieing out of a manual: the manual counts and
	# the combo carries on into the air.
	if s.is_manualing():
		_finish_hold(s, t)
	_clear_air(s)


static func on_land(s: Skater, inp: PlayerInput, t: SkaterTuning, clean: bool) -> void:
	if s.is_knocked_down():
		_clear_air(s)
		return
	if not clean:
		_bail(s)
		return
	_score_rotation(s, t)
	_clear_air(s)
	# Land holding grind to go straight into a manual and keep the combo.
	if inp.is_held(PlayerInput.GRIND):
		_start_hold(s, inp, t, TrickDef.Kind.MANUAL)
		return
	_bank(s, t)


static func on_grind_start(s: Skater, inp: PlayerInput, t: SkaterTuning) -> void:
	if s.grab_trick >= 0:
		_finish_grab(s, t)
	if s.is_manualing():
		_finish_hold(s, t)
	_score_rotation(s, t)
	_clear_air(s)
	_start_hold(s, inp, t, TrickDef.Kind.GRIND)


## A kick that connected while in the air, grinding or manualing: the Ball
## Touch trick (DESIGN §5), worth points and extra multiplier.
static func on_ball_touch(s: Skater, t: SkaterTuning) -> void:
	_add(s, t, ComboRules.BALL_TOUCH_KEY, t.ball_touch_points)


## The board whack takes the board in hand: a grab being held ends there
## (it still scores).
static func on_whack(s: Skater, t: SkaterTuning) -> void:
	if s.grab_trick >= 0:
		_finish_grab(s, t)
		s.grab_release_left = 0.0


## Loses the combo (knockdowns).
static func bail(s: Skater) -> void:
	_bail(s)


static func on_rail_exit(s: Skater, t: SkaterTuning, bailed: bool) -> void:
	if bailed:
		_bail(s)
	else:
		_finish_hold(s, t)
	_clear_air(s)


# --- Air ------------------------------------------------------------------

static func _air_step(s: Skater, inp: PlayerInput, t: SkaterTuning, dt: float) -> void:
	if s.flip_trick >= 0:
		s.flip_left -= dt
		if s.flip_left <= 0.0:
			s.flip_trick = -1
			s.flip_left = 0.0
	if s.grab_trick >= 0:
		if inp.is_held(PlayerInput.GRAB):
			s.grab_time += dt
		else:
			_finish_grab(s, t)
	elif s.grab_release_left > 0.0:
		s.grab_release_left = maxf(s.grab_release_left - dt, 0.0)

	if s.flip_trick >= 0 or s.grab_trick >= 0:
		return
	var dir := TrickBook.dir_from_stick(inp.steer)
	if s.just_pressed(PlayerInput.FLIP):
		var i := s.trick_book.find(TrickDef.Kind.FLIP, dir)
		if i >= 0:
			var def := s.trick_book.get_trick(i)
			s.flip_trick = i
			s.flip_left = def.duration
			_add(s, t, i, def.points * launch_weight(s, t))
	elif s.just_pressed(PlayerInput.GRAB):
		var i := s.trick_book.find(TrickDef.Kind.GRAB, dir)
		if i >= 0:
			s.grab_trick = i
			s.grab_time = 0.0


static func _finish_grab(s: Skater, t: SkaterTuning) -> void:
	var def := s.trick_book.get_trick(s.grab_trick)
	if def:
		var held := minf(s.grab_time, def.max_hold)
		_add(s, t, s.grab_trick, (def.points + def.points_per_second * held) * launch_weight(s, t))
	s.grab_trick = -1
	s.grab_time = 0.0
	s.grab_release_left = t.grab_release_time


## Scores this air segment's spins, body flips and rolls.
static func _score_rotation(s: Skater, t: SkaterTuning) -> void:
	var w := launch_weight(s, t)
	var r := s.seg_rot
	var spins := ComboRules.half_turns(r.y, deg_to_rad(t.spin_tolerance))
	if spins > 0:
		_add(s, t, ComboRules.rotation_key(ComboRules.SPIN_BASE, spins, r.y), t.spin_points * spins * w)
	var tol := deg_to_rad(t.flip_tolerance)
	var flips := ComboRules.full_turns(r.x, tol)
	if flips > 0:
		_add(s, t, ComboRules.rotation_key(ComboRules.BODY_FLIP_BASE, flips, r.x), t.body_flip_points * flips * w)
	var rolls := ComboRules.full_turns(r.z, tol)
	if rolls > 0:
		_add(s, t, ComboRules.rotation_key(ComboRules.ROLL_BASE, rolls, r.z), t.roll_points * rolls * w)
	s.seg_rot = Vector3.ZERO


static func _clear_air(s: Skater) -> void:
	s.seg_rot = Vector3.ZERO
	s.flip_trick = -1
	s.flip_left = 0.0
	s.grab_trick = -1
	s.grab_time = 0.0
	s.grab_release_left = 0.0


## Trick value multiplier for the current air segment.
static func launch_weight(s: Skater, t: SkaterTuning) -> float:
	return 1.0 if s.launch_kind == Surface.Kind.RAMP else t.flat_trick_value


# --- Grinds & manuals -----------------------------------------------------

static func _start_hold(s: Skater, inp: PlayerInput, t: SkaterTuning, kind: TrickDef.Kind) -> void:
	var i := s.trick_book.find(kind, TrickBook.dir_from_stick(inp.steer))
	if i < 0:
		return
	s.hold_trick = i
	s.hold_time = 0.0
	# Tip off center to a side that varies from tick to tick, so you have to
	# react rather than learn one correction. Deterministic for rollback.
	s.balance = t.balance_start * (1.0 if (s.sim_ticks * 7 + s.combo_keys.size()) % 2 == 0 else -1.0)
	s.balance_vel = 0.0


## Advances the balance meter. [param control] is the stick axis that
## steers it: pushing the stick toward a side moves the balance that way, so
## you counter a lean by pressing the other way.
static func _hold_step(s: Skater, _inp: PlayerInput, t: SkaterTuning, dt: float, control: float) -> void:
	if s.hold_trick < 0:
		return
	s.hold_time += dt
	var instability := t.balance_instability * (1.0 + t.balance_growth * s.hold_time)
	s.balance_vel += (instability * s.balance + control * t.balance_control) * dt
	s.balance_vel *= exp(-t.balance_damping * dt)
	s.balance += s.balance_vel * dt


static func _finish_hold(s: Skater, t: SkaterTuning) -> void:
	var def := s.trick_book.get_trick(s.hold_trick)
	if def:
		_add(s, t, s.hold_trick, def.points + def.points_per_second * minf(s.hold_time, def.max_hold))
	s.hold_trick = -1
	s.hold_time = 0.0
	s.balance = 0.0
	s.balance_vel = 0.0


# --- Combo ----------------------------------------------------------------

## Adds a trick worth [param points] before the repeat penalty.
static func _add(s: Skater, t: SkaterTuning, key: int, points: float) -> void:
	points *= ComboRules.repeat_multiplier(_repeats(s, t, key))
	s.combo_keys = s.combo_keys + PackedInt32Array([key])
	s.combo_points = s.combo_points + PackedFloat32Array([points])


## How many times [param key] is already in this combo or was banked within
## the repeat window.
static func _repeats(s: Skater, t: SkaterTuning, key: int) -> int:
	var n := s.combo_keys.count(key)
	var window := int(t.repeat_window * 60.0)
	for i in s.recent_keys.size():
		if s.recent_keys[i] == key and s.sim_ticks - s.recent_ticks[i] <= window:
			n += 1
	return n


static func _bank(s: Skater, t: SkaterTuning) -> void:
	if s.combo_keys.is_empty():
		return
	var score := ComboRules.combo_score(s.combo_points, _bonus(s.combo_keys, t))
	var gain := ComboRules.combo_boost(score, t.combo_boost_scale, t.combo_boost_exponent)
	s.boost = ComboRules.add_boost(s.boost, gain)
	s.last_bank_score = score
	s.last_bank_boost = gain
	s.banks += 1
	# Remember these for the repeat penalty, dropping ones past the window.
	var window := int(t.repeat_window * 60.0)
	var keys := PackedInt32Array()
	var ticks := PackedInt32Array()
	for i in s.recent_keys.size():
		if s.sim_ticks - s.recent_ticks[i] <= window:
			keys.append(s.recent_keys[i])
			ticks.append(s.recent_ticks[i])
	for k in s.combo_keys:
		keys.append(k)
		ticks.append(s.sim_ticks)
	s.recent_keys = keys
	s.recent_ticks = ticks
	s.combo_keys = PackedInt32Array()
	s.combo_points = PackedFloat32Array()


static func _bail(s: Skater) -> void:
	if s.in_combo():
		s.bails += 1
	s.combo_keys = PackedInt32Array()
	s.combo_points = PackedFloat32Array()
	s.hold_trick = -1
	s.hold_time = 0.0
	s.balance = 0.0
	s.balance_vel = 0.0
	_clear_air(s)


# --- Read-only view for the HUD -------------------------------------------

## The combo as it would score if it ended well right now, including the
## grab, grind or manual in progress and this air's rotation so far:
## {names: PackedStringArray, score: float, count: int}. Doesn't change
## anything.
static func preview(s: Skater) -> Dictionary:
	var t := s.tuning
	var names := PackedStringArray()
	var points := PackedFloat32Array(s.combo_points)
	for k in s.combo_keys:
		names.append(ComboRules.trick_name(k, s.trick_book))
	var live: Array = []  # [key, points before repeats]
	var w := launch_weight(s, t)
	if s.grab_trick >= 0:
		var def := s.trick_book.get_trick(s.grab_trick)
		live.append([s.grab_trick, (def.points + def.points_per_second * minf(s.grab_time, def.max_hold)) * w])
	if s.hold_trick >= 0:
		var def := s.trick_book.get_trick(s.hold_trick)
		live.append([s.hold_trick, def.points + def.points_per_second * minf(s.hold_time, def.max_hold)])
	if not s.grounded and not s.is_grinding():
		var r := s.seg_rot
		var spins := ComboRules.half_turns(r.y, deg_to_rad(t.spin_tolerance))
		if spins > 0:
			live.append([ComboRules.rotation_key(ComboRules.SPIN_BASE, spins, r.y), t.spin_points * spins * w])
		var tol := deg_to_rad(t.flip_tolerance)
		var flips := ComboRules.full_turns(r.x, tol)
		if flips > 0:
			live.append([ComboRules.rotation_key(ComboRules.BODY_FLIP_BASE, flips, r.x), t.body_flip_points * flips * w])
		var rolls := ComboRules.full_turns(r.z, tol)
		if rolls > 0:
			live.append([ComboRules.rotation_key(ComboRules.ROLL_BASE, rolls, r.z), t.roll_points * rolls * w])
	for item: Array in live:
		names.append(ComboRules.trick_name(item[0], s.trick_book))
		points.append(item[1] * ComboRules.repeat_multiplier(_repeats(s, t, item[0])))
	var bonus := _bonus(s.combo_keys, t)
	return {"names": names, "score": ComboRules.combo_score(points, bonus), "count": points.size() + bonus}


## Extra multiplier from Ball Touches in [param keys].
static func _bonus(keys: PackedInt32Array, t: SkaterTuning) -> int:
	return keys.count(ComboRules.BALL_TOUCH_KEY) * t.ball_touch_bonus
