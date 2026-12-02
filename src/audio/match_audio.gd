class_name MatchAudio
extends Node
## Sound for a whole match (docs/DESIGN.md §11): gives every skater a
## SkaterAudio and the ball its hits and bounces, and plays the match calls
## itself: the crowd (louder when the ball is near a goal), the kickoff
## countdown, the goal horn and cheer, and the full-time whistle.
## Presentation only; online, goals come from MatchEvents (confirmed).

@export var soccer: SoccerMatch
@export var events: MatchEvents

var _crowd: AudioStreamPlayer
var _crowd_level := 0.5
var _skater_audio: Array[SkaterAudio] = []
var _prev_phase := -1
var _prev_count := 0
var _prev_goals := 0
var _prev_overtime := false
var _prev_bounces := 0
var _prev_touch_tick := 0
var _prev_ball_vel := Vector3.ZERO


## Adds sound to [param p_soccer]'s match under [param parent]. Skips it
## when running headless (tests, servers): nothing would hear it.
static func attach(parent: Node, p_soccer: SoccerMatch, p_events: MatchEvents = null) -> MatchAudio:
	if DisplayServer.get_name() == "headless":
		return null
	var a := MatchAudio.new()
	a.name = "MatchAudio"
	a.soccer = p_soccer
	a.events = p_events
	parent.add_child(a)
	return a


func _ready() -> void:
	for s in soccer.skaters:
		var sa := SkaterAudio.new()
		sa.name = "Audio"
		sa.skater = s
		s.add_child(sa)
		_skater_audio.append(sa)
	_crowd = AudioStreamPlayer.new()
	_crowd.bus = Sfx.BUS_CROWD
	_crowd.stream = Sfx.stream(&"crowd")
	_crowd.volume_db = -14.0
	add_child(_crowd)
	_crowd.play()
	_prev_phase = soccer.phase
	_prev_goals = _goals()
	_prev_overtime = soccer.overtime
	if soccer.ball:
		_prev_bounces = soccer.ball.bounces
		_prev_touch_tick = soccer.ball.last_touch_tick


## The skater followed by a view (wind noise).
func follow(s: Skater) -> void:
	for sa in _skater_audio:
		if sa.skater == s:
			sa.set_followed(true)


func _process(delta: float) -> void:
	var m := soccer
	if m == null:
		return
	# Kickoff countdown: a beep per second, then go.
	if m.phase == SoccerMatch.Phase.KICKOFF:
		var n := int(ceil(m.phase_left))
		if n != _prev_count and n > 0 and n <= 3:
			Sfx.play_2d(self, &"beep", -6.0)
		_prev_count = n
	elif _prev_phase == SoccerMatch.Phase.KICKOFF and m.phase == SoccerMatch.Phase.PLAYING:
		Sfx.play_2d(self, &"go", -4.0)
		_prev_count = 0
	if m.phase == SoccerMatch.Phase.ENDED and _prev_phase != SoccerMatch.Phase.ENDED:
		Sfx.play_2d(self, &"whistle", -4.0)
		Sfx.play_2d(self, &"cheer", -6.0, 0.9, Sfx.BUS_CROWD)
	if m.overtime and not _prev_overtime:
		Sfx.play_2d(self, &"whistle", -8.0, 1.05)
	_prev_overtime = m.overtime
	_prev_phase = m.phase

	if _goals() > _prev_goals:
		Sfx.play_2d(self, &"horn", -3.0)
		Sfx.play_2d(self, &"cheer", 0.0, 1.0, Sfx.BUS_CROWD)
		_crowd_level = 1.0
	_prev_goals = _goals()

	_ball_sounds()

	# The crowd leans in when the ball nears either goal.
	var want := 0.45
	var ball := m.ball
	if ball and m.arena and not ball.exploded:
		var near := absf(ball.global_position.z) / (m.arena.field_length * 0.5)
		want = lerpf(0.45, 0.85, smoothstep(0.55, 0.95, near))
	_crowd_level = move_toward(_crowd_level, want, delta * (0.25 if _crowd_level > want else 0.6))
	_crowd.volume_db = linear_to_db(_crowd_level) - 8.0


func _ball_sounds() -> void:
	var ball := soccer.ball
	if ball == null:
		return
	var vel := ball.velocity
	if ball.last_touch_tick != _prev_touch_tick and not ball.frozen:
		# Louder for harder hits: the change in the ball's speed.
		var force := clampf((vel - _prev_ball_vel).length() / 50.0, 0.15, 1.0)
		_ball_one_shot(&"ball_hit", force, randf_range(0.92, 1.05) * lerpf(1.1, 0.9, force))
	elif ball.bounces > _prev_bounces:
		var force := clampf(vel.length() / 40.0, 0.1, 1.0)
		_ball_one_shot(&"ball_bounce", force * 0.8, randf_range(0.95, 1.08))
	_prev_touch_tick = ball.last_touch_tick
	_prev_bounces = ball.bounces
	_prev_ball_vel = vel


func _ball_one_shot(id: StringName, force: float, pitch: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = Sfx.BUS_SFX
	p.stream = Sfx.stream(id)
	p.unit_size = 16.0
	p.max_distance = 300.0
	p.volume_db = linear_to_db(force) + 2.0
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	soccer.ball.add_child(p)
	p.play()


func _goals() -> int:
	return events.goals if events else soccer.goals
