class_name Sfx
extends RefCounted
## The game's sound effects, synthesized from code (SfxSynth) the first time
## each is asked for and cached. Settings warms the cache on a worker thread
## at startup so nothing is built mid-match.
##
## Buses: [constant BUS_SFX] (skaters, ball, match calls), [constant BUS_CROWD]
## (crowd and ambience) and [constant BUS_UI]; Settings creates them and sets
## their volumes.

const S := preload("res://src/audio/sfx_synth.gd")

const BUS_SFX := &"SFX"
const BUS_CROWD := &"Crowd"
const BUS_UI := &"UI"

## Every sound by name, with whether it loops.
const SOUNDS := {
	&"pop": false, &"land": false, &"land_big": false, &"bail": false, &"flip": false,
	&"grind_start": false, &"kick": false, &"whack": false, &"ball_hit": false, &"ball_bounce": false,
	&"bump": false, &"knockdown": false, &"bank": false, &"beep": false, &"go": false,
	&"horn": false, &"cheer": false, &"whistle": false, &"ui_move": false, &"ui_click": false,
	&"roll": true, &"grind": true, &"boost": true, &"wind": true, &"crowd": true,
}

static var _cache := {}
static var _lock := Mutex.new()


## The stream for [param id], built on first use.
static func stream(id: StringName) -> AudioStreamWAV:
	_lock.lock()
	var s: AudioStreamWAV = _cache.get(id)
	_lock.unlock()
	if s:
		return s
	s = S.to_stream(build(id), SOUNDS.get(id, false))
	_lock.lock()
	_cache[id] = s
	_lock.unlock()
	return s


## Builds every sound (call from a worker thread).
static func warm_up() -> void:
	for id: StringName in SOUNDS:
		stream(id)


## Plays a one-shot non-positional sound on [param bus] under
## [param parent] and frees the player when done.
static func play_2d(parent: Node, id: StringName, volume_db := 0.0, pitch := 1.0, bus: StringName = BUS_SFX) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream(id)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = bus
	if bus == BUS_UI:
		p.process_mode = Node.PROCESS_MODE_ALWAYS  # Menus play over a paused game.
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.play()


## The raw samples for [param id] (see SfxSynth).
static func build(id: StringName) -> PackedFloat32Array:
	match id:
		&"pop":
			# Tail snapping on concrete: a bright click and a woody knock.
			var click := S.env(S.bandpass(S.noise(0.12, 11), 2600.0, 1.2), 0.0005, 0.006)
			var knock := S.env(S.sweep(0.12, 560.0, 430.0), 0.001, 0.03)
			var body := S.env(S.sweep(0.12, 190.0, 140.0), 0.002, 0.05)
			return S.normalized(S.mix(S.mix(S.gain(click, 1.4), knock, 0.7), body, 0.6), 0.9)
		&"land", &"land_big":
			var big := id == &"land_big"
			var thud := S.env(S.sweep(0.4, 110.0 if not big else 90.0, 48.0), 0.002, 0.09 if not big else 0.14)
			var knock := S.env(S.sweep(0.4, 320.0, 240.0), 0.001, 0.035)
			var slap := S.env(S.lowpass(S.noise(0.4, 21), 1800.0), 0.001, 0.04)
			var rattle := S.env(S.bandpass(S.crackle(0.4, 160.0, 22), 3000.0, 2.0), 0.005, 0.07)
			var out := S.mix(S.mix(S.mix(thud, knock, 0.5), slap, 0.9), rattle, 0.5)
			return S.normalized(S.saturate(out, 1.5), 0.95)
		&"bail":
			var thud := S.env(S.sweep(0.7, 100.0, 45.0), 0.002, 0.12)
			var scrape := S.env(S.bandpass(S.noise(0.7, 31), 1600.0, 2.5, 500.0), 0.01, 0.22)
			var clatter := S.env(S.bandpass(S.crackle(0.7, 60.0, 32), 2200.0, 3.0), 0.01, 0.2, 0.08)
			return S.normalized(S.mix(S.mix(thud, scrape, 0.8), clatter, 0.7), 0.95)
		&"flip":
			# Board whipping round: a short rising swish.
			var swish := S.env(S.bandpass(S.noise(0.22, 41), 700.0, 1.6, 2400.0), 0.05, 0.05)
			return S.normalized(swish, 0.7)
		&"whack":
			var swish := S.env(S.bandpass(S.noise(0.3, 42), 450.0, 1.4, 2200.0), 0.06, 0.06)
			return S.normalized(swish, 0.85)
		&"kick":
			var swish := S.env(S.bandpass(S.noise(0.2, 43), 900.0, 1.3, 2600.0), 0.025, 0.04)
			return S.normalized(swish, 0.7)
		&"grind_start":
			# Trucks locking onto steel: inharmonic metal partials.
			var out := S.env(S.highpass(S.noise(0.5, 51), 2000.0), 0.0005, 0.01)
			for p: Array in [[930.0, 0.6, 0.12], [1480.0, 0.45, 0.09], [2270.0, 0.35, 0.07], [3330.0, 0.2, 0.05]]:
				out = S.mix(out, S.env(S.sweep(0.5, p[0], p[0] * 0.99), 0.001, p[2]), p[1])
			return S.normalized(out, 0.8)
		&"ball_hit", &"ball_bounce":
			# A big inflated ball: a deep "boomf" with a rubbery pock on top.
			var hit := id == &"ball_hit"
			# Laptop speakers lose everything under ~150 Hz, so the pock and
			# the slap carry it there; the boom is for headphones.
			var boom := S.env(S.sweep(0.5, 110.0 if hit else 90.0, 45.0), 0.002, 0.14 if hit else 0.1)
			var pock := S.env(S.sweep(0.5, 300.0 if hit else 240.0, 190.0), 0.001, 0.05)
			var slap := S.env(S.bandpass(S.noise(0.5, 61), 900.0 if hit else 650.0, 0.9), 0.0008, 0.03)
			var out := S.mix(S.mix(boom, pock, 0.75), slap, 1.6 if hit else 1.0)
			return S.normalized(S.saturate(out, 1.8 if hit else 1.3), 0.95)
		&"bump":
			var thud := S.env(S.sweep(0.35, 140.0, 70.0), 0.002, 0.07)
			var slap := S.env(S.lowpass(S.noise(0.35, 71), 1000.0), 0.001, 0.04)
			return S.normalized(S.mix(thud, slap, 0.8), 0.85)
		&"knockdown":
			var thud := S.env(S.sweep(0.9, 120.0, 40.0), 0.002, 0.16)
			var crash := S.env(S.bandpass(S.noise(0.9, 81), 1200.0, 1.2, 400.0), 0.003, 0.18)
			var clatter := S.env(S.bandpass(S.crackle(0.9, 90.0, 82), 2600.0, 2.5), 0.01, 0.25, 0.05)
			return S.normalized(S.saturate(S.mix(S.mix(thud, crash, 0.9), clatter, 0.6), 1.6), 0.95)
		&"bank":
			# Boost earned: a quick rising three-note chime.
			var out := S.silence(1.4)
			var notes := [1046.5, 1318.5, 1568.0, 2093.0]
			for k in notes.size():
				var f: float = notes[k]
				var bell := S.mix(S.sweep(1.2, f, f), S.sweep(1.2, f * 2.76, f * 2.76), 0.25)
				out = S.mix(out, S.env(bell, 0.002, 0.18 if k < 3 else 0.32), 0.5, k * 0.06)
			return S.normalized(out, 0.8)
		&"beep":
			var tone := S.mix(S.sweep(0.22, 880.0, 880.0), S.sweep(0.22, 1760.0, 1760.0), 0.3)
			return S.normalized(S.hold(tone, 0.005, 0.06), 0.7)
		&"go":
			var tone := S.mix(S.sweep(0.6, 1318.5, 1318.5), S.sweep(0.6, 2637.0, 2637.0), 0.3)
			tone = S.mix(tone, S.sweep(0.6, 659.25, 659.25), 0.5)
			return S.normalized(S.hold(tone, 0.005, 0.3), 0.8)
		&"horn":
			# Stadium goal horn: a brassy major chord with a little scoop up.
			var out := S.silence(2.4)
			for f: float in [116.5, 146.8, 174.6, 233.1]:
				var tone := S.saw(2.4, f, 14, 5.5, 0.004)
				out = S.mix(out, tone, 0.3)
			out = S.lowpass(S.lowpass(out, 2400.0), 3200.0)
			out = S.saturate(S.hold(out, 0.06, 0.45), 2.2)
			return S.normalized(out, 0.85)
		&"cheer":
			# Crowd roar: wide band noise swelling up, a few whistles in it.
			var roar := S.mix(S.bandpass(S.noise(4.5, 91), 700.0, 0.6), S.bandpass(S.noise(4.5, 92), 1800.0, 0.9), 0.6)
			roar = S.wobble(roar, 7.0, 0.65, 93)
			roar = S.env(roar, 0.35, 1.6, 0.0)
			for k in 3:
				var f := 2400.0 + 400.0 * k
				var whistle := S.env(S.saw(0.7, f, 1, 7.0, 0.02), 0.05, 0.25)
				roar = S.mix(roar, whistle, 0.08, 0.3 + 0.55 * k)
			return S.normalized(roar, 0.9)
		&"whistle":
			# Referee's full-time whistle: two short blasts and a long one.
			var out := S.silence(1.9)
			for blast: Array in [[0.0, 0.18], [0.3, 0.18], [0.62, 0.9]]:
				var tone := S.saw(blast[1], 2750.0, 2, 32.0, 0.025)
				var breath := S.bandpass(S.noise(blast[1], 101), 2750.0, 4.0)
				out = S.mix(out, S.hold(S.mix(tone, breath, 0.5), 0.015, 0.05), 0.6, blast[0])
			return S.normalized(out, 0.75)
		&"ui_move":
			return S.normalized(S.env(S.sweep(0.06, 1500.0, 1500.0), 0.001, 0.012), 0.35)
		&"ui_click":
			var tick := S.env(S.sweep(0.12, 1100.0, 1650.0), 0.001, 0.03)
			return S.normalized(S.mix(tick, S.env(S.sweep(0.12, 2200.0, 3300.0), 0.001, 0.015), 0.4), 0.5)
		&"roll":
			# Urethane on concrete: a low rumble with a little grit. Played
			# faster with speed.
			var rumble := S.lowpass(S.rumble(2.6, 111), 520.0)
			var grit := S.bandpass(S.crackle(2.6, 40.0, 112), 1800.0, 1.5)
			var hiss := S.bandpass(S.noise(2.6, 113), 900.0, 0.8)
			var out := S.mix(S.mix(rumble, grit, 0.25), hiss, 0.12)
			return S.normalized(S.make_loop(S.wobble(out, 3.0, 0.75, 114), 0.3), 0.8)
		&"grind":
			# Steel on steel: resonant scrape with chatter.
			var n := S.noise(2.1, 121)
			var out := S.silence(2.1)
			for p: Array in [[1150.0, 9.0, 1.0], [2310.0, 11.0, 0.7], [3480.0, 13.0, 0.45], [760.0, 5.0, 0.5]]:
				out = S.mix(out, S.bandpass(n, p[0], p[1]), p[2])
			out = S.mix(out, S.bandpass(S.crackle(2.1, 120.0, 122), 2600.0, 2.0), 0.35)
			return S.normalized(S.make_loop(S.wobble(out, 9.0, 0.55, 123), 0.25), 0.8)
		&"boost":
			# Rocket thrusters: a throaty roar with crackle.
			var roar := S.lowpass(S.lowpass(S.noise(2.2, 131), 900.0), 1400.0)
			var body := S.bandpass(S.noise(2.2, 132), 320.0, 1.4)
			var crack := S.bandpass(S.crackle(2.2, 70.0, 133), 1400.0, 1.0)
			var out := S.mix(S.mix(roar, body, 0.8), crack, 0.25)
			return S.normalized(S.make_loop(S.saturate(S.wobble(out, 14.0, 0.8, 134), 1.4), 0.25), 0.85)
		&"wind":
			var out := S.lowpass(S.bandpass(S.noise(3.5, 141), 420.0, 0.7), 1100.0)
			return S.normalized(S.make_loop(S.wobble(out, 1.3, 0.45, 142), 0.6), 0.8)
		&"crowd":
			# A stadium murmur: overlapping voice-band noise drifting in level.
			var low := S.wobble(S.bandpass(S.noise(7.0, 151), 450.0, 0.9), 2.2, 0.5, 152)
			var mid := S.wobble(S.bandpass(S.noise(7.0, 153), 1100.0, 1.2), 3.1, 0.4, 154)
			var high := S.wobble(S.bandpass(S.noise(7.0, 155), 2300.0, 1.6), 4.3, 0.3, 156)
			var out := S.mix(S.mix(low, mid, 0.7), high, 0.3)
			return S.normalized(S.make_loop(out, 1.2), 0.8)
	push_error("Sfx: no recipe for %s" % id)
	return S.silence(0.1)
