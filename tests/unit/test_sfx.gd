extends GutTest
## The synthesized sound effects build, are audible and in range, and the
## loops loop.


func test_every_sound_builds() -> void:
	for id: StringName in Sfx.SOUNDS:
		var buf := Sfx.build(id)
		assert_gt(buf.size(), SfxSynth.RATE / 50, "%s has some length" % id)
		var peak := 0.0
		var energy := 0.0
		for v in buf:
			peak = maxf(peak, absf(v))
			energy += v * v
		assert_lte(peak, 1.0, "%s doesn't clip" % id)
		assert_gt(sqrt(energy / buf.size()), 0.01, "%s isn't silent" % id)


func test_streams_loop_only_the_loops() -> void:
	for id: StringName in [&"roll", &"boost", &"pop", &"horn"]:
		var s := Sfx.stream(id)
		var loops: bool = Sfx.SOUNDS[id]
		assert_eq(s.loop_mode == AudioStreamWAV.LOOP_FORWARD, loops, "%s loop mode" % id)
		assert_eq(s.format, AudioStreamWAV.FORMAT_16_BITS)


func test_make_loop_crossfades_the_seam() -> void:
	var n := SfxSynth.noise(1.0, 7)
	var looped := SfxSynth.make_loop(n, 0.1)
	assert_eq(looped.size(), n.size() - int(0.1 * SfxSynth.RATE))
	# The end of the loop runs straight into what came after the cut.
	assert_almost_eq(looped[0], n[looped.size()], 0.001)
