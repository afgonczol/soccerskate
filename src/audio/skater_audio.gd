class_name SkaterAudio
extends Node3D
## A skater's sounds (docs/DESIGN.md §11): wheels rolling, grinding and the
## boost thrusters as loops that follow speed, and one-shots for pops,
## landings, bails, flips, kicks, whacks, combos landed and knockdowns.
## Watches the skater's state like the visuals do; presentation only.
##
## The skater a view follows also gets wind noise, which is about the
## camera moving fast, so it isn't positional.

var skater: Skater
## Set for the skater a camera follows: adds the wind.
var followed := false

var _roll: AudioStreamPlayer3D
var _grind: AudioStreamPlayer3D
var _boost: AudioStreamPlayer3D
var _wind: AudioStreamPlayer
var _boost_level := 0.0
var _prev := {}
var _max_air := 0.0


func _ready() -> void:
	if skater == null:
		skater = get_parent() as Skater
	_roll = _loop(&"roll", 9.0)
	_grind = _loop(&"grind", 10.0)
	_boost = _loop(&"boost", 12.0)
	_snapshot()


func _loop(id: StringName, unit_size: float) -> AudioStreamPlayer3D:
	var p := _player(unit_size)
	p.stream = Sfx.stream(id)
	p.volume_db = -80.0
	# Start each skater's loop somewhere different so they don't phase.
	p.play(randf() * 1.5)
	return p


func _player(unit_size: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = Sfx.BUS_SFX
	p.unit_size = unit_size
	p.max_distance = 260.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.attenuation_filter_db = -12.0
	add_child(p)
	return p


func set_followed(on: bool) -> void:
	followed = on
	if on and _wind == null:
		_wind = AudioStreamPlayer.new()
		_wind.bus = Sfx.BUS_SFX
		_wind.stream = Sfx.stream(&"wind")
		_wind.volume_db = -80.0
		add_child(_wind)
		_wind.play()


func _snapshot() -> void:
	var s := skater
	_prev = {
		"jumps": s.jumps_used, "landings": s.landings, "banks": s.banks, "bails": s.bails,
		"knockdowns": s.knockdowns, "flip": s.flip_trick, "grab": s.grab_trick,
		"grinding": s.is_grinding(), "kick_cd": s.kick_cooldown, "whack": s.whack_left,
		"air": not s.grounded and not s.is_grinding(),
	}


func _process(delta: float) -> void:
	var s := skater
	if s == null:
		return
	var speed := s.velocity.length()
	var live := not s.frozen and not s.is_knocked_down()

	# Wheels: louder and higher with speed, silent in the air and on rails.
	var rolling := live and s.grounded and not s.is_grinding()
	_fade(_roll, _db(clampf(speed / 30.0, 0.0, 1.0) * 0.9) if rolling and speed > 0.5 else -80.0, delta, 18.0)
	_roll.pitch_scale = clampf(0.55 + speed / 45.0, 0.55, 1.9)
	# Grind scrape.
	_fade(_grind, _db(clampf(0.4 + speed / 40.0, 0.0, 1.0)) if live and s.is_grinding() else -80.0, delta, 25.0)
	_grind.pitch_scale = clampf(0.8 + speed / 90.0, 0.8, 1.5)
	# Thrusters: snap on, tail off.
	var boosting := live and s.is_boosting()
	_boost_level = move_toward(_boost_level, 1.0 if boosting else 0.0, delta * (14.0 if boosting else 5.0))
	_boost.volume_db = _db(_boost_level * 0.85)
	_boost.pitch_scale = 0.9 + 0.25 * _boost_level + speed / 400.0
	if _wind:
		var rush := clampf((speed - 12.0) / 45.0, 0.0, 1.0) * (1.0 if not s.grounded else 0.45)
		_fade(_wind, _db(rush * 0.8), delta, 4.0)
		_wind.pitch_scale = 0.8 + rush * 0.5

	if not s.grounded:
		_max_air = maxf(_max_air, s.air_time)
	_events(s)
	_snapshot()
	if s.grounded:
		_max_air = 0.0


func _events(s: Skater) -> void:
	# A pop is leaving the ground (or a rail) with jump down; rolling off a
	# lip is silent. The second jump in the air is a lighter pop, or the
	# board whack's swing.
	var air := not s.grounded and not s.is_grinding()
	if air and not _prev.air and (s.jump_hold_left > 0.0 or s.input.is_held(PlayerInput.JUMP)):
		_one_shot(&"pop", -1.0, randf_range(0.95, 1.1))
	elif air and _prev.air and s.jumps_used == 2 and _prev.jumps < 2:
		if s.whack_left > _prev.whack:
			_one_shot(&"whack", 0.0, randf_range(0.95, 1.08))
		else:
			_one_shot(&"pop", -7.0, randf_range(1.1, 1.25))
	if s.landings > _prev.landings:
		if not s.last_landing_clean:
			_one_shot(&"bail", 0.0, randf_range(0.92, 1.05))
		elif _max_air > 1.2:
			_one_shot(&"land_big", 0.0, randf_range(0.92, 1.03))
		elif _max_air > 0.15:
			_one_shot(&"land", _db(clampf(0.45 + _max_air, 0.45, 1.0)), randf_range(0.95, 1.08))
	if s.bails > _prev.bails and s.landings == _prev.landings:
		# Lost a grind or manual's balance without landing.
		_one_shot(&"bail", -3.0, randf_range(1.0, 1.1))
	if s.banks > _prev.banks:
		# Higher and louder the more boost the combo paid.
		var size := clampf(s.last_bank_boost / 60.0, 0.0, 1.0)
		_one_shot(&"bank", _db(0.6 + 0.4 * size), 0.9 + 0.35 * size, 30.0)
	if s.knockdowns > _prev.knockdowns:
		_one_shot(&"knockdown", 2.0, randf_range(0.9, 1.05))
	if s.flip_trick >= 0 and _prev.flip < 0:
		_one_shot(&"flip", -2.0, randf_range(0.95, 1.15))
	if s.grab_trick >= 0 and _prev.grab < 0:
		_one_shot(&"flip", -8.0, randf_range(0.7, 0.8))
	if s.is_grinding() and not _prev.grinding:
		_one_shot(&"grind_start", 0.0, randf_range(0.95, 1.05))
	if s.kick_cooldown > _prev.kick_cd + 0.05:
		_one_shot(&"kick", -3.0, randf_range(0.95, 1.1))


func _one_shot(id: StringName, volume_db: float, pitch: float, unit_size := 10.0) -> void:
	var p := _player(unit_size)
	p.stream = Sfx.stream(id)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	p.play()


static func _db(linear: float) -> float:
	return linear_to_db(maxf(linear, 0.0001))


static func _fade(p: Node, target_db: float, delta: float, rate: float) -> void:
	# Fade in linear volume so loops don't pop.
	var cur := db_to_linear(p.volume_db)
	var want := db_to_linear(target_db)
	p.volume_db = _db(move_toward(cur, want, delta * rate * maxf(absf(want - cur), 0.05)))
