extends GutTest
## Lobby rules (DESIGN §9, §13): balancing joins, team changes, capacity, and
## the match line-up every peer builds the same way.

var lobby: Lobby


func before_each() -> void:
	lobby = Lobby.new()


func test_joins_balance_the_teams() -> void:
	for peer in [1, 20, 30, 40]:
		assert_true(lobby.add_player(peer, "p%d" % peer))
	assert_eq(lobby.count(Lobby.TEAM_A), 2)
	assert_eq(lobby.count(Lobby.TEAM_B), 2)
	assert_eq(lobby.players[0].team, Lobby.TEAM_A, "host goes to team A")


func test_full_lobby_turns_people_away() -> void:
	for peer in range(1, 7):
		assert_true(lobby.add_player(peer, ""))
	assert_false(lobby.add_player(99, "late"), "3v3 holds six")
	assert_eq(lobby.players.size(), 6)


func test_team_change_needs_room() -> void:
	lobby.team_size = 1
	lobby.add_player(1, "host")
	lobby.add_player(2, "guest")
	assert_false(lobby.request_team(2, Lobby.TEAM_A), "team A already has its one player")
	lobby.team_size = 2
	assert_true(lobby.request_team(2, Lobby.TEAM_A))
	assert_eq(lobby.count(Lobby.TEAM_A), 2)


func test_shrinking_teams_moves_the_overflow() -> void:
	for peer in [1, 2, 3]:
		lobby.add_player(peer, "")
		lobby.request_team(peer, Lobby.TEAM_A)
	assert_eq(lobby.count(Lobby.TEAM_A), 3)
	lobby.set_team_size(2)
	assert_eq(lobby.count(Lobby.TEAM_A), 2)
	assert_eq(lobby.count(Lobby.TEAM_B), 1)
	assert_eq(lobby.players[2].team, Lobby.TEAM_B, "the latest joiner moves")


func test_line_up_is_team_a_then_b_with_bots_filling() -> void:
	lobby.add_player(1, "Host")
	lobby.add_player(2, "Guest")
	var slots := lobby.slots()
	assert_eq(slots.size(), 6)
	var expected := [[0, 1], [0, 0], [0, 0], [1, 2], [1, 0], [1, 0]]  # [team, peer]
	for i in slots.size():
		assert_eq(slots[i].index, i)
		assert_eq([slots[i].team, slots[i].peer], expected[i])
	assert_eq(slots[1].name, "Bot 2")


func test_without_bots_both_teams_need_a_player() -> void:
	lobby.fill_bots = false
	lobby.add_player(1, "Host")
	assert_false(lobby.can_start())
	assert_eq(lobby.slots().size(), 1)
	lobby.add_player(2, "Guest")
	assert_true(lobby.can_start())


func test_round_trip_through_dict() -> void:
	lobby.add_player(1, "Host")
	lobby.add_player(77, "  A very long player name here  ")
	lobby.team_size = 2
	lobby.fill_bots = false
	var copy := Lobby.from_dict(lobby.to_dict())
	assert_eq(copy.players, lobby.players)
	assert_eq(copy.team_size, 2)
	assert_false(copy.fill_bots)
	assert_eq(copy.players[1].name, "A very long play", "names are trimmed to 16 characters")
	assert_eq(copy.slots(), lobby.slots())
