class_name MatchEvents
extends Node
## Match results as players should see them (docs/DESIGN.md §13): a goal is
## only shown once it can't be undone.
##
## Online, everyone's SoccerMatch is a prediction until the inputs behind it
## arrive. A client may see the ball cross the line in its prediction and
## then get corrected; even the host may, while a client's input is still in
## flight. So the host keeps the match result for every recent tick and
## confirms a goal once it has every remote player's input up to that tick,
## then tells the clients. Everyone's HUD and goal effects read this node,
## never the raw prediction. Offline there are no remote inputs, so goals
## confirm on the tick they happen.

signal goal_confirmed

@export var soccer: SoccerMatch
## Skaters driven by other peers' input (host side). Their latest input sets
## how far back results are final.
var remote_skaters: Array[Skater] = []
## Latest tick a skater's input has arrived for, -1 if none (tests swap in
## a fake).
var input_tick_of: Callable = NetworkRollback.get_latest_input_tick

# --- Confirmed results (what the HUD shows) ------------------------------
var score: Vector2i = Vector2i.ZERO
var goals: int = 0
var last_goal_team: int = -1
var last_goal_style: bool = false
var last_goal_scorer: int = -1
var last_goal_assist: int = -1
## Tick of the newest result known to be final (host and offline).
var confirmed_tick: int = -1

## tick -> [goals, score, team, style, scorer, assist], the match result after that
## tick's simulation (overwritten when the tick is re-simulated).
var _history := {}
var _latest_tick := -1

const _HISTORY_TICKS := 600


func _ready() -> void:
	if soccer:
		soccer.ticked.connect(_on_ticked)
	NetworkTime.after_tick_loop.connect(_confirm)


func _process(_delta: float) -> void:
	# Keep showing the ball through a goal that isn't confirmed yet, in case
	# it's corrected away.
	if soccer and soccer.ball:
		soccer.ball.explosion_confirmed = goals >= soccer.goals


func _on_ticked(tick: int, _is_fresh: bool) -> void:
	var t := tick + 1
	_history[t] = [soccer.goals, soccer.score, soccer.last_goal_team, soccer.last_goal_style, soccer.last_goal_scorer,
			soccer.last_goal_assist]
	_latest_tick = maxi(_latest_tick, t)
	_history.erase(t - _HISTORY_TICKS)


## The newest tick whose result can no longer change: every remote input
## behind it has arrived. -1 if nothing is final yet.
func final_tick() -> int:
	var t := _latest_tick
	for s in remote_skaters:
		if not is_instance_valid(s):
			continue
		var latest_input: int = input_tick_of.call(s)
		if latest_input < 0:
			return -1
		# Input for tick n decides the state recorded as tick n + 1.
		t = mini(t, latest_input + 1)
	return t


## Confirms whatever became final (runs after every tick loop).
func _confirm() -> void:
	if not multiplayer.is_server():
		return  # Clients hear it from the host.
	var t := final_tick()
	if t < 0 or t <= confirmed_tick:
		return
	var rec: Variant = null
	for back in range(t, maxi(t - _HISTORY_TICKS, confirmed_tick), -1):
		if _history.has(back):
			rec = _history[back]
			break
	confirmed_tick = t
	if rec == null or rec[0] == goals:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_apply.rpc(rec[0], rec[1], rec[2], rec[3], rec[4], rec[5])
	else:
		_apply(rec[0], rec[1], rec[2], rec[3], rec[4], rec[5])


@rpc("authority", "reliable", "call_local")
func _apply(p_goals: int, p_score: Vector2i, team: int, style: bool, scorer: int, assist: int) -> void:
	var new_goal := p_goals > goals
	goals = p_goals
	score = p_score
	last_goal_team = team
	last_goal_style = style
	last_goal_scorer = scorer
	last_goal_assist = assist
	if new_goal:
		goal_confirmed.emit()
