class_name LocalSetup
extends RefCounted
## What the title menu's Play screen picked for a local game, read by the
## local match scene (main.gd) and remembered between runs.

enum Mode {
	## A match against bots, or a friend in split-screen.
	MATCH,
	## No clock, no kickoff: skate, practice tricks, shoot at an empty net.
	FREESKATE,
}

const PATH := "user://player.cfg"
const SECTION := "local"

static var mode: int = Mode.MATCH
## Players per team (1–3); bots fill every slot nobody plays.
static var team_size: int = 1
## Regulation time (minutes).
static var minutes: float = 5.0
## Two players on this computer, each with their own half of the screen.
static var split: bool = false
## Split-screen: player 2 on the other team (versus) or on yours (co-op).
static var split_versus: bool = true
## Freeskate: a ball to shoot around, and boost that never runs out.
static var freeskate_ball: bool = true
static var freeskate_unlimited_boost: bool = false

static var _loaded := false


static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	mode = clampi(c.get_value(SECTION, "mode", mode), 0, Mode.size() - 1)
	team_size = clampi(c.get_value(SECTION, "team_size", team_size), 1, 3)
	minutes = clampf(c.get_value(SECTION, "minutes", minutes), 1.0, 20.0)
	split = c.get_value(SECTION, "split", split)
	split_versus = c.get_value(SECTION, "split_versus", split_versus)
	freeskate_ball = c.get_value(SECTION, "freeskate_ball", freeskate_ball)
	freeskate_unlimited_boost = c.get_value(SECTION, "freeskate_unlimited_boost", freeskate_unlimited_boost)


static func save() -> void:
	var c := ConfigFile.new()
	c.load(PATH)  # Keep the menu's other sections (name, addresses).
	c.set_value(SECTION, "mode", mode)
	c.set_value(SECTION, "team_size", team_size)
	c.set_value(SECTION, "minutes", minutes)
	c.set_value(SECTION, "split", split)
	c.set_value(SECTION, "split_versus", split_versus)
	c.set_value(SECTION, "freeskate_ball", freeskate_ball)
	c.set_value(SECTION, "freeskate_unlimited_boost", freeskate_unlimited_boost)
	c.save(PATH)


## The local player's name from the menu, or [param fallback].
static func player_name(fallback := "Player") -> String:
	var c := ConfigFile.new()
	c.load(PATH)
	var n: String = c.get_value("player", "name", fallback)
	return n if n.strip_edges() != "" else fallback


## The line-up: one entry per skater, team A first then B, as
## {team, human (0 = bot, 1 = player 1, 2 = player 2)}. Freeskate has only
## the players.
static func line_up() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mode == Mode.FREESKATE:
		out.append({"team": 0, "human": 1})
		if split:
			out.append({"team": 1, "human": 2})
		return out
	var size := team_size
	if split and not split_versus:
		size = maxi(size, 2)
	for team in 2:
		for slot in size:
			var human := 0
			if team == 0 and slot == 0:
				human = 1
			elif split and slot == (0 if split_versus else 1) and team == (1 if split_versus else 0):
				human = 2
			out.append({"team": team, "human": human})
	return out
