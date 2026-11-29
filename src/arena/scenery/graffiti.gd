class_name Graffiti
extends Node3D
## Graffiti on the bowl walls in each team's colors (docs/DESIGN.md §11):
## team A's half (-Z) gets teal pieces, team B's half (+Z) orange ones, so
## you can tell which end you're facing.
##
## Pieces are painted procedurally with 2D drawing calls into off-screen
## viewports once at startup, copied into textures, and projected onto the
## curved walls with decals. Decals skip the skater render layer, so they
## never paint the rider. Skipped when running headless.

const PIECE_SIZE := Vector2i(512, 256)
const WORDS_A: Array[String] = ["GNAR", "SEND IT", "SHRED", "OLLIE", "RAD", "KICKFLIP"]
const WORDS_B: Array[String] = ["BOOST", "GOAL!", "SK8", "STOKED", "BAIL", "NO COMPLY"]

@export var arena: ArenaBuilder
@export var paint_seed: int = 7
## Wall height (above the floor) the pieces are centered on.
@export var center_height: float = 3.4
@export var piece_width: float = 10.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if arena == null or DisplayServer.get_name() == "headless":
		return
	_rng.seed = paint_seed
	_paint.call_deferred()


## One decal per entry: [position on the wall face at floor level, outward
## wall normal, team].
func _spots() -> Array:
	var hx := arena.field_width * 0.5
	var hz := arena.field_length * 0.5
	var straight_z := hz - arena.corner_radius - piece_width * 0.5
	var straight_x := hx - arena.corner_radius - piece_width * 0.5
	var spots := []
	for side: float in [-1.0, 1.0]:
		for f: float in [-1.0, -0.4, 0.4, 1.0]:
			var z := f * straight_z
			spots.append([Vector3(side * hx, 0, z), Vector3(side, 0, 0), 0 if z < 0.0 else 1])
	# End walls: either side of where the goals will go.
	for team in 2:
		var end := -1.0 if team == 0 else 1.0
		for x: float in [-straight_x, straight_x]:
			spots.append([Vector3(x, 0, end * hz), Vector3(0, 0, end), team])
	return spots


func _paint() -> void:
	var spots := _spots()
	var viewports: Array[SubViewport] = []
	var words_a := WORDS_A.duplicate()
	var words_b := WORDS_B.duplicate()
	for spot: Array in spots:
		var team: int = spot[2]
		var pool: Array = words_a if team == 0 else words_b
		var word: String = pool.pop_at(_rng.randi() % pool.size())
		if pool.is_empty():
			pool.append_array(WORDS_A if team == 0 else WORDS_B)
		var vp := SubViewport.new()
		vp.size = PIECE_SIZE
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var piece := GraffitiPiece.new()
		piece.word = word
		piece.team = team
		piece.piece_seed = _rng.randi()
		piece.size = Vector2(PIECE_SIZE)
		vp.add_child(piece)
		add_child(vp)
		viewports.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for i in spots.size():
		var img := viewports[i].get_texture().get_image()
		viewports[i].queue_free()
		if img == null or img.is_empty():
			continue
		img.generate_mipmaps()
		_add_decal(spots[i], ImageTexture.create_from_image(img))


func _add_decal(spot: Array, tex: Texture2D) -> void:
	var base: Vector3 = spot[0]
	var n: Vector3 = spot[1]
	var height := piece_width * PIECE_SIZE.y / PIECE_SIZE.x
	var decal := Decal.new()
	decal.texture_albedo = tex
	# Decals project along their -Y onto the XZ plane, image top toward -Z:
	# X runs to the viewer's right, Y points back into the arena, Z down.
	var x_axis := n.cross(Vector3.UP)
	var basis := Basis(x_axis, -n, x_axis.cross(-n))
	# Reach from just behind the wall face to over the transition below.
	var depth := 2.2
	decal.size = Vector3(piece_width, depth, height)
	decal.transform = Transform3D(basis, base + Vector3.UP * center_height - n * (depth * 0.5 - 0.3))
	decal.cull_mask = 1
	decal.normal_fade = 0.2
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	decal.modulate = Color(1, 1, 1, 0.94)
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 110.0
	decal.distance_fade_length = 20.0
	add_child(decal)


## Draws one graffiti piece: a word in chunky slanted letters with a 3D
## block shadow, thick outline, two-tone fill, drips and sparkles, sometimes
## on a cloud backdrop.
class GraffitiPiece:
	extends Control

	var word := "RAD"
	var team := 0
	var piece_seed := 0

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = piece_seed
		var team_col := Palette.team_color(team)
		var palettes := [
			# fill, second fill, outline, block shadow, backdrop
			[team_col, team_col.lightened(0.45), Color(0.06, 0.07, 0.15), Color(0.32, 0.1, 0.5), Color(0.98, 0.86, 0.22)],
			[team_col.lightened(0.2), Color(1, 1, 1), Color(0.05, 0.05, 0.06), team_col.darkened(0.6), Color(0.95, 0.3, 0.55)],
			[Color(1, 1, 1), team_col, team_col.darkened(0.65), Color(0.08, 0.08, 0.1), team_col.lightened(0.3)],
		]
		var pal: Array = palettes[rng.randi() % palettes.size()]

		var fv := FontVariation.new()
		fv.base_font = ThemeDB.fallback_font
		fv.variation_embolden = 1.3
		fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.28, 1), Vector2.ZERO)
		fv.spacing_glyph = -4
		var font_size := 150
		while font_size > 40 and fv.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x - 90:
			font_size -= 6
		var text_size := fv.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var origin := Vector2((size.x - text_size.x) * 0.5, size.y * 0.5 + font_size * 0.32)

		# Cloud backdrop on some pieces.
		if rng.randf() < 0.55:
			var blobs := []
			for i in 14:
				var p := Vector2(rng.randf_range(origin.x - 10, origin.x + text_size.x + 10),
						size.y * 0.5 + rng.randf_range(-45, 45))
				blobs.append([p, rng.randf_range(34, 62)])
			for b: Array in blobs:
				draw_circle(b[0], b[1] + 7, pal[2])
			for b: Array in blobs:
				draw_circle(b[0], b[1], pal[4])

		# Letters one at a time so the fill can alternate between two tones.
		var x := origin.x
		var letters := []
		for ch in word:
			var w := fv.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			letters.append([ch, Vector2(x, origin.y + rng.randf_range(-6, 6)), w])
			x += w + fv.spacing_glyph
		for i in 9:
			for l: Array in letters:
				draw_string(fv, l[1] + Vector2(i + 2, i + 2), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, pal[3])
		for l: Array in letters:
			draw_string_outline(fv, l[1], l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 22, pal[2])
		for i in letters.size():
			var l: Array = letters[i]
			draw_string(fv, l[1], l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, pal[0] if i % 2 == 0 else pal[1])

		# Drips under a few letters.
		for l: Array in letters:
			if l[0] == " " or rng.randf() > 0.4:
				continue
			var top := Vector2(l[1].x + l[2] * rng.randf_range(0.3, 0.7), l[1].y - 4)
			var length := rng.randf_range(18, 55)
			draw_line(top, top + Vector2(0, length), pal[0], 7.0)
			draw_circle(top + Vector2(0, length), 5.5, pal[0])
		# Sparkles.
		for i in rng.randi_range(2, 4):
			var c := Vector2(rng.randf_range(origin.x, origin.x + text_size.x), origin.y - font_size * rng.randf_range(0.45, 0.75))
			var r := rng.randf_range(10, 18)
			var star := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.25, -r * 0.25), c + Vector2(r, 0),
					c + Vector2(r * 0.25, r * 0.25), c + Vector2(0, r), c + Vector2(-r * 0.25, r * 0.25),
					c + Vector2(-r, 0), c + Vector2(-r * 0.25, -r * 0.25)])
			draw_colored_polygon(star, Color(1, 1, 1))
		# Overspray dots.
		for i in rng.randi_range(6, 14):
			var p := Vector2(rng.randf_range(20, size.x - 20), rng.randf_range(20, size.y - 20))
			draw_circle(p, rng.randf_range(2, 5), Color(pal[rng.randi() % 2], 0.8))
