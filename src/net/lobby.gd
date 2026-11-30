class_name Lobby
extends RefCounted
## Who's in an online match and on which team (docs/DESIGN.md §9, §13). Pure
## data and rules: the host owns the real one and sends copies to everyone
## with [method to_dict] / [method from_dict].
##
## [method slots] turns it into the match line-up. Every peer builds the
## match from the same slots in the same order, so node names and skater
## indices (which ball touches refer to) agree everywhere.

const MAX_TEAM_SIZE := 3
const TEAM_A := 0
const TEAM_B := 1

## Players in join order: {peer: int, name: String, team: int}.
var players: Array[Dictionary] = []
## Skaters per team, 1–3.
var team_size: int = 3
## Fill empty slots with bots.
var fill_bots: bool = true


## Adds [param peer] to the team with fewer players (team A on a tie), or
## returns false if both teams are full.
func add_player(peer: int, player_name: String) -> bool:
	if find(peer) >= 0:
		return true
	var team := TEAM_A if count(TEAM_A) <= count(TEAM_B) else TEAM_B
	if count(team) >= team_size:
		team = 1 - team
		if count(team) >= team_size:
			return false
	players.append({"peer": peer, "name": clean_name(player_name, peer), "team": team})
	return true


func remove_player(peer: int) -> void:
	var i := find(peer)
	if i >= 0:
		players.remove_at(i)


## Moves [param peer] to [param team] if there's room. Returns whether it did.
func request_team(peer: int, team: int) -> bool:
	var i := find(peer)
	if i < 0 or team < TEAM_A or team > TEAM_B:
		return false
	if players[i].team == team:
		return true
	if count(team) >= team_size:
		return false
	players[i].team = team
	return true


## Changes the team size. Players who no longer fit move to the other team
## if it has room; anyone left over stays put and [method can_start] says no.
func set_team_size(size: int) -> void:
	team_size = clampi(size, 1, MAX_TEAM_SIZE)
	for team in [TEAM_A, TEAM_B]:
		while count(team) > team_size and count(1 - team) < team_size:
			# Move the most recent joiner on the crowded team.
			for i in range(players.size() - 1, -1, -1):
				if players[i].team == team:
					players[i].team = 1 - team
					break


func count(team: int) -> int:
	var n := 0
	for p in players:
		if p.team == team:
			n += 1
	return n


func find(peer: int) -> int:
	for i in players.size():
		if players[i].peer == peer:
			return i
	return -1


func can_start() -> bool:
	if players.is_empty() or count(TEAM_A) > team_size or count(TEAM_B) > team_size:
		return false
	# Without bots both teams need someone on them.
	return fill_bots or (count(TEAM_A) > 0 and count(TEAM_B) > 0)


## The match line-up: team A then team B, humans in join order and then bots
## (if [member fill_bots]). Each slot is {index, team, peer, name}; peer 0
## means a bot. Same input, same output, on every peer.
func slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for team in [TEAM_A, TEAM_B]:
		var on_team := 0
		for p in players:
			if p.team == team:
				result.append({"index": result.size(), "team": team, "peer": p.peer, "name": p.name})
				on_team += 1
		if fill_bots:
			for b in range(on_team, team_size):
				result.append({"index": result.size(), "team": team, "peer": 0, "name": "Bot %d" % (b + 1)})
	return result


func to_dict() -> Dictionary:
	return {"players": players.duplicate(true), "team_size": team_size, "fill_bots": fill_bots}


static func from_dict(d: Dictionary) -> Lobby:
	var lobby := Lobby.new()
	lobby.team_size = clampi(int(d.get("team_size", 3)), 1, MAX_TEAM_SIZE)
	lobby.fill_bots = bool(d.get("fill_bots", true))
	for p: Dictionary in d.get("players", []):
		lobby.players.append({"peer": int(p.peer), "name": str(p.name), "team": clampi(int(p.team), 0, 1)})
	return lobby


## Trims a player name to something displayable, with a fallback.
static func clean_name(player_name: String, peer: int) -> String:
	var n := player_name.strip_edges().left(16)
	return n if not n.is_empty() else "Player %d" % (peer % 1000)
