extends GutTest
## LocalSetup.line_up(): who plays where in a local game.

var _saved := {}


func before_each() -> void:
	_saved = {"mode": LocalSetup.mode, "team_size": LocalSetup.team_size, "split": LocalSetup.split,
		"split_versus": LocalSetup.split_versus}


func after_each() -> void:
	LocalSetup.mode = _saved.mode
	LocalSetup.team_size = _saved.team_size
	LocalSetup.split = _saved.split
	LocalSetup.split_versus = _saved.split_versus


func _humans(line_up: Array[Dictionary]) -> Array:
	var out := []
	for slot in line_up:
		if slot.human > 0:
			out.append([slot.human, slot.team])
	return out


func test_one_v_one_against_a_bot() -> void:
	LocalSetup.mode = LocalSetup.Mode.MATCH
	LocalSetup.team_size = 1
	LocalSetup.split = false
	var l := LocalSetup.line_up()
	assert_eq(l.size(), 2)
	assert_eq(_humans(l), [[1, 0]])
	assert_eq(l[1].team, 1)


func test_three_v_three_is_team_a_then_b() -> void:
	LocalSetup.mode = LocalSetup.Mode.MATCH
	LocalSetup.team_size = 3
	LocalSetup.split = false
	var l := LocalSetup.line_up()
	assert_eq(l.size(), 6)
	for i in 6:
		assert_eq(l[i].team, 0 if i < 3 else 1)
	assert_eq(_humans(l), [[1, 0]])


func test_split_versus_puts_player_two_on_team_b() -> void:
	LocalSetup.mode = LocalSetup.Mode.MATCH
	LocalSetup.team_size = 2
	LocalSetup.split = true
	LocalSetup.split_versus = true
	assert_eq(_humans(LocalSetup.line_up()), [[1, 0], [2, 1]])


func test_split_co_op_needs_two_on_a_team() -> void:
	LocalSetup.mode = LocalSetup.Mode.MATCH
	LocalSetup.team_size = 1
	LocalSetup.split = true
	LocalSetup.split_versus = false
	var l := LocalSetup.line_up()
	assert_eq(l.size(), 4, "1v1 co-op grows to 2v2")
	assert_eq(_humans(l), [[1, 0], [2, 0]])


func test_freeskate_has_only_players() -> void:
	LocalSetup.mode = LocalSetup.Mode.FREESKATE
	LocalSetup.split = false
	assert_eq(LocalSetup.line_up().size(), 1)
	LocalSetup.split = true
	assert_eq(_humans(LocalSetup.line_up()), [[1, 0], [2, 1]])
