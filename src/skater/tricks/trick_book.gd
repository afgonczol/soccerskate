class_name TrickBook
extends Resource
## Every button trick in the game, looked up by kind and stick direction.
## A trick's index in [member tricks] is its id in the simulation (combos,
## rollback state), so every peer must load the same book.

@export var tricks: Array[TrickDef] = []

## Stick deflection needed to pick a direction variant.
const DIR_THRESHOLD := 0.5


## Index of the [param kind] trick for [param dir], falling back to the
## kind's neutral trick, or -1 if the book has none.
func find(kind: TrickDef.Kind, dir: TrickDef.Dir) -> int:
	var neutral := -1
	for i in tricks.size():
		var t := tricks[i]
		if t.kind != kind:
			continue
		if t.direction == dir:
			return i
		if t.direction == TrickDef.Dir.NEUTRAL and neutral < 0:
			neutral = i
	return neutral


func get_trick(index: int) -> TrickDef:
	return tricks[index] if index >= 0 and index < tricks.size() else null


static func dir_from_stick(stick: Vector2) -> TrickDef.Dir:
	if stick.length() < DIR_THRESHOLD:
		return TrickDef.Dir.NEUTRAL
	if absf(stick.x) > absf(stick.y):
		return TrickDef.Dir.RIGHT if stick.x > 0.0 else TrickDef.Dir.LEFT
	return TrickDef.Dir.UP if stick.y > 0.0 else TrickDef.Dir.DOWN
