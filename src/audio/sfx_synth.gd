class_name SfxSynth
extends RefCounted
## Small DSP toolkit for synthesizing the game's sound effects from code
## (docs/DESIGN.md §11: audio). Everything works on mono float buffers at
## [constant RATE]; [method to_stream] turns one into an AudioStreamWAV.
##
## Each recipe in Sfx builds a sound out of noise, oscillators, filters and
## envelopes, so there are no audio files to license. A recorded sound can
## replace any of them later without touching the code that plays it.

const RATE := 22050


static func samples(seconds: float) -> int:
	return maxi(int(seconds * RATE), 1)


static func silence(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(samples(seconds))
	return out


## White noise in -1..1, repeatable for a given [param seed].
static func noise(seconds: float, seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := silence(seconds)
	for i in out.size():
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


## Brown-ish noise (leaky integrated white noise): a deep rumble.
static func rumble(seconds: float, seed: int) -> PackedFloat32Array:
	var w := noise(seconds, seed)
	var acc := 0.0
	for i in w.size():
		acc = acc * 0.985 + w[i] * 0.12
		w[i] = acc
	return normalized(w)


## A sine whose frequency glides from [param f0] to [param f1] Hz
## (exponentially, like a pitch drop).
static func sweep(seconds: float, f0: float, f1: float, phase := 0.0) -> PackedFloat32Array:
	var out := silence(seconds)
	var n := out.size()
	var ph := phase
	for i in n:
		var f := f0 * pow(f1 / f0, float(i) / n)
		ph += TAU * f / RATE
		out[i] = sin(ph)
	return out


## A sum of harmonics 1..[param harmonics] with 1/k amplitude (a soft
## sawtooth), at [param freq] Hz with optional vibrato.
static func saw(seconds: float, freq: float, harmonics: int, vibrato_hz := 0.0, vibrato_depth := 0.0) -> PackedFloat32Array:
	var out := silence(seconds)
	var ph := 0.0
	for i in out.size():
		var f := freq * (1.0 + vibrato_depth * sin(TAU * vibrato_hz * i / RATE))
		ph += TAU * f / RATE
		var v := 0.0
		for k in range(1, harmonics + 1):
			v += sin(ph * k) / k
		out[i] = v * 0.6
	return out


## One-pole low-pass at [param cutoff] Hz.
static func lowpass(buf: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	var out := buf.duplicate()
	for i in out.size():
		y += a * (out[i] - y)
		out[i] = y
	return out


## One-pole high-pass at [param cutoff] Hz.
static func highpass(buf: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var low := lowpass(buf, cutoff)
	var out := buf.duplicate()
	for i in out.size():
		out[i] -= low[i]
	return out


## Resonant band-pass (RBJ biquad, constant peak gain) at [param center] Hz.
## [param center_end] glides the center over the buffer for swooshes.
static func bandpass(buf: PackedFloat32Array, center: float, q: float, center_end := -1.0) -> PackedFloat32Array:
	var out := buf.duplicate()
	var n := out.size()
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var glide := center_end > 0.0
	var b0 := 0.0
	var b2 := 0.0
	var a0 := 1.0
	var a1 := 0.0
	var a2 := 0.0
	for i in n:
		if i == 0 or (glide and i % 32 == 0):
			var f := center * pow(center_end / center, float(i) / n) if glide else center
			var w0 := TAU * minf(f, RATE * 0.45) / RATE
			var alpha := sin(w0) / (2.0 * q)
			b0 = alpha
			b2 = -alpha
			a0 = 1.0 + alpha
			a1 = -2.0 * cos(w0)
			a2 = 1.0 - alpha
		var x := out[i]
		var y := (b0 * x + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[i] = y
	return out


## Multiplies by an attack/decay envelope: linear rise over [param attack]
## seconds, then exponential decay with time constant [param decay].
static func env(buf: PackedFloat32Array, attack: float, decay: float, delay := 0.0) -> PackedFloat32Array:
	var out := buf.duplicate()
	for i in out.size():
		var t := float(i) / RATE - delay
		var g := 0.0
		if t >= 0.0:
			g = t / attack if t < attack else exp(-(t - attack) / decay)
		out[i] *= g
	return out


## Multiplies by a hold envelope: rise over [param attack], hold, then fall
## over the last [param release] seconds.
static func hold(buf: PackedFloat32Array, attack: float, release: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	var n := out.size()
	var a := maxi(int(attack * RATE), 1)
	var r := maxi(int(release * RATE), 1)
	for i in n:
		var g := minf(float(i) / a, 1.0)
		g = minf(g, float(n - 1 - i) / r)
		out[i] *= clampf(g, 0.0, 1.0)
	return out


## Slow random loudness wobble between [param floor_gain] and 1, changing
## about [param rate_hz] times a second (crowds, wind, scrapes).
static func wobble(buf: PackedFloat32Array, rate_hz: float, floor_gain: float, seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := buf.duplicate()
	var step := maxi(int(RATE / maxf(rate_hz, 0.01)), 1)
	var from := rng.randf()
	var to := rng.randf()
	for i in out.size():
		if i % step == 0:
			from = to
			to = rng.randf()
		var t := float(i % step) / step
		var g := lerpf(from, to, t * t * (3.0 - 2.0 * t))
		out[i] *= lerpf(floor_gain, 1.0, g)
	return out


## Sparse random clicks: [param per_second] short decaying impulses.
static func crackle(seconds: float, per_second: float, seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := silence(seconds)
	var p := per_second / RATE
	var level := 0.0
	var sign := 1.0
	for i in out.size():
		if rng.randf() < p:
			level = rng.randf_range(0.4, 1.0)
			sign = -sign
		out[i] = level * sign
		level *= 0.82
	return out


## [param a] + [param b] × [param gain_b], as long as the longer one.
static func mix(a: PackedFloat32Array, b: PackedFloat32Array, gain_b := 1.0, offset := 0.0) -> PackedFloat32Array:
	var start := int(offset * RATE)
	var out := a.duplicate()
	if out.size() < start + b.size():
		out.resize(start + b.size())
	for i in b.size():
		out[start + i] += b[i] * gain_b
	return out


static func gain(buf: PackedFloat32Array, g: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	for i in out.size():
		out[i] *= g
	return out


## Scales so the loudest sample is [param peak].
static func normalized(buf: PackedFloat32Array, peak := 1.0) -> PackedFloat32Array:
	var m := 0.0
	for v in buf:
		m = maxf(m, absf(v))
	return gain(buf, peak / m) if m > 1e-6 else buf.duplicate()


## Soft clip (tanh-like) for warmth and to keep mixes in range.
static func saturate(buf: PackedFloat32Array, drive: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	var norm := 1.0 / tanh(drive)
	for i in out.size():
		out[i] = tanh(out[i] * drive) * norm
	return out


## Makes a buffer loop seamlessly: the last [param fade] seconds are
## crossfaded into the start and cut off.
static func make_loop(buf: PackedFloat32Array, fade: float) -> PackedFloat32Array:
	var xf := mini(int(fade * RATE), buf.size() / 3)
	var n := buf.size() - xf
	var out := buf.slice(0, n)
	for i in xf:
		var t := float(i) / xf
		out[i] = buf[i] * sqrt(t) + buf[n + i] * sqrt(1.0 - t)
	return out


## A 16-bit mono AudioStreamWAV. Loops over the whole buffer if
## [param loop].
static func to_stream(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s
